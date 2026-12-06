import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/services/node/node_release_catalog.dart';
import 'package:Kelivo/core/services/node/node_runtime.dart';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const String _version = NodeReleaseCatalog.version;
const String _archiveName = 'node-v22.23.5-linux-arm64.tar.gz';
const String _rootDirectory = 'node-v22.23.5-linux-arm64';
const Map<String, String> _hostAssets = <String, String>{
  'assets/plugin_host/host.mjs': '// host\n',
  'assets/plugin_host/package.json': '{"type":"module"}\n',
};

/// A gzip'd tar shaped like the real release: one top-level directory with a
/// bin/node, so unpacking exercises the same code path as a real download.
List<int> _fakeReleaseArchive() {
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes(
        '$_rootDirectory/bin/node',
        utf8.encode('#!/bin/sh\necho v22\n'),
      ),
    )
    ..addFile(
      ArchiveFile.bytes('$_rootDirectory/LICENSE', utf8.encode('MIT')),
    );
  return GZipEncoder().encodeBytes(TarEncoder().encodeBytes(archive));
}

String _sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

NodeRelease _releaseWith(String sha256) => NodeRelease(
  version: _version,
  libc: NodeLibc.glibc,
  arch: 'arm64',
  url: 'https://nodejs.org/dist/v$_version/$_archiveName',
  sha256: sha256,
  archiveName: _archiveName,
  rootDirectory: _rootDirectory,
);

/// A temp app-data directory holding the rootfs the installer would have made.
class _Fixture {
  _Fixture(this.envDir);

  final Directory envDir;

  Directory get rootfs => Directory(p.join(envDir.path, 'rootfs'));

  static Future<_Fixture> create({
    String identity = 'ubuntu 24.04 arm64 noble',
  }) async {
    final dir = await Directory.systemTemp.createTemp('clab_node_runtime');
    final rootfs = Directory(p.join(dir.path, 'rootfs'));
    await rootfs.create(recursive: true);
    if (identity.isNotEmpty) {
      await File(p.join(rootfs.path, NodeRuntimeService.rootfsVersionFile))
          .writeAsString('$identity\n');
    }
    return _Fixture(dir);
  }

  Future<void> dispose() async {
    if (await envDir.exists()) await envDir.delete(recursive: true);
  }

  File hostFile(String name) =>
      File(p.join(rootfs.path, 'root', '.clab', 'plugin-host', name));

  File nodeBinary() =>
      File(p.join(rootfs.path, 'root', '.clab', 'node', 'bin', 'node'));

  File partFile() => File(
    p.join(rootfs.path, 'root', '.clab', 'downloads', '$_archiveName.part'),
  );
}

class _Recorder {
  int downloads = 0;
  int assetLoads = 0;
  int chmods = 0;
  final List<NodeInstallPhase> phases = <NodeInstallPhase>[];
}

NodeRuntimeService _service(
  _Fixture fixture,
  _Recorder recorder, {
  required NodeRelease release,
  required List<int> archiveBytes,
}) {
  return NodeRuntimeService(
    environmentDir: fixture.envDir,
    resolveRelease: (distro, arch) => release,
    downloader:
        ({
          required Uri url,
          required File destination,
          void Function(int received, int? total)? onProgress,
        }) async {
          recorder.downloads += 1;
          onProgress?.call(archiveBytes.length, archiveBytes.length);
          await destination.parent.create(recursive: true);
          await destination.writeAsBytes(archiveBytes, flush: true);
        },
    assetLoader: (assetKey) async {
      recorder.assetLoads += 1;
      return _hostAssets[assetKey]!;
    },
    makeExecutable: (path, mode) async {
      recorder.chmods += 1;
    },
  );
}

