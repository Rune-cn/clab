import 'dart:convert';

import 'package:mcp_client/mcp_client.dart' as mcp;

import '../../../models/plugin.dart';
import '../../../plugins/lua_plugin_runtime.dart';
import '../clab_fetch/clab_fetch_server.dart';

/// Prefix every exposed tool carries so a plugin tool can never shadow a
/// first-party MCP tool with the same name.
const String pluginToolPrefix = 'plugin_';

/// Marker the generated Lua wrapper puts in front of a failure payload.
const String pluginLuaErrorPrefix = '@@clab-error@@';

/// Loads the installed plugin catalog.
typedef PluginToolsLoader = Future<List<PluginRecord>> Function();

/// Runs one plugin tool.
///
/// [argumentsJson] is the MCP arguments object encoded as JSON: the plugin
/// function receives that single string, so a script never needs a host-side
/// Lua table decoder.
typedef PluginToolRunner =
    Future<PluginToolOutcome> Function({
      required PluginRecord plugin,
      required PluginTool tool,
      required String argumentsJson,
    });

/// What one plugin tool call produced.
class PluginToolOutcome {
  const PluginToolOutcome.success(this.text) : error = null;

  const PluginToolOutcome.failure(this.error) : text = '';

  final String text;
  final String? error;

  bool get isError => error != null;
}

/// The value a plugin returned through the generated Lua wrapper.
class PluginLuaValue {
  const PluginLuaValue({this.value, this.error});

  final Object? value;
  final String? error;

  bool get isError => error != null;

  /// Plain text for a string result, JSON for everything else.
  String get text {
    final current = value;
    if (current == null) return '';
    if (current is String) return current;
    if (current is num || current is bool) return current.toString();
    return jsonEncode(current);
  }
}

/// Generates the Lua that runs one plugin function inside the sandbox.
///
/// The plugin contract only exposes on_request, and the runtime destroys the
/// state after one call, so the bridge appends a shadowing on_request
/// definition and carries the value out through system_prompt_append.
class PluginLuaBridge {
  const PluginLuaBridge._();

  /// [script] with a wrapper that calls [function] with [argumentsJson].
  static String toolScript({
    required String script,
    required String function,
    required String argumentsJson,
  }) {
    final segments = function
        .split('.')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    final target = stringLiteral(function);
    final path = segments.map(stringLiteral).join(', ');
    final buffer = StringBuffer();
    buffer.writeln(script);
    buffer.writeln();
    buffer.writeln('-- clab runtime: generated plugin tool bridge');
    buffer.writeln(_luaHelpers);
    buffer.writeln('local __clab_path = {$path}');
    buffer.writeln('local __clab_arguments = ${stringLiteral(argumentsJson)}');
    buffer.writeln(r'local function __clab_resolve()');
    buffer.writeln(r'  local current = _G');
    buffer.writeln(r'  if type(current) ~= "table" then return nil end');
    buffer.writeln(r'  for index = 1, #__clab_path do');
    buffer.writeln(r'    if type(current) ~= "table" then return nil end');
    buffer.writeln(r'    current = current[__clab_path[index]]');
    buffer.writeln(r'  end');
    buffer.writeln(r'  return current');
    buffer.writeln(r'end');
    buffer.writeln(r'function on_request(ctx)');
    buffer.writeln(r'  local target = __clab_resolve()');
    buffer.writeln(r'  if type(target) ~= "function" then');
    buffer.writeln(
      '    return { system_prompt_append = __clab_fail("handler_not_found", $target) }',
    );
    buffer.writeln(r'  end');
    buffer.writeln(r'  local ok, output = pcall(target, __clab_arguments)');
    buffer.writeln(r'  if not ok then');
    buffer.writeln(
      r'    return { system_prompt_append = __clab_fail("lua_error", tostring(output)) }',
    );
    buffer.writeln(r'  end');
    buffer.writeln(r'  return { system_prompt_append = __clab_encode(output, 0, {}) }');
    buffer.writeln(r'end');
    return buffer.toString();
  }

