
import 'dart:convert';

import 'package:mcp_client/mcp_client.dart' as mcp;

import '../../../models/plugin.dart';
import '../../../plugins/lua_plugin_runtime.dart';
import '../clab_fetch/clab_fetch_server.dart';

/// @clab/plugin-dev - an in-memory MCP server that helps an assistant write
/// clab plugin packages.
///
/// The tools take and return plain text or JSON, so the model can move a
/// package between the workspace and this server with its file tools.
class PluginDevMcpServerEngine implements ClabInMemoryMcpEngine {
  bool _closed = false;

  @override
  Future<dynamic> handleMessage(dynamic message) async {
    if (_closed) return null;
    if (message is List) {
      final out = <dynamic>[];
      for (final m in message) {
        out.add(await _handleSingle(m));
      }
      return out;
    }
    return _handleSingle(message);
  }

  Future<Map<String, dynamic>> _handleSingle(dynamic raw) async {
    try {
      if (raw is! Map) {
        return _error(null, code: -32600, message: 'Invalid Request');
      }
      final req = raw.cast<String, dynamic>();
      final id = req['id'];
      final method = (req['method'] ?? '').toString();
      final params = (req['params'] is Map)
          ? (req['params'] as Map).cast<String, dynamic>()
          : <String, dynamic>{};

      switch (method) {
        case mcp.McpProtocol.methodInitialize:
          return _ok(
            id,
            result: {
              'serverInfo': {'name': '@clab/plugin-dev', 'version': '0.1.0'},
              'protocolVersion': mcp.McpProtocol.defaultVersion,
              'capabilities': {
                'tools': {'listChanged': false},
              },
            },
          );
        case mcp.McpProtocol.methodListTools:
          return _ok(id, result: {'tools': _toolDefinitions()});
        case mcp.McpProtocol.methodCallTool:
          final name = (params['name'] ?? '').toString();
          final arguments = (params['arguments'] is Map)
              ? (params['arguments'] as Map).cast<String, dynamic>()
              : <String, dynamic>{};
          return _ok(id, result: await _callTool(name, arguments));
        default:
          if (id == null) return _noop();
          return _error(id, code: -32601, message: 'Method not found: $method');
      }
    } catch (e) {
      return _error(null, code: -32603, message: 'Internal error: $e');
    }
  }

  Future<Map<String, dynamic>> _callTool(
    String name,
    Map<String, dynamic> arguments,
  ) async {
    switch (name) {
      case 'plugin_spec':
        return _text(_specText);
      case 'plugin_scaffold':
        return _text(_scaffold(arguments));
      case 'plugin_validate':
        return _text(_validate(arguments));
      case 'plugin_try_script':
        return _text(await _tryScript(arguments));
      default:
        return _errorText('Tool not found: $name');
    }
  }

  @override
  void close() {
    _closed = true;
  }

  String _scaffold(Map<String, dynamic> args) {
    final id = (args['id'] ?? '').toString().trim();
    final title = (args['name'] ?? '').toString().trim();
    final description = (args['description'] ?? '').toString().trim();
    final withScript = args['with_script'] as bool? ?? true;
    final manifest = <String, dynamic>{
      'schemaVersion': 2,
      'id': id.isEmpty ? 'example.plugin' : id,
      'name': title.isEmpty ? 'New plugin' : title,
      'version': '1.0.0',
      'description': description,
      'author': 'you',
      'entry': withScript ? 'main.lua' : '',
      'icon': withScript ? 'icon.svg' : '',
      'permissions': <String>[],
      'allowedHosts': <String>[],
      'settings': <dynamic>[],
      'locales': <String, dynamic>{
        'en': {'title': title.isEmpty ? 'New plugin' : title, 'description': description},
        'zh': {'title': title.isEmpty ? '新插件' : title, 'description': description},
      },
      'docs': <String, dynamic>{
        'en': 'docs/DETAIL.md',
        'zh': 'docs/DETAIL.zh.md',
      },
    };
    final files = <String, dynamic>{
      'plugin.json': const JsonEncoder.withIndent('  ').convert(manifest),
      'docs/DETAIL.md': description.isEmpty ? descriptionDoc : description,
      'docs/DETAIL.zh.md': description.isEmpty ? descriptionDoc : description,
      'icon.svg': _defaultIcon,
      if (withScript) 'main.lua': _scriptTemplate,
    };
    return const JsonEncoder.withIndent('  ').convert(files);
  }

