import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/plugin.dart';
import 'lua_plugin_runtime.dart';

/// Executes the outbound requests a plugin asked for, after the host has
/// checked the manifest permissions and allow-lists.
class PluginRequestExecutor {
  static const int maxResponseBytes = 256 * 1024;
  static const int maxFileBytes = 1024 * 1024;
  static const Duration timeout = Duration(seconds: 8);

  static Future<Map<String, dynamic>> run({
    required PluginManifest manifest,
    required Set<PluginPermission> granted,
    required List<PluginFetchRequest> requests,
  }) async {
    final results = <String, dynamic>{};
    for (final request in requests) {
      try {
        results[request.id] = request.kind == 'file'
            ? await _readFile(manifest, granted, request)
            : await _fetch(manifest, granted, request);
      } catch (e) {
        results[request.id] = <String, dynamic>{
          'status': 0,
          'error': e.toString(),
        };
      }
    }
    return results;
  }

  static bool _hostAllowed(PluginManifest manifest, String host) {
    final target = host.toLowerCase();
    for (final allowed in manifest.allowedHosts) {
      final entry = allowed.toLowerCase();
      if (entry.isEmpty) continue;
      if (entry.startsWith('.')) {
        if (target.endsWith(entry) || target == entry.substring(1)) return true;
      } else if (target == entry) {
        return true;
      }
    }
    return false;
  }

  static Future<Map<String, dynamic>> _fetch(
    PluginManifest manifest,
    Set<PluginPermission> granted,
    PluginFetchRequest request,
  ) async {
    if (!granted.contains(PluginPermission.network)) {
      return <String, dynamic>{'status': 0, 'error': 'permission_denied'};
    }
    final raw = request.url?.trim() ?? '';
    final uri = Uri.tryParse(raw);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return <String, dynamic>{'status': 0, 'error': 'bad_url'};
    }
    if (!_hostAllowed(manifest, uri.host)) {
      return <String, dynamic>{'status': 0, 'error': 'host_not_allowed'};
    }
    final method = request.method.toUpperCase();
    final response = method == 'POST'
        ? await http.post(uri).timeout(timeout)
        : await http.get(uri).timeout(timeout);
    final bytes = response.bodyBytes;
    final text = utf8.decode(
      bytes.length > maxResponseBytes
          ? bytes.sublist(0, maxResponseBytes)
          : bytes,
      allowMalformed: true,
    );
    return <String, dynamic>{'status': response.statusCode, 'body': text};
  }

  static Future<Map<String, dynamic>> _readFile(
    PluginManifest manifest,
    Set<PluginPermission> granted,
    PluginFetchRequest request,
  ) async {
    if (!granted.contains(PluginPermission.files)) {
      return <String, dynamic>{'status': 0, 'error': 'permission_denied'};
    }
    final relative = request.path?.trim() ?? '';
    if (relative.isEmpty) {
      return <String, dynamic>{'status': 0, 'error': 'bad_path'};
    }
    final documents = await getApplicationDocumentsDirectory();
    final root = p.normalize(documents.path);
    final target = p.normalize(p.join(root, relative));
    if (!p.isWithin(root, target)) {
      return <String, dynamic>{'status': 0, 'error': 'path_outside_root'};
    }
    final file = File(target);
    if (!await file.exists()) {
      return <String, dynamic>{'status': 0, 'error': 'not_found'};
    }
    final length = await file.length();
    if (length > maxFileBytes) {
      return <String, dynamic>{'status': 0, 'error': 'file_too_large'};
    }
    return <String, dynamic>{
      'status': 200,
      'body': await file.readAsString(),
    };
  }
}