  /// [script] with a wrapper that evaluates [expression].
  static String expressionScript({
    required String script,
    required String expression,
  }) {
    final buffer = StringBuffer();
    buffer.writeln(script);
    buffer.writeln();
    buffer.writeln('-- clab runtime: generated slot expression bridge');
    buffer.writeln(_luaHelpers);
    buffer.writeln('local __clab_expression = function() return ($expression) end');
    buffer.writeln(r'function on_request(ctx)');
    buffer.writeln(r'  local ok, output = pcall(__clab_expression)');
    buffer.writeln(r'  if not ok then');
    buffer.writeln(
      r'    return { system_prompt_append = __clab_fail("lua_error", tostring(output)) }',
    );
    buffer.writeln(r'  end');
    buffer.writeln(r'  return { system_prompt_append = __clab_encode(output, 0, {}) }');
    buffer.writeln(r'end');
    return buffer.toString();
  }

  /// Reads the wrapper payload out of system_prompt_append.
  static PluginLuaValue decode(String? append) {
    final payload = append ?? '';
    if (payload.startsWith(pluginLuaErrorPrefix)) {
      final body = payload.substring(pluginLuaErrorPrefix.length);
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map) {
          final message = decoded['message'];
          final code = decoded['error'];
          if (message == null) return PluginLuaValue(error: body);
          return PluginLuaValue(
            error: code == null
                ? message.toString()
                : '$code: $message',
          );
        }
      } catch (_) {
        // Not JSON: fall through and report the raw payload.
      }
      return PluginLuaValue(error: body);
    }
    if (payload.isEmpty) return const PluginLuaValue(value: '');
    try {
      return PluginLuaValue(value: jsonDecode(payload));
    } catch (_) {
      return PluginLuaValue(value: payload);
    }
  }

  /// A Lua short string literal for [value].
  static String stringLiteral(String value) {
    final buffer = StringBuffer('"');
    for (final rune in value.runes) {
      switch (rune) {
        case 0x22:
          buffer.write(r'\"');
        case 0x5C:
          buffer.write(r'\\');
        case 0x0A:
          buffer.write(r'\n');
        case 0x0D:
          buffer.write(r'\r');
        case 0x09:
          buffer.write(r'\t');
        default:
          if (rune < 0x20 || rune == 0x7F) {
            buffer.write('\\${rune.toString().padLeft(3, '0')}');
          } else {
            buffer.writeCharCode(rune);
          }
      }
    }
    buffer.write('"');
    return buffer.toString();
  }
}

class _ExposedTool {
  const _ExposedTool({
    required this.plugin,
    required this.tool,
    required this.name,
  });

  final PluginRecord plugin;
  final PluginTool tool;
  final String name;
}

/// @clab/plugin-tools - exposes the tools every enabled plugin declares to the
/// model as one in-memory MCP server.
///
/// Each tool is the plugin's own Lua function: the server hides the script
/// plumbing (a shadowing on_request) behind [PluginLuaBridge] and returns the
/// function's value unchanged.
class PluginToolsServerEngine implements ClabInMemoryMcpEngine {
  PluginToolsServerEngine({
    required this.loadPlugins,
    this.runTool,
    PluginEvalContext Function()? buildContext,
  }) : _buildContext = buildContext ?? _emptyContext;

  final PluginToolsLoader loadPlugins;
  final PluginToolRunner? runTool;
  final PluginEvalContext Function() _buildContext;
  final LuaPluginRuntime _runtime = const LuaPluginRuntime();

  /// Always exposed, so the server never presents an empty tool list.
  static const String catalogToolName = 'plugin_tools_catalog';

  static final Map<String, String> _ownerByTool = <String, String>{};

  /// Plugin id that exposed [toolName] in the most recent catalogue build.
  static String? ownerOfTool(String toolName) => _ownerByTool[toolName];

  /// Whether [toolName] may reach the model. Tools whose plugin is not
  /// switched on for the current assistant are dropped; a tool no plugin owns
  /// (the catalogue, another server's tools) is always kept.
  static bool isToolAllowed(
    String toolName, {
    required bool Function(String pluginId) isEffective,
  }) {
    final owner = _ownerByTool[toolName];
    if (owner == null) return true;
    return isEffective(owner);
  }