  String _validate(Map<String, dynamic> args) {
    final issues = <Map<String, dynamic>>[];
    void add(String level, String field, String message) {
      issues.add({'level': level, 'field': field, 'message': message});
    }

    final manifest = _readManifest(args['manifest']);
    if (manifest == null) {
      add('error', 'manifest', 'manifest must be an object or a JSON string');
      return _encodeIssues(issues);
    }
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*').hasMatch(manifest.id)) {
      add('error', 'id', 'id must start with a letter or digit and use only letters, digits, dots, dashes or underscores');
    }
    if (manifest.name.trim().isEmpty) {
      add('error', 'name', 'name is required');
    }
    if (manifest.version.trim().isEmpty) {
      add('warning', 'version', 'version is empty; set something like 1.0.0');
    }
    if (manifest.isScriptable && (args['script'] ?? '').toString().trim().isEmpty) {
      add('error', 'entry', 'entry points at $manifest.entry but no script was provided');
    }
    final script = (args['script'] ?? '').toString();
    if (script.isNotEmpty && !script.contains('on_request')) {
      add('warning', 'script', 'the script never defines on_request, so it cannot change a request');
    }
    final locales = _readLocales(args['locales'], manifest.locales);
    if (!locales.containsKey('en')) {
      add('warning', 'locales.en', 'an English locale keeps the title and description readable for every fallback language');
    }
    locales.forEach((lang, locale) {
      if (locale.title.trim().isEmpty) {
        add('warning', 'locales.$lang.title', 'title is empty');
      }
    });
    final docs = _readDocs(args['docs'], manifest.docs);
    docs.forEach((lang, doc) {
      final images = RegExp(r'!\[[^\]]*\]\(([^)\s]+)\)').allMatches(doc).toList();
      if (images.length > 1) {
        add('error', 'docs.$lang', 'a detail document may hold exactly one image, found $images.length');
      }
      for (final image in images) {
        final source = image.group(1) ?? '';
        if (source.startsWith('http://') || source.startsWith('https://')) {
          add('error', 'docs.$lang.image', 'images must be relative paths inside the package: $source');
        } else if (!source.toLowerCase().endsWith('.svg')) {
          add('warning', 'docs.$lang.image', 'use an SVG preview, other formats are not rendered: $source');
        }
      }
    });
    for (final entry in manifest.previews.entries) {
      _checkSvg(entry.key, entry.value, add);
    }
    final ok = !issues.any((issue) => issue['level'] == 'error');
    return const JsonEncoder.withIndent('  ').convert({'ok': ok, 'issues': issues});
  }

  void _checkSvg(
    String name,
    String svg,
    void Function(String level, String field, String message) add,
  ) {
    if (RegExp(r'<text[\s>]', caseSensitive: false).hasMatch(svg) ||
        RegExp(r'<foreignObject', caseSensitive: false).hasMatch(svg)) {
      add('error', 'previews.$name', 'text and foreignObject are not allowed in a preview SVG');
    }
    if (RegExp(r'<script', caseSensitive: false).hasMatch(svg) ||
        RegExp(r'\son[a-z]+\s*=', caseSensitive: false).hasMatch(svg)) {
      add('error', 'previews.$name', 'scripts and event handlers are not allowed in a preview SVG');
    }
    if (RegExp(r'(href|src)\s*=\s*"(https?:)?//', caseSensitive: false).hasMatch(svg)) {
      add('error', 'previews.$name', 'external references are not allowed in a preview SVG');
    }
  }

  Future<String> _tryScript(Map<String, dynamic> args) async {
    final manifest = _readManifest(args['manifest']) ??
        const PluginManifest(id: 'try', name: 'Try', version: '0.0.0');
    final script = (args['script'] ?? '').toString();
    final values = (args['settings'] is Map)
        ? (args['settings'] as Map).cast<String, Object?>()
        : const <String, Object?>{};
    final ctx = (args['ctx'] is Map)
        ? (args['ctx'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final record = PluginRecord(
      manifest: manifest,
      script: script,
      enabled: true,
      values: values,
    );
    final result = await LuaPluginRuntime().evaluate(
      plugin: record,
      context: PluginEvalContext(
        model: (ctx['model'] ?? 'test-model').toString(),
        providerId: (ctx['provider_id'] ?? '').toString(),
        assistantId: (ctx['assistant_id'] ?? '').toString(),
        conversationId: (ctx['conversation_id'] ?? '').toString(),
        userText: (ctx['user_text'] ?? '').toString(),
        now: DateTime.tryParse((ctx['now'] ?? '').toString()) ?? DateTime.now(),
      ),
    );
    return const JsonEncoder.withIndent('  ').convert({
      'ok': result.error == null,
      'error': result.error,
      'system_prompt_append': result.systemAppend,
      'system_prompt_replace': result.systemReplace,
      'user_prefix': result.userPrefix,
      'user_suffix': result.userSuffix,
      'params': result.params,
      'requests': [
        for (final request in result.requests)
          {'kind': request.kind, 'url': request.url, 'path': request.path, 'method': request.method},
      ],
    });
  }

  String _encodeIssues(List<Map<String, dynamic>> issues) {
    return const JsonEncoder.withIndent('  ').convert({
      'ok': !issues.any((issue) => issue['level'] == 'error'),
      'issues': issues,
    });
  }

  PluginManifest? _readManifest(Object? raw) {
    Map<String, dynamic>? json;
    if (raw is Map) {
      json = raw.cast<String, dynamic>();
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) json = decoded.cast<String, dynamic>();
      } catch (_) {
        return null;
      }
    }
    if (json == null) return null;
    return PluginManifest.fromJson(json);
  }

  Map<String, PluginLocale> _readLocales(
    Object? raw,
    Map<String, PluginLocale> fallback,
  ) {
    if (raw is Map) {
      final locales = <String, PluginLocale>{};
      raw.forEach((key, value) {
        if (value is! Map) return;
        locales[key.toString()] = PluginLocale.fromJson(value.cast<String, dynamic>());
      });
      if (locales.isNotEmpty) return locales;
    }
    return fallback;
  }

  Map<String, String> _readDocs(Object? raw, Map<String, String> fallback) {
    if (raw is Map) {
      final docs = <String, String>{};
      raw.forEach((key, value) {
        if (value is String) docs[key.toString()] = value;
      });
      if (docs.isNotEmpty) return docs;
    }
    return fallback;
  }

  Map<String, dynamic> _ok(dynamic id, {required Map<String, dynamic> result}) {
    return {'jsonrpc': '2.0', 'id': id, 'result': result};
  }

  Map<String, dynamic> _error(dynamic id, {required int code, required String message}) {
    return {
      'jsonrpc': '2.0',
      'id': id,
      'error': {'code': code, 'message': message},
    };
  }

  Map<String, dynamic> _noop() => {'jsonrpc': '2.0', 'id': null, 'result': <String, dynamic>{}};

  Map<String, dynamic> _text(String text) => {
    'content': [
      {'type': 'text', 'text': text},
    ],
    'isStreaming': false,
    'isError': false,
  };

  Map<String, dynamic> _errorText(String message) => {
    'content': [
      {'type': 'text', 'text': message},
    ],
    'isStreaming': false,
    'isError': true,
  };

  List<Map<String, dynamic>> _toolDefinitions() => [
    {
      'name': 'plugin_spec',
      'description': 'Return the clab plugin package reference: files, manifest fields, locale rules, preview rules and the Lua script contract.',
      'inputSchema': {
        'type': 'object',
        'properties': <String, dynamic>{},
      },
    },
    {
      'name': 'plugin_scaffold',
      'description': 'Generate the files of a new plugin package as a JSON object keyed by relative path.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'id': {'type': 'string', 'description': 'Reverse-domain style id, for example com.example.pomodoro.'},
          'name': {'type': 'string', 'description': 'Human readable title.'},
          'description': {'type': 'string'},
          'with_script': {'type': 'boolean', 'description': 'Include a Lua entry script, default true.'},
        },
        'required': ['id', 'name'],
      },
    },
    {
      'name': 'plugin_validate',
      'description': 'Validate a manifest, locale map, detail documents and optional script, and list problems with their field paths.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'manifest': {'type': 'object', 'description': 'plugin.json content, or the same JSON as a string.'},
          'script': {'type': 'string'},
          'locales': {'type': 'object'},
          'docs': {'type': 'object', 'description': 'Language to markdown detail document.'},
        },
        'required': ['manifest'],
      },
    },
    {
      'name': 'plugin_try_script',
      'description': 'Run a plugin script once in the sandbox with the given settings and context and return what it changed.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'manifest': {'type': 'object'},
          'script': {'type': 'string'},
          'settings': {'type': 'object'},
          'ctx': {'type': 'object'},
        },
        'required': ['script'],
      },
    },
  ];
}

