import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../models/plugin.dart';
import 'plugin_bundle_codec.dart';

class PluginRegistryEntry {
  const PluginRegistryEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.url,
    this.description = '',
    this.sha256 = '',
  });

  final String id;
  final String name;
  final String version;
  final String description;
  final String url;
  final String sha256;

  static PluginRegistryEntry? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final url = (json['url'] as String?)?.trim() ?? '';
    if (id.isEmpty || url.isEmpty) return null;
    final name = (json['name'] as String?)?.trim() ?? '';
    return PluginRegistryEntry(
      id: id,
      name: name.isEmpty ? id : name,
      version: (json['version'] as String?)?.trim() ?? '',
      description: (json['description'] as String?) ?? '',
      url: url,
      sha256: (json['sha256'] as String?)?.trim().toLowerCase() ?? '',
    );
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
/// id, name, version, url and an optional sha256 checksum. A bundle is a
/// DeepSeek Harness style zip package or the legacy single-file JSON.
class PluginRegistryService {
  static const Duration _timeout = Duration(seconds: 15);

  static Future<List<PluginRegistryEntry>> fetchIndex(String rawUrl) async {
    final response = await _get(rawUrl);
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) throw const PluginRegistryException('bad_index');
    final rawPlugins = decoded['plugins'];
    if (rawPlugins is! List) throw const PluginRegistryException('bad_index');
    final entries = <PluginRegistryEntry>[];
    for (final raw in rawPlugins) {
      if (raw is! Map) continue;
      final entry = PluginRegistryEntry.fromJson(raw.cast<String, dynamic>());
      if (entry != null) entries.add(entry);
    }
    return entries;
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
