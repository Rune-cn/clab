import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../models/plugin.dart';
import 'plugin_bundle_codec.dart';

/// Compares two dotted version strings (semver-ish).
///
/// Build metadata and pre-release suffixes are ignored, missing segments count
/// as zero, and a non numeric segment counts as zero so a hand written index
/// never throws.
int compareVersions(String a, String b) {
  List<int> parts(String raw) {
    final core = raw.trim().split('+').first.split('-').first;
    return core
        .split('.')
        .map((segment) => int.tryParse(segment.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList(growable: false);
  }

  final left = parts(a);
  final right = parts(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l < r ? -1 : 1;
  }
  return 0;
}

/// True when [candidate] is strictly newer than [current].
bool versionIsNewer(String candidate, String current) {
  if (candidate.trim().isEmpty) return false;
  if (current.trim().isEmpty) return true;
  return compareVersions(candidate, current) > 0;
}

/// Evaluates a minimal subset of npm style engine ranges against [appVersion].
///
/// An empty range or an unknown app version never blocks an install: the
/// market treats "unknown" as compatible and leaves the choice to the user.
bool enginesAllow(String engines, String appVersion) {
  final range = engines.trim();
  final host = appVersion.trim();
  if (range.isEmpty || host.isEmpty) return true;
  for (final raw in range.split('||')) {
    final clause = raw.trim();
    if (clause.isEmpty) continue;
    if (clause.startsWith('>=')) {
      if (compareVersions(host, clause.substring(2)) >= 0) return true;
    } else if (clause.startsWith('>')) {
      if (compareVersions(host, clause.substring(1)) > 0) return true;
    } else if (clause.startsWith('<=')) {
      if (compareVersions(host, clause.substring(2)) <= 0) return true;
    } else if (clause.startsWith('<')) {
      if (compareVersions(host, clause.substring(1)) < 0) return true;
    } else if (clause.startsWith('^') || clause.startsWith('~')) {
      final base = clause.substring(1).trim();
      if (compareVersions(host, base) >= 0 && _sameMajor(host, base)) {
        return true;
      }
    } else if (clause == '*' || clause == 'x') {
      return true;
    } else if (compareVersions(host, clause) == 0) {
      return true;
    }
  }
  return false;
}

bool _sameMajor(String a, String b) {
  final left = a.split('.').first;
  final right = b.split('.').first;
  return left == right;
}

/// One entry of a plugin index.
///
/// Mirrors what DeepSeek Harness markets publish (name, description, author,
/// tags, engines, checksum) while staying compatible with the minimal
/// id/name/version/url shape this project shipped first.
class PluginRegistryEntry {
  const PluginRegistryEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.url,
    this.description = '',
    this.sha256 = '',
    this.author = '',
    this.homepage = '',
    this.tags = const <String>[],
    this.engines = '',
    this.size = 0,
    this.updatedAt = '',
  });

  final String id;
  final String name;
  final String version;
  final String description;
  final String url;
  final String sha256;
  final String author;
  final String homepage;
  final List<String> tags;
  final String engines;
  final int size;
  final String updatedAt;

  /// True when this entry can be installed on an app of [appVersion].
  bool isCompatibleWith(String appVersion) => enginesAllow(engines, appVersion);

  /// True when the entry replaces an installed plugin of [installedVersion].
  bool upgrades(String? installedVersion) =>
      installedVersion != null && versionIsNewer(version, installedVersion);

  static PluginRegistryEntry? fromJson(Map<String, dynamic> json) {
    String text(Object? value) => value is String ? value.trim() : '';
    final id = text(json['id']);
    final url = text(json['url']);
    if (id.isEmpty || url.isEmpty) return null;
    final name = text(json['name']);
    final rawTags = json['tags'];
    final tags = rawTags is List
        ? rawTags
            .whereType<String>()
            .map((tag) => tag.trim())
            .where((tag) => tag.isNotEmpty)
            .toList(growable: false)
        : const <String>[];
    final size = json['size'];
    return PluginRegistryEntry(
      id: id,
      name: name.isEmpty ? id : name,
      version: text(json['version']),
      description: json['description'] is String
          ? json['description'] as String
          : '',
      url: url,
      sha256: text(json['sha256']).toLowerCase(),
      author: text(json['author']),
      homepage: text(json['homepage']),
      tags: tags,
      engines: text(json['engines']),
      size: size is num ? size.toInt() : 0,
      updatedAt: text(json['updatedAt']),
    );
  }
}

/// A parsed plugin index: the entries plus the optional market metadata.
class PluginIndex {
  const PluginIndex({
    this.schemaVersion = '',
    this.generatedAt = '',
    this.plugins = const <PluginRegistryEntry>[],
  });

  final String schemaVersion;
  final String generatedAt;
  final List<PluginRegistryEntry> plugins;

  Set<String> get tags {
    final result = <String>{};
    for (final entry in plugins) {
      result.addAll(entry.tags);
    }
    return result;
  }
}

class PluginRegistryException implements Exception {
  const PluginRegistryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads a repository index and downloads plugin bundles from it.
///
/// The index is a JSON object with a "plugins" array. Each entry carries
/// id, name, version, url and an optional sha256 checksum, plus the optional
/// market fields (author, homepage, tags, engines, size, updatedAt). A bundle
/// is a DeepSeek Harness style zip package or the legacy single file JSON.
class PluginRegistryService {
  static const Duration _timeout = Duration(seconds: 15);

  static Future<PluginIndex> fetchIndex(String rawUrl) async {
    final response = await _get(rawUrl);
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const PluginRegistryException('bad_index');
    }
    if (decoded is! Map) throw const PluginRegistryException('bad_index');
    final rawPlugins = decoded['plugins'];
    if (rawPlugins is! List) throw const PluginRegistryException('bad_index');
    final entries = <PluginRegistryEntry>[];
    for (final raw in rawPlugins) {
      if (raw is! Map) continue;
      final entry = PluginRegistryEntry.fromJson(raw.cast<String, dynamic>());
      if (entry != null) entries.add(entry);
    }
    String text(String key) {
      final value = decoded[key];
      return value is String ? value : (value is num ? value.toString() : '');
    }

    return PluginIndex(
      schemaVersion: text('schemaVersion'),
      generatedAt: text('generatedAt'),
      plugins: entries,
    );
  }

  static Future<PluginBundle> download(PluginRegistryEntry entry) async {
    final response = await _get(entry.url);
    if (entry.sha256.isNotEmpty) {
      final digest = sha256.convert(response.bodyBytes).toString();
      if (digest != entry.sha256) {
        throw const PluginRegistryException('checksum_mismatch');
      }
    }
    final bundle = PluginBundleCodec.decodeAny(response.bodyBytes);
    if (bundle == null) throw const PluginRegistryException('bad_bundle');
    return bundle;
  }

  static Future<http.Response> _get(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const PluginRegistryException('bad_url');
    }
    final response = await http.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw PluginRegistryException('http_${response.statusCode}');
    }
    return response;
  }
}
