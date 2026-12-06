import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/services/node/node_release_catalog.dart';
import 'package:Kelivo/utils/app_directories.dart';

/// Machine-readable failure reasons raised by [NodeRuntimeService].
abstract final class NodeError {
  /// The tarball could not be fetched.
  static const String downloadFailed = 'download_failed';

  /// The fetched bytes do not match the pinned checksum.
  static const String checksumMismatch = 'checksum_mismatch';

  /// The tarball could not be unpacked (or has no `bin/node`).
  static const String extractFailed = 'extract_failed';

  /// The rootfs distro has no Node.js mapping in [NodeReleaseCatalog].
  static const String unsupportedDistro = 'unsupported_distro';

  /// Alpine (musl) on an arch with no pinned musl build.
  static const String unsupportedAlpine = 'unsupported_alpine';

  /// The rootfs arch has no pinned Node.js build.
  static const String unsupportedArch = 'unsupported_arch';

  /// No workspace rootfs is installed yet.
  static const String rootfsMissing = 'rootfs_missing';

  /// `chmod` on the extracted binary failed.
  static const String permissionFailed = 'permission_failed';

  /// The bundled plugin host could not be copied into the workspace.
  static const String hostAssetsFailed = 'host_assets_failed';
}

/// A [NodeRuntimeService] failure. [code] is one of the [NodeError] values.
class NodeInstallException implements Exception {
  const NodeInstallException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'NodeInstallException($code): $message';
}

/// Stages a [NodeRuntimeService.install] run reports through.
enum NodeInstallPhase {
  /// Reading the rootfs identity and picking a release.
  preparing,

  /// Fetching the tarball into `<workspace>/.clab/downloads`.
  downloading,

  /// Comparing the sha256 of the downloaded bytes with the pinned value.
  verifying,

  /// Unpacking the tarball next to the install target.
  extracting,

  /// Copying the bundled plugin host into `/root/.clab/plugin-host`.
  host,

  /// Everything is in place.
  done,
}

/// Progress reported by [NodeRuntimeService.install].
class NodeInstallProgress {
  const NodeInstallProgress(this.phase, {this.received = 0, this.total});

  final NodeInstallPhase phase;

  /// Bytes received so far during [NodeInstallPhase.downloading].
  final int received;

  /// Total byte count when the server advertised one.
  final int? total;

  /// [received] / [total], or null while the total is unknown.
  double? get fraction {
    final expected = total;
    if (expected == null || expected <= 0) return null;
    return (received / expected).clamp(0.0, 1.0).toDouble();
  }
}

/// What is currently present in the workspace.
class NodeRuntimeStatus {
  const NodeRuntimeStatus({
    required this.installed,
    required this.hostInstalled,
    this.version,
    this.libc,
    this.distro,
    this.arch,
  });

  /// A marker-matched Node.js runtime exists at [NodeRuntimeService.guestNodeRoot].
  final bool installed;

  /// The plugin host script exists at [NodeRuntimeService.guestHostRoot].
  final bool hostInstalled;

  /// Installed Node.js version, e.g. `22.23.5`.
  final String? version;

  /// Libc flavour of the installed build.
  final NodeLibc? libc;

  /// Rootfs distro the build was chosen for.
  final String? distro;

  /// Rootfs arch the build was chosen for.
  final String? arch;

  /// Both the runtime and the host are in place.
  bool get ready => installed && hostInstalled;

  /// The empty status of a workspace with no rootfs or no install.
  static const NodeRuntimeStatus absent =
      NodeRuntimeStatus(installed: false, hostInstalled: false);
}

/// Fetches [url] into [destination].
typedef NodeDownloader = Future<void> Function({
  required Uri url,
  required File destination,
  void Function(int received, int? total)? onProgress,
});

/// Loads a Flutter asset by key, so tests can serve the plugin host from disk.
typedef NodeAssetLoader = Future<String> Function(String assetKey);

/// Sets a POSIX mode on [path]; injected so tests can skip `chmod` off-device.
typedef NodeExecutableMarker = Future<void> Function(String path, int mode);