const String descriptionDoc =
    'Describe what the plugin changes, when to use it, and what happens when it is switched off.';

const String _defaultIcon = r'''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
  <path d="M12 3v6M12 15v6M3 12h6M15 12h6"/>
  <circle cx="12" cy="12" r="3"/>
</svg>
''';

const String _scriptTemplate = r'''
-- Called once per request. Return a table to change it.
-- Available: ctx.model, ctx.provider_id, ctx.assistant_id,
--            ctx.conversation_id, ctx.user_text, ctx.now,
--            clab.settings.<key>, clab.log(text), clab.json_decode(text)
function on_request(ctx)
  local note = clab.settings.note or ''
  if note == '' then
    return {}
  end
  return { system_prompt_append = '\n\n' .. note }
end
''';

const String _specText = r'''
clab plugin package (DeepSeek Harness style bundle)
===================================================

Layout
  plugin.json            manifest, required
  locale/<lang>.json     meta.title, meta.description, meta.detail
  icon.svg               icon, black strokes on transparent background
  docs/DETAIL.md         English detail document
  docs/DETAIL.<lang>.md  other languages, referenced from meta.detail
  main.lua               optional entry script

manifest fields
  schemaVersion  2
  id             required, letters digits dots dashes and underscores
  name           fallback title used when no locale matches
  version        1.0.0 style
  description    one sentence: what it changes and when it matters
  author         optional
  entry          optional script path, empty for a declarative plugin
  icon           optional file name inside the package
  permissions    network and files, both need an explicit user grant
  allowedHosts   hosts a network request may reach, a leading dot matches the suffix
  locales        language to title, description, detail (detail is a path)
  docs           language to markdown, used by the detail page
  previews       language to inline SVG preview, width 640 height 300 viewBox "0 0 640 300"
  settings       field list; each field has key, label, type and optional hint, default, min, max, options

setting field types
  text, textarea, toggle, select, number, slider

detail document rules
  exactly one image, written as ![alt](docs/preview.svg), or none at all
  a preview SVG may not use text, foreignObject, scripts, event handlers or external references
  keep the preview under 5 MiB

script contract
  define function on_request(ctx) and return a table
  system_prompt_append   text appended to the system prompt
  system_prompt_replace  replaces the system prompt entirely, wins over append
  user_prefix, user_suffix  wrapped around the last user message
  params                 numeric overrides, for example temperature
  requests               list of { kind = 'http', url = ... } or { kind = 'file', path = ... }
                         the host runs them and calls on_request again with clab.results

workflow
  1 plugin_spec, then plugin_scaffold for the skeleton
  2 write the files into the workspace with the file tools
  3 plugin_validate until it returns ok
  4 plugin_try_script to see the prompt the model would receive
  5 import the folder or the zipped package in Settings - Plugins
''';