void main() {
  test('install unpacks the pinned release and copies the plugin host', () async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    final recorder = _Recorder();
    final bytes = _fakeReleaseArchive();
    final service = _service(
      fixture,
      recorder,
      release: _releaseWith(_sha256Hex(bytes)),
      archiveBytes: bytes,
    );

    final status = await service.install(
      onProgress: (progress) => recorder.phases.add(progress.phase),
    );

    expect(status.installed, isTrue);
    expect(status.hostInstalled, isTrue);
    expect(status.ready, isTrue);
    expect(status.version, _version);
    expect(status.distro, 'ubuntu');
    expect(status.libc, NodeLibc.glibc);
    expect(recorder.downloads, 1);
    expect(recorder.chmods, 1);
    expect(recorder.phases.first, NodeInstallPhase.preparing);
    expect(recorder.phases, contains(NodeInstallPhase.verifying));
    expect(recorder.phases, contains(NodeInstallPhase.extracting));
    expect(recorder.phases, contains(NodeInstallPhase.host));
    expect(recorder.phases.last, NodeInstallPhase.done);

    expect(await fixture.nodeBinary().exists(), isTrue);
    expect(
      await fixture.hostFile('host.mjs').readAsString(),
      _hostAssets['assets/plugin_host/host.mjs'],
    );
    expect(
      await fixture.hostFile('package.json').readAsString(),
      _hostAssets['assets/plugin_host/package.json'],
    );
    expect(
      await fixture.hostFile('plugins.json').readAsString(),
      NodeRuntimeService.pluginsTemplate,
    );
    expect(await fixture.partFile().exists(), isFalse);
    expect(
      await Directory(
        p.join(fixture.rootfs.path, 'root', '.clab', 'staging-node'),
      ).exists(),
      isFalse,
    );
  });

  test('install is idempotent once the marker matches', () async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    final recorder = _Recorder();
    final bytes = _fakeReleaseArchive();
    final service = _service(
      fixture,
      recorder,
      release: _releaseWith(_sha256Hex(bytes)),
      archiveBytes: bytes,
    );

    await service.install();
    final loadsAfterFirst = recorder.assetLoads;
    final status = await service.install();

    expect(recorder.downloads, 1);
    expect(status.ready, isTrue);
    // The host copy still runs: app updates ship new host assets.
    expect(recorder.assetLoads, greaterThan(loadsAfterFirst));
  });

  test('a checksum mismatch fails the install and leaves no partial file', () async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    final recorder = _Recorder();
    final bytes = _fakeReleaseArchive();
    final service = _service(
      fixture,
      recorder,
      release: _releaseWith('0' * 64),
      archiveBytes: bytes,
    );

    await expectLater(
      service.install(),
      throwsA(
        isA<NodeInstallException>().having(
          (error) => error.code,
          'code',
          NodeError.checksumMismatch,
        ),
      ),
    );
    expect(recorder.chmods, 0);
    expect(await fixture.partFile().exists(), isFalse);
    expect((await service.status()).installed, isFalse);
  });

  test('an unknown rootfs distro reports unsupported_distro', () async {
    final fixture = await _Fixture.create(identity: 'gentoo 2 arm64 generic');
    addTearDown(fixture.dispose);
    final recorder = _Recorder();
    final bytes = _fakeReleaseArchive();
    final service = _service(
      fixture,
      recorder,
      release: _releaseWith(_sha256Hex(bytes)),
      archiveBytes: bytes,
    );

    await expectLater(
      service.install(),
      throwsA(
        isA<NodeInstallException>().having(
          (error) => error.code,
          'code',
          NodeError.unsupportedDistro,
        ),
      ),
    );
    expect(recorder.downloads, 0);
  });

  test('an Alpine rootfs with no musl build reports unsupported_alpine', () async {
    final fixture = await _Fixture.create(identity: 'alpine 3.24 arm64 edge');
    addTearDown(fixture.dispose);
    final service = NodeRuntimeService(
      environmentDir: fixture.envDir,
      resolveRelease: (distro, arch) => null,
    );

    await expectLater(
      service.install(),
      throwsA(
        isA<NodeInstallException>().having(
          (error) => error.code,
          'code',
          NodeError.unsupportedAlpine,
        ),
      ),
    );
  });

  test('status never throws and install reports a missing rootfs', () async {
    final dir = await Directory.systemTemp.createTemp('clab_node_runtime_empty');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final service = NodeRuntimeService(environmentDir: dir);

    final status = await service.status();
    expect(status.installed, isFalse);
    expect(status.ready, isFalse);

    await expectLater(
      service.install(),
      throwsA(
        isA<NodeInstallException>().having(
          (error) => error.code,
          'code',
          NodeError.rootfsMissing,
        ),
      ),
    );
  });

  test('ensureHostInstalled seeds the manifest once and keeps edits', () async {
    final fixture = await _Fixture.create();
    addTearDown(fixture.dispose);
    final recorder = _Recorder();
    final service = NodeRuntimeService(
      environmentDir: fixture.envDir,
      assetLoader: (assetKey) async {
        recorder.assetLoads += 1;
        return _hostAssets[assetKey]!;
      },
    );

    await service.ensureHostInstalled();
    final status = await service.status();
    expect(status.installed, isFalse);
    expect(status.hostInstalled, isTrue);
    expect(
      await fixture.hostFile('plugins.json').readAsString(),
      NodeRuntimeService.pluginsTemplate,
    );

    final manifest = fixture.hostFile('plugins.json');
    await manifest.writeAsString('{"plugins":[{"id":"notes","entry":"./n.mjs"}]}');
    await service.ensureHostInstalled();

    expect(await manifest.readAsString(), contains('"notes"'));
    expect(recorder.assetLoads, 4);
  });

  group('NodeReleaseCatalog', () {
    test('maps a distro to its libc and picks the matching release', () {
      expect(NodeReleaseCatalog.libcFor('debian'), NodeLibc.glibc);
      expect(NodeReleaseCatalog.libcFor('alpine'), NodeLibc.musl);
      expect(NodeReleaseCatalog.libcFor('gentoo'), isNull);

      final release = NodeReleaseCatalog.resolve('ubuntu', 'amd64');
      expect(release, isNotNull);
      expect(release!.libc, NodeLibc.glibc);
      expect(release.arch, 'x64');
      expect(release.url, contains(NodeReleaseCatalog.version));
      expect(release.sha256.length, 64);

      expect(NodeReleaseCatalog.resolve('alpine', 'arm64')?.libc, NodeLibc.musl);
      expect(NodeReleaseCatalog.resolve('alpine', 'armhf'), isNull);
    });

    test('guest paths match the stdio server the provider ships', () {
      expect(NodeRuntimeService.guestNodePath, '/root/.clab/node/bin/node');
      expect(
        NodeRuntimeService.guestHostScriptPath,
        '/root/.clab/plugin-host/host.mjs',
      );
    });
  });
}