/// Installs a pinned Node.js runtime plus the clab plugin host into the
/// workspace rootfs that the sandbox installer already unpacked.
///
/// The service only writes files at the host paths that back the guest paths
/// [guestNodePath] and [guestHostScriptPath]; it never executes anything in the
/// workspace. That keeps it usable from the UI thread of the app while the
/// existing stdio MCP transport (`WorkspaceStdioTransport`) launches the host.
class NodeRuntimeService {
  NodeRuntimeService({
    this.environmentDir,
    NodeReleaseResolver? resolveRelease,
    this.downloader,
    NodeAssetLoader? assetLoader,
    NodeExecutableMarker? makeExecutable,
  })  : _resolveRelease = resolveRelease ?? NodeReleaseCatalog.resolve,
        _assetLoader = assetLoader ?? _defaultAssetLoader,
        _makeExecutable = makeExecutable ?? _defaultMakeExecutable;

  /// Guest path of the Node.js install root; `/root` maps to `<rootfs>/root`.
  static const String guestNodeRoot = '/root/.clab/node';

  /// Guest path of the node binary, i.e. the MCP stdio `command`.
  static const String guestNodePath = '$guestNodeRoot/bin/node';

  /// Guest path of the plugin host directory.
  static const String guestHostRoot = '/root/.clab/plugin-host';

  /// Guest path of the MCP stdio server script, i.e. the single `args` entry.
  static const String guestHostScriptPath = '$guestHostRoot/host.mjs';

  /// Guest path of the plugin manifest the host reads on startup.
  static const String guestPluginsPath = '$guestHostRoot/plugins.json';

  /// Flutter asset keys copied into [guestHostRoot] by [ensureHostInstalled].
  static const List<String> hostAssetKeys = <String>[
    'assets/plugin_host/host.mjs',
    'assets/plugin_host/package.json',
  ];

  /// Initial content of [guestPluginsPath]: an empty plugin directory.
  static const String pluginsTemplate = '{\n  "plugins": []\n}\n';

  /// Rootfs version marker written by `EnvironmentInstaller`
  /// (`<distro> <version> <arch> <codename>`).
  static const String rootfsVersionFile = '.kelivo-version';

  /// Marker written inside [guestNodeRoot] once a release is fully unpacked.
  static const String installMarkerFile = '.clab-node';

  /// Mode applied to the extracted `bin/node` (0755).
  static const int nodeFileMode = 0x1ed;

  static const Duration _connectTimeout = Duration(seconds: 30);
  static const Duration _chunkTimeout = Duration(seconds: 60);

  final Directory? environmentDir;
  final NodeReleaseResolver _resolveRelease;
  final NodeDownloader? downloader;
  final NodeAssetLoader _assetLoader;
  final NodeExecutableMarker _makeExecutable;

  /// Reports what the workspace currently holds. Never throws: a missing
  /// rootfs or an unreadable marker simply reports [NodeRuntimeStatus.absent].
  Future<NodeRuntimeStatus> status() async {
    Directory rootfs;
    try {
      rootfs = await _requireRootfs();
    } on Object {
      return NodeRuntimeStatus.absent;
    }
    final nodeDir = Directory(_hostFile(rootfs, guestNodeRoot).path);
    final marker = await _readMarker(nodeDir);
    final hasBinary = await File(p.join(nodeDir.path, 'bin', 'node')).exists();
    final installed = marker != null && hasBinary;
    final hostInstalled = await _hostFile(rootfs, guestHostScriptPath).exists();
    final identity = await _tryReadIdentity(rootfs);
    return NodeRuntimeStatus(
      installed: installed,
      hostInstalled: hostInstalled,
      version: installed ? marker.split(RegExp(r'\s+')).first : null,
      libc: identity == null ? null : NodeReleaseCatalog.libcFor(identity.distro),
      distro: identity?.distro,
      arch: identity?.arch,
    );
  }

