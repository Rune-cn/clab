
import 'dart:convert';

import 'package:mcp_client/mcp_client.dart' as mcp;

import '../clab_fetch/clab_fetch_server.dart';
import 'plugin_package.dart';

/// @clab/plugin-dev - an in-memory MCP server that helps an assistant write
/// clab plugin packages.
///
/// The tools take and return plain text or JSON, so the model can move a
/// package between the workspace and this server with its file tools.
class PluginDevMcpServerEngine implements ClabInMemoryMcpEngine {
  bool _closed = false;

  static const JsonEncoder _encoder = JsonEncoder.withIndent('  ');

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

  @override
  void close() {
    _closed = true;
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
              'serverInfo': {'name': '@clab/plugin-dev', 'version': '0.2.0'},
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
          return _callTool(id, name, arguments);
        case mcp.McpProtocol.methodInitialized:
          return _noop();
        default:
          if (id == null) return _noop();
          return _error(
            id,
            code: -32601,
            message: 'Method not found: $method',
          );
      }
    } catch (error) {
      return _error(null, code: -32603, message: 'Internal error: $error');
    }
  }

  Map<String, dynamic> _callTool(
    dynamic id,
    String name,
    Map<String, dynamic> arguments,
  ) {
    switch (name) {
      case 'plugin_spec':
        return _ok(id, result: _text(pluginPackageSpec));
      case 'plugin_scaffold':
        final files = buildPluginScaffold(arguments);
        return _ok(
          id,
          result: _text(
            _encoder.convert(<String, dynamic>{
              'ok': true,
              'note': 'Write every entry to exactly that relative path below the '
                  'package root, then call plugin_validate on the same map.',
              'files': files,
            }),
          ),
        );
      case 'plugin_validate':
        return _ok(
          id,
          result: _text(_encoder.convert(validatePluginPackage(arguments))),
        );
      case 'plugin_try_load':
        return _ok(
          id,
          result: _text(_encoder.convert(loadPluginPackage(arguments))),
        );
      case 'plugin_try_script':
        final report = loadPluginPackage(arguments);
        report['deprecated'] = true;
        report['notice'] = 'plugin_try_script is now plugin_try_load: clab no '
            'longer runs a script here, it reports whether the package could be '
            'loaded instead.';
        return _ok(id, result: _text(_encoder.convert(report)));
      default:
        return _error(id, code: -32602, message: 'Unknown tool: $name');
    }
  }

  Map<String, dynamic> _ok(dynamic id, {required Map<String, dynamic> result}) {
    return {'jsonrpc': '2.0', 'id': id, 'result': result};
  }

  Map<String, dynamic> _error(
    dynamic id, {
    required int code,
    required String message,
  }) {
    return {
      'jsonrpc': '2.0',
      'id': id,
      'error': {'code': code, 'message': message},
    };
  }

  Map<String, dynamic> _noop() => {
        'jsonrpc': '2.0',
        'id': null,
        'result': <String, dynamic>{},
      };

  Map<String, dynamic> _text(String text) => {
        'content': [
          {'type': 'text', 'text': text},
        ],
        'isStreaming': false,
        'isError': false,
      };

  List<Map<String, dynamic>> _toolDefinitions() => [
        {
          'name': 'plugin_spec',
          'description': 'Return the clab plugin package specification: the '
              'package layout, the package.json fields and both icon export '
              'forms, the files list, the locale file shape, the four icon '
              'formats and the 256 KiB cap, the detail document rules with the '
              '1 MiB and 5 MiB caps, the README fallback, the settings schema '
              'and the tools and slots declarations.',
          'inputSchema': {
            'type': 'object',
            'properties': <String, dynamic>{},
          },
        },
        {
          'name': 'plugin_scaffold',
          'description': 'Generate a complete plugin package as a JSON object '
              'keyed by relative path: package.json, plugin.json, locale files, '
              'icon.svg, docs/DETAIL.md, docs/preview.svg and README.md, plus '
              'index.js and main.lua when a tool is requested. The result passes '
              'plugin_validate.',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'id': {
                'type': 'string',
                'description': 'Plugin id, lowercase dots and dashes, for example '
                    'demo.pomodoro.',
              },
              'name': {'type': 'string', 'description': 'Human readable title.'},
              'description': {
                'type': 'string',
                'description': 'One sentence on what the plugin changes.',
              },
              'languages': {
                'type': 'array',
                'items': {'type': 'string'},
                'description': 'Language tags to generate, default en and zh.',
              },
              'with_tool': {
                'type': 'boolean',
                'description': 'Also generate index.js and main.lua with one echo '
                    'tool, default false.',
              },
            },
            'required': ['id', 'name'],
          },
        },
        {
          'name': 'plugin_validate',
          'description': 'Validate a plugin package given as a file map and '
              'return ok plus problems, each with the file path and the field '
              'path. The rules are the ones clab uses when it imports a package.',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'files': {
                'type': 'object',
                'description': 'Package files keyed by relative path, the shape '
                    'plugin_scaffold returns. Content is text, a byte list or '
                    '{"base64": "..."} for binary icons.',
              },
            },
            'required': ['files'],
          },
        },
        {
          'name': 'plugin_try_load',
          'description': 'Validate a package and report whether clab could load '
              'it: the resolved entry, whether the entry file exists, whether '
              'package.json parses, the declared tools and slots, and whether '
              'the Lua entry defines the declared handlers. Nothing is executed.',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'files': {
                'type': 'object',
                'description': 'Package files keyed by relative path.',
              },
            },
            'required': ['files'],
          },
        },
        {
          'name': 'plugin_try_script',
          'description': 'Deprecated alias of plugin_try_load: clab no longer '
              'runs a plugin script through this server. Kept so older prompts '
              'do not break.',
          'inputSchema': {
            'type': 'object',
            'properties': {
              'files': {
                'type': 'object',
                'description': 'Package files keyed by relative path.',
              },
            },
            'required': ['files'],
          },
        },
      ];
}