  static const String _catalogDescription =
      'List every installed plugin with its runtime, enabled state and the '
      'tools this server exposes for it. Use this when a plugin tool is '
      'missing, or when a plugin runs inside @clab/node-host instead.';

  bool _closed = false;

  static PluginEvalContext _emptyContext() => PluginEvalContext(
    model: '',
    providerId: '',
    assistantId: '',
    conversationId: '',
    userText: '',
    now: DateTime.now(),
  );

  @override
  Future<dynamic> handleMessage(dynamic message) async {
    if (_closed) return null;
    if (message is List) {
      final out = <dynamic>[];
      for (final entry in message) {
        out.add(await _handleSingle(entry));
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
              'serverInfo': {'name': '@clab/plugin-tools', 'version': '0.1.0'},
              'protocolVersion': mcp.McpProtocol.defaultVersion,
              'capabilities': {
                'tools': {'listChanged': false},
              },
            },
          );
        case mcp.McpProtocol.methodListTools:
          final catalog = await _catalog();
          return _ok(
            id,
            result: {
              'tools': [
                _catalogToolDefinition(),
                for (final tool in catalog) _toolDefinition(tool),
              ],
            },
          );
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
    } catch (error) {
      return _error(null, code: -32603, message: 'Internal error: $error');
    }
  }

  Future<Map<String, dynamic>> _callTool(
    String name,
    Map<String, dynamic> arguments,
  ) async {
    if (name == catalogToolName) {
      return _text(await _catalogReport());
    }
    final catalog = await _catalog();
    _ExposedTool? exposed;
    for (final candidate in catalog) {
      if (candidate.name != name) continue;
      exposed = candidate;
      break;
    }
    if (exposed == null) {
      return _failureText(
        'unknown_tool',
        'no plugin tool is exposed as "$name"; call $catalogToolName to see '
        'what this server offers',
      );
    }
    String argumentsJson;
    try {
      argumentsJson = jsonEncode(arguments);
    } catch (error) {
      return _failureText(
        'invalid_arguments',
        'the tool arguments cannot be encoded as JSON: $error',
        tool: name,
      );
    }
    PluginToolOutcome outcome;
    try {
      outcome = await _run(
        plugin: exposed.plugin,
        tool: exposed.tool,
        argumentsJson: argumentsJson,
      );
    } catch (error) {
      return _failureText('tool_failed', error.toString(), tool: name);
    }
    if (outcome.isError) {
      return _failureText('tool_failed', outcome.error!, tool: name);
    }
    return _text(outcome.text);
  }

  Future<PluginToolOutcome> _run({
    required PluginRecord plugin,
    required PluginTool tool,
    required String argumentsJson,
  }) {
    if (plugin.runsInNodeHost) {
      // JavaScript plugins register their tools in @clab/node-host; running the
      // script through the Lua VM would fail with a syntax error.
      return Future<PluginToolOutcome>.value(
        PluginToolOutcome.failure(
          '${plugin.manifest.id} runs inside @clab/node-host; enable that '
          'server to call ${tool.name}',
        ),
      );
    }
    final runner = runTool;
    if (runner != null) {
      return runner(plugin: plugin, tool: tool, argumentsJson: argumentsJson);
    }
    return _runInLua(plugin: plugin, tool: tool, argumentsJson: argumentsJson);
  }

  Future<PluginToolOutcome> _runInLua({
    required PluginRecord plugin,
    required PluginTool tool,
    required String argumentsJson,
  }) async {
    final function = tool.handler.trim().isEmpty
        ? tool.name.trim()
        : tool.handler.trim();
    final record = PluginRecord(
      manifest: plugin.manifest,
      script: PluginLuaBridge.toolScript(
        script: plugin.script,
        function: function,
        argumentsJson: argumentsJson,
      ),
      builtIn: plugin.builtIn,
      enabled: true,
      granted: plugin.granted,
      values: plugin.values,
    );
    PluginEvalResult result;
    try {
      result = await _runtime.evaluate(plugin: record, context: _buildContext());
    } catch (error) {
      return PluginToolOutcome.failure(
        'the plugin could not be started: $error',
      );
    }
    final failure = result.error;
    if (failure != null) {
      return PluginToolOutcome.failure('the plugin script failed: $failure');
    }
    final decoded = PluginLuaBridge.decode(result.systemAppend);
    if (decoded.isError) return PluginToolOutcome.failure(decoded.error!);
    return PluginToolOutcome.success(decoded.text);
  }

  Future<List<_ExposedTool>> _catalog() async {
    List<PluginRecord> plugins;
    try {
      plugins = await loadPlugins();
    } catch (_) {
      plugins = const <PluginRecord>[];
    }
    final used = <String>{};
    final tools = <_ExposedTool>[];
    final owners = <String, String>{};
    for (final plugin in plugins) {
      if (!plugin.enabled) continue;
      // Tools of JavaScript plugins are registered by @clab/node-host itself.
      if (plugin.runsInNodeHost) continue;
      final manifest = plugin.manifest;
      if (manifest.tools.isEmpty) continue;
      for (final tool in manifest.tools) {
        final name = _uniqueName(_exposedName(manifest.id, tool.name), used);
        owners[name] = manifest.id;
        tools.add(_ExposedTool(plugin: plugin, tool: tool, name: name));
      }
    }
    _ownerByTool
      ..clear()
      ..addAll(owners);
    return tools;
  }

  Map<String, dynamic> _toolDefinition(_ExposedTool exposed) {
    final tool = exposed.tool;
    final description = tool.description.trim();
    return {
      'name': exposed.name,
      'description': description.isEmpty
          ? 'Run ${tool.name} from the ${exposed.plugin.manifest.name} plugin.'
          : description,
      'inputSchema': _inputSchema(tool),
    };
  }

  Map<String, dynamic> _inputSchema(PluginTool tool) {
    final raw = tool.parameters;
    if (raw.isEmpty) {
      return {'type': 'object', 'properties': <String, dynamic>{}};
    }
    final schema = <String, dynamic>{};
    raw.forEach((key, value) => schema[key.toString()] = value);
    schema['type'] = (schema['type'] ?? 'object').toString();
    if (schema['properties'] is! Map) {
      schema['properties'] = <String, dynamic>{};
    }
    return schema;
  }

  Map<String, dynamic> _catalogToolDefinition() => {
    'name': catalogToolName,
    'description': _catalogDescription,
    'inputSchema': {'type': 'object', 'properties': <String, dynamic>{}},
  };

  Future<String> _catalogReport() async {
    List<PluginRecord> plugins;
    try {
      plugins = await loadPlugins();
    } catch (_) {
      plugins = const <PluginRecord>[];
    }
    final exposed = await _catalog();
    final exposedByPlugin = <String, List<String>>{};
    for (final tool in exposed) {
      exposedByPlugin
          .putIfAbsent(tool.plugin.manifest.id, () => <String>[])
          .add(tool.name);
    }
    final entries = <Map<String, dynamic>>[];
    for (final plugin in plugins) {
      final manifest = plugin.manifest;
      final names = exposedByPlugin[manifest.id] ?? const <String>[];
      final note = _catalogNote(plugin, names.length);
      entries.add({
        'id': manifest.id,
        'name': manifest.name,
        'enabled': plugin.enabled,
        'runtime': plugin.runsInNodeHost ? 'node' : 'lua',
        'declaredTools': [for (final tool in manifest.tools) tool.name],
        'tools': names,
        if (note != null) 'note': note,
      });
    }
    return const JsonEncoder.withIndent('  ').convert({
      'server': '@clab/plugin-tools',
      'exposedTools': exposed.length + 1,
      'plugins': entries,
    });
  }

  String? _catalogNote(PluginRecord plugin, int exposedCount) {
    if (!plugin.enabled) return 'the plugin is turned off';
    if (plugin.runsInNodeHost) {
      return 'runs inside @clab/node-host; enable that server to call its tools';
    }
    if (plugin.manifest.tools.isEmpty) return 'the manifest declares no tools';
    if (plugin.script.trim().isEmpty) {
      return 'the plugin has no script, so its tools cannot run';
    }
    if (exposedCount == 0) return 'the plugin tools are not exposed';
    return null;
  }

  static String _exposedName(String pluginId, String toolName) {
    final base = '$pluginToolPrefix${_slug(pluginId)}_${_slug(toolName)}';
    return base.length <= 64 ? base : base.substring(0, 64);
  }

  static String _slug(String value) {
    final cleaned = value
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'tool' : cleaned;
  }

  static String _uniqueName(String base, Set<String> used) {
    var candidate = base;
    var index = 2;
    while (!used.add(candidate)) {
      final suffix = '_$index';
      final room = 64 - suffix.length;
      final stem = base.length > room ? base.substring(0, room) : base;
      candidate = stem + suffix;
      index += 1;
    }
    return candidate;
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

  Map<String, dynamic> _errorText(String text) => {
    'content': [
      {'type': 'text', 'text': text},
    ],
    'isStreaming': false,
    'isError': true,
  };

  /// A machine readable failure: the model sees which call failed and why.
  Map<String, dynamic> _failureText(
    String code,
    String message, {
    String? tool,
  }) {
    return _errorText(
      jsonEncode({
        'error': code,
        if (tool != null) 'tool': tool,
        'message': message,
      }),
    );
  }
}