  /// Installs Node.js and the plugin host into the workspace rootfs.
  ///
  /// Idempotent: when the install marker, the marker's release and `bin/node`
  /// all still match, the download/extract stages are skipped and only
  /// [ensureHostInstalled] runs. [force] re-installs unconditionally.
  ///
  /// Throws [NodeInstallException] with a [NodeError] code on failure.
  Future<NodeRuntimeStatus> install({
    void Function(NodeInstallProgress progress)? onProgress,
    bool force = false,
  }) async {
    final rootfs = await _requireRootfs();
    onProgress?.call(const NodeInstallProgress(NodeInstallPhase.preparing));
    final identity = await _readIdentity(rootfs);
    if (identity.distro.isEmpty) {
      throw NodeInstallException(
        NodeError.unsupportedDistro,
        'Cannot read the rootfs distro from '
        '${p.join(rootfs.path, rootfsVersionFile)}; reinstall the workspace '
        'environment.',
      );
    }
    final libc = NodeReleaseCatalog.libcFor(identity.distro);
    if (libc == null) {
      throw NodeInstallException(
        NodeError.unsupportedDistro,
        'No Node.js build is pinned for the "${identity.distro}" rootfs.',
      );
    }
    final release = _resolveRelease(identity.distro, identity.arch);
    if (release == null) {
      if (libc == NodeLibc.musl) {
        throw NodeInstallException(
          NodeError.unsupportedAlpine,
          'Alpine (musl) on ${identity.arch}: no musl Node.js build is '
          'pinned for this architecture.',
        );
      }
      throw NodeInstallException(
        NodeError.unsupportedArch,
        'No Node.js build is pinned for '
        '${identity.distro}/${identity.arch}.',
      );
    }

    final nodeDir = Directory(_hostFile(rootfs, guestNodeRoot).path);
    final upToDate = !force && await _isInstalled(nodeDir, release);
    if (!upToDate) {
      await _installRelease(rootfs, release, nodeDir: nodeDir, onProgress: onProgress);
    }
    await ensureHostInstalled(onProgress: onProgress);
    onProgress?.call(const NodeInstallProgress(NodeInstallPhase.done));
    return status();
  }

  /// Copies `assets/plugin_host/*` into the guest plugin host directory and
  /// seeds an empty [guestPluginsPath] on first install.
  ///
  /// Safe to call on every app start: unchanged files are left untouched.
  Future<void> ensureHostInstalled({
    void Function(NodeInstallProgress progress)? onProgress,
  }) async {
    final rootfs = await _requireRootfs();
    onProgress?.call(const NodeInstallProgress(NodeInstallPhase.host));
    final target = Directory(_hostFile(rootfs, guestHostRoot).path);
    try {
      await target.create(recursive: true);
      for (final key in hostAssetKeys) {
        final content = await _assetLoader(key);
        final file = File(p.join(target.path, p.basename(key)));
        if (await file.exists() && await file.readAsString() == content) continue;
        await file.writeAsString(content, flush: true);
      }
      final plugins = File(p.join(target.path, 'plugins.json'));
      if (!await plugins.exists()) {
        await plugins.writeAsString(pluginsTemplate, flush: true);
      }
    } on NodeInstallException {
      rethrow;
    } on Object catch (error) {
      throw NodeInstallException(
        NodeError.hostAssetsFailed,
        'Copying the plugin host into ${target.path} failed: $error',
      );
    }
  }

  Future<void> _installRelease(
    Directory rootfs,
    NodeRelease release, {
    required Directory nodeDir,
    void Function(NodeInstallProgress progress)? onProgress,
  }) async {
    final clabDir = Directory(p.join(rootfs.path, 'root', '.clab'));
    final downloads = Directory(p.join(clabDir.path, 'downloads'));
    await downloads.create(recursive: true);
    final part = File(p.join(downloads.path, '${release.archiveName}.part'));

    onProgress?.call(const NodeInstallProgress(NodeInstallPhase.downloading));
    await _deleteIfExists(part);
    try {
      await (downloader ?? _httpDownload)(
        url: release.uri,
        destination: part,
        onProgress: (received, total) => onProgress?.call(
          NodeInstallProgress(
            NodeInstallPhase.downloading,
            received: received,
            total: total,
          ),
        ),
      );
    } on NodeInstallException {
      await _deleteIfExists(part);
      rethrow;
    } on Object catch (error) {
      await _deleteIfExists(part);
      throw NodeInstallException(
        NodeError.downloadFailed,
        'GET ${release.url} failed: $error',
      );
    }

    onProgress?.call(const NodeInstallProgress(NodeInstallPhase.verifying));
    final digest = await _sha256Of(part);
    if (digest != release.sha256.toLowerCase()) {
      await _deleteIfExists(part);
      throw NodeInstallException(
        NodeError.checksumMismatch,
        '${release.archiveName}: expected sha256 ${release.sha256}, got $digest.',
      );
    }

    onProgress?.call(const NodeInstallProgress(NodeInstallPhase.extracting));
    final staging = Directory(p.join(clabDir.path, 'staging-node'));
    try {
      await _deleteRecursive(staging);
      await staging.create(recursive: true);
      await extractFileToDisk(
        part.path,
        staging.path,
        verify: true,
        throwOnError: true,
      );
      final unpacked = Directory(p.join(staging.path, release.rootDirectory));
      final stagedBinary = File(p.join(unpacked.path, 'bin', 'node'));
      if (!await stagedBinary.exists()) {
        throw NodeInstallException(
          NodeError.extractFailed,
          '${release.archiveName} has no ${release.rootDirectory}/bin/node.',
        );
      }
      await _makeExecutable(stagedBinary.path, nodeFileMode);
      await _deleteRecursive(nodeDir);
      await nodeDir.parent.create(recursive: true);
      await unpacked.rename(nodeDir.path);
    } on NodeInstallException {
      rethrow;
    } on Object catch (error) {
      throw NodeInstallException(
        NodeError.extractFailed,
        'Unpacking ${release.archiveName} failed: $error',
      );
    } finally {
      await _deleteRecursive(staging);
      await _deleteIfExists(part);
    }

    await File(p.join(nodeDir.path, installMarkerFile))
        .writeAsString('${_markerFor(release)}\n', flush: true);
  }

  Future<void> _httpDownload({
    required Uri url,
    required File destination,
    void Function(int received, int? total)? onProgress,
  }) async {
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', url))
          .timeout(_connectTimeout);
      if (response.statusCode != HttpStatus.ok) {
        throw NodeInstallException(
          NodeError.downloadFailed,
          '${url.path} answered HTTP ${response.statusCode}.',
        );
      }
      final total = response.contentLength;
      final sink = destination.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.stream.timeout(_chunkTimeout)) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(received, total);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
    } finally {
      client.close();
    }
  }

  Future<String> _sha256Of(File file) async {
    if (!await file.exists()) {
      throw NodeInstallException(
        NodeError.downloadFailed,
        'Downloaded archive ${file.path} is missing.',
      );
    }
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  Future<bool> _isInstalled(Directory nodeDir, NodeRelease release) async {
    if (await _readMarker(nodeDir) != _markerFor(release)) return false;
    return File(p.join(nodeDir.path, 'bin', 'node')).exists();
  }

  Future<String?> _readMarker(Directory nodeDir) async {
    final file = File(p.join(nodeDir.path, installMarkerFile));
    try {
      if (!await file.exists()) return null;
      return (await file.readAsString()).trim();
    } on FileSystemException {
      return null;
    }
  }

  static String _markerFor(NodeRelease release) =>
      '${release.version} ${release.libc.id} ${release.arch}';

  /// Resolves the rootfs directory the same way `EnvironmentInstaller` does,
  /// including its `previous-rootfs` rename recovery.
  Future<Directory> _requireRootfs() async {
    final base = environmentDir ?? await AppDirectories.getEnvironmentDirectory();
    final root = Directory(p.join(base.path, 'rootfs'));
    final previous = Directory(p.join(base.path, 'previous-rootfs'));
    if (!await root.exists() && await previous.exists()) {
      await previous.rename(root.path);
    }
    if (!await root.exists()) {
      throw NodeInstallException(
        NodeError.rootfsMissing,
        'No workspace rootfs at ${root.path}; install the environment first.',
      );
    }
    return root;
  }

  /// Reads `<distro> <version> <arch> <codename>` from the rootfs marker,
  /// falling back to the repo's `arm64` default when the arch field is absent.
  Future<({String distro, String arch})> _readIdentity(Directory rootfs) async {
    final marker = File(p.join(rootfs.path, rootfsVersionFile));
    String raw = '';
    try {
      raw = await marker.readAsString();
    } on FileSystemException {
      raw = '';
    }
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    return (
      distro: parts.isEmpty ? '' : parts.first.toLowerCase(),
      arch: parts.length > 2 ? parts[2].toLowerCase() : 'arm64',
    );
  }

  Future<({String distro, String arch})?> _tryReadIdentity(
    Directory rootfs,
  ) async {
    if (!await File(p.join(rootfs.path, rootfsVersionFile)).exists()) return null;
    try {
      return await _readIdentity(rootfs);
    } on FileSystemException {
      return null;
    }
  }

  /// Maps a guest-absolute path onto the host file it is backed by.
  File _hostFile(Directory rootfs, String guestPath) {
    final relative =
        guestPath.startsWith('/') ? guestPath.substring(1) : guestPath;
    return File(p.join(rootfs.path, relative));
  }

  /// Writes every enabled JS plugin into [guestHostRoot] and rewrites
  /// plugins.json, so host.mjs loads exactly the plugins the user switched on.
  ///
  /// Packages without a script entry are skipped: the host can only import
  /// JavaScript, and Lua plugins keep running through the in-app runtime.
  Future<int> syncPlugins(
    List<PluginRecord> plugins, {
    Map<String, List<String>> activeByAssistant = const <String, List<String>>{},
  }) async {
    final rootfs = await _requireRootfs();
    final hostDir = Directory(_hostFile(rootfs, guestHostRoot).path);
    await hostDir.create(recursive: true);
    final pluginsDir = Directory(p.join(hostDir.path, 'plugins'));

    final entries = <Map<String, Object?>>[];
    final keep = <String>{};
    for (final plugin in plugins) {
      if (!plugin.enabled) continue;
      final entry = plugin.manifest.entry.trim();
      if (!_isJavaScript(entry)) continue;
      if (!plugin.files.containsKey(entry)) continue;
      final id = _safeSegment(plugin.manifest.id);
      if (id.isEmpty) continue;
      final target = Directory(p.join(pluginsDir.path, id));
      for (final file in plugin.files.entries) {
        final relative = _packageRelative(file.key);
        if (relative == null) continue;
        final out = File(p.join(target.path, relative));
        if (!p.isWithin(target.path, out.path)) continue;
        await out.parent.create(recursive: true);
        await out.writeAsString(file.value, flush: false);
      }
      keep.add(id);
      entries.add(<String, Object?>{
        'id': plugin.manifest.id,
        'entry': _packageRelative(entry),
        'enabled': true,
        'config': plugin.values,
      });
    }

    if (await pluginsDir.exists()) {
      await for (final child in pluginsDir.list()) {
        if (!keep.contains(p.basename(child.path))) {
          await child.delete(recursive: true);
        }
      }
    }

    // The host filters prompt and slot contributions by assistant, so the
    // selection travels with the manifest instead of being applied here: the
    // tools themselves stay available to every conversation.
    final activation = activeByAssistant.isEmpty
        ? null
        : <String, Object?>{
            for (final entry in activeByAssistant.entries)
              entry.key: entry.value.where((id) => id.trim().isNotEmpty).toList(),
          };
    final body = const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'plugins': entries,
      if (activation != null) 'activation': activation,
    });
    await _hostFile(rootfs, guestPluginsPath).writeAsString('$body\n');
    return entries.length;
  }

  static bool _isJavaScript(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.js') ||
        lower.endsWith('.mjs') ||
        lower.endsWith('.cjs');
  }

  /// Package-relative path with forward slashes, or null when it escapes.
  static String? _packageRelative(String path) {
    final value = path.trim().replaceAll('\\', '/');
    if (value.isEmpty) return null;
    if (value.startsWith('/')) return null;
    if (RegExp(r'^[A-Za-z]:').hasMatch(value)) return null;
    final clean = p.posix.normalize(value);
    if (clean == '.' || clean.startsWith('../') || clean == '..') return null;
    return clean;
  }

  static String _safeSegment(String id) =>
      id.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  static Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Best effort: the next run overwrites the stale file anyway.
    }
  }

  static Future<void> _deleteRecursive(Directory directory) async {
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Best effort cleanup of staging leftovers.
    }
  }

  static Future<String> _defaultAssetLoader(String assetKey) =>
      rootBundle.loadString(assetKey);

  static Future<void> _defaultMakeExecutable(String path, int mode) async {
    if (Platform.isWindows) return;
    final result = await Process.run(
      'chmod',
      <String>[mode.toRadixString(8), path],
    );
    if (result.exitCode != 0) {
      throw NodeInstallException(
        NodeError.permissionFailed,
        'chmod ${mode.toRadixString(8)} $path failed: ${result.stderr}',
      );
    }
  }
}