const String _luaHelpers = r'''
-- clab runtime helpers: JSON out, structured failures in.
local __clab_prefix = "@@clab-error@@"

local function __clab_quote(text)
  local out = { '"' }
  for index = 1, #text do
    local byte = string.byte(text, index)
    if byte == 34 then
      out[#out + 1] = '\\"'
    elseif byte == 92 then
      out[#out + 1] = '\\\\'
    elseif byte == 10 then
      out[#out + 1] = '\\n'
    elseif byte == 13 then
      out[#out + 1] = '\\r'
    elseif byte == 9 then
      out[#out + 1] = '\\t'
    elseif byte < 32 then
      out[#out + 1] = string.format('\\u%04X', byte)
    else
      out[#out + 1] = string.char(byte)
    end
  end
  out[#out + 1] = '"'
  return table.concat(out)
end

local function __clab_encode(value, depth, seen)
  local kind = type(value)
  if value == nil then
    return 'null'
  end
  if kind == 'boolean' then
    if value then
      return 'true'
    end
    return 'false'
  end
  if kind == 'number' then
    if value ~= value or value == math.huge or value == -math.huge then
      return 'null'
    end
    if value == math.floor(value) and math.abs(value) < 1e15 then
      return string.format('%.0f', value)
    end
    return string.format('%.14g', value)
  end
  if kind == 'string' then
    return __clab_quote(value)
  end
  if kind ~= 'table' then
    return __clab_quote(tostring(value))
  end
  if depth > 6 then
    return __clab_quote('<depth>')
  end
  if seen[value] then
    return __clab_quote('<cycle>')
  end
  seen[value] = true
  local count = 0
  local highest = 0
  for key in pairs(value) do
    count = count + 1
    if type(key) == 'number' and key > highest then
      highest = key
    end
  end
  local out
  if count == 0 then
    out = '{}'
  elseif count == highest then
    local items = {}
    for index = 1, highest do
      items[#items + 1] = __clab_encode(value[index], depth + 1, seen)
    end
    out = '[' .. table.concat(items, ',') .. ']'
  else
    local items = {}
    for key, item in pairs(value) do
      if type(item) ~= 'function' then
        items[#items + 1] = __clab_quote(tostring(key)) .. ':' .. __clab_encode(item, depth + 1, seen)
      end
    end
    out = '{' .. table.concat(items, ',') .. '}'
  end
  seen[value] = nil
  return out
end

function __clab_fail(code, message)
  return __clab_prefix .. '{"error":' .. __clab_quote(tostring(code)) .. ',"message":' .. __clab_quote(tostring(message)) .. '}'
end
''';
