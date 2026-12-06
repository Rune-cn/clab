import 'dart:convert';

import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/services/mcp/plugin_tools/plugin_tools_server.dart';
import 'package:flutter_test/flutter_test.dart';

PluginRecord _plugin({
  String id = 'weather',
  String name = 'Weather',
  bool enabled = true,
  List<PluginTool> tools = const <PluginTool>[],
  String script = '',
}) {
  return PluginRecord(
    manifest: PluginManifest(id: id, name: name, tools: tools),
    script: script,
    enabled: enabled,
  );
}

Future<Map<String, dynamic>> _request(
  PluginToolsServerEngine engine,
  String method, [
  Map<String, dynamic> params = const <String, dynamic>{},
]) async {
  final response = await engine.handleMessage(<String, dynamic>{
    'jsonrpc': '2.0',
    'id': 7,
    'method': method,
    'params': params,
  });
  return (response as Map).cast<String, dynamic>();
}

List<Map<String, dynamic>> _tools(Map<String, dynamic> response) {
  final result = (response['result'] as Map).cast<String, dynamic>();
  return (result['tools'] as List).cast<Map<String, dynamic>>();
}

Map<String, dynamic> _content(Map<String, dynamic> response) {
  final result = (response['result'] as Map).cast<String, dynamic>();
  return ((result['content'] as List).first as Map).cast<String, dynamic>();
}

PluginToolsServerEngine _engine(List<PluginRecord> plugins, {PluginToolRunner? runTool}) {
  return PluginToolsServerEngine(loadPlugins: () async => plugins, runTool: runTool);
}

void main() {
  test('initialize reports the plugin tools server', () async {
    final response = await _request(_engine(const <PluginRecord>[]), 'initialize');
    final result = (response['result'] as Map).cast<String, dynamic>();
    final info = (result['serverInfo'] as Map).cast<String, dynamic>();
    expect(info['name'], '@clab/plugin-tools');
    expect(result['protocolVersion'], isNotNull);
  });

  test('tools/list exposes namespaced tools of enabled plugins only', () async {
    final engine = _engine(<PluginRecord>[
      _plugin(
        tools: const <PluginTool>[
          PluginTool(
            name: 'forecast',
            description: 'Read the forecast',
            parameters: <String, Object?>{'type': 'object'},
          ),
        ],
      ),
      _plugin(
        id: 'off',
        name: 'Off',
        enabled: false,
        tools: const <PluginTool>[PluginTool(name: 'hidden')],
      ),
      _plugin(id: 'empty', name: 'Empty'),
    ]);

    final tools = _tools(await _request(engine, 'tools/list'));

    expect(tools.map((tool) => tool['name']), <String>['plugin_weather_forecast']);
    expect(tools.single['description'], 'Read the forecast');
    final schema = (tools.single['inputSchema'] as Map).cast<String, dynamic>();
    expect(schema['type'], 'object');
    expect(schema['properties'], isEmpty);
  });

  test('tools/list keeps colliding names unique', () async {
    final engine = _engine(<PluginRecord>[
      _plugin(id: 'a.b', tools: const <PluginTool>[PluginTool(name: 'run')]),
      _plugin(id: 'a_b', tools: const <PluginTool>[PluginTool(name: 'run')]),
    ]);

    final names = _tools(await _request(engine, 'tools/list')).map((tool) => tool['name']).toList();

    expect(names, <String>['plugin_a_b_run', 'plugin_a_b_run_2']);
  });

  test('tools/call passes the arguments as JSON and returns the plugin value', () async {
    String? seenArguments;
    String? seenHandler;
    final engine = _engine(
      <PluginRecord>[
        _plugin(
          tools: const <PluginTool>[
            PluginTool(name: 'forecast', handler: 'weather.forecast'),
          ],
        ),
      ],
      runTool:
          ({
            required PluginRecord plugin,
            required PluginTool tool,
            required String argumentsJson,
          }) async {
            seenArguments = argumentsJson;
            seenHandler = tool.handler;
            return const PluginToolOutcome.success('sunny');
          },
    );

    final response = await _request(engine, 'tools/call', <String, dynamic>{
      'name': 'plugin_weather_forecast',
      'arguments': <String, dynamic>{'city': 'Oslo'},
    });

    expect(seenArguments, '{"city":"Oslo"}');
    expect(seenHandler, 'weather.forecast');
    expect(_content(response)['text'], 'sunny');
    expect((response['result'] as Map)['isError'], isFalse);
  });

  test('tools/call reports an unknown tool as a structured error', () async {
    final response = await _request(
      _engine(<PluginRecord>[
        _plugin(tools: const <PluginTool>[PluginTool(name: 'forecast')]),
      ]),
      'tools/call',
      <String, dynamic>{'name': 'plugin_weather_missing', 'arguments': <String, dynamic>{}},
    );

    final content = _content(response);
    expect((response['result'] as Map)['isError'], isTrue);
    final payload = jsonDecode(content['text'] as String) as Map;
    expect(payload['error'], 'unknown_tool');
  });

  test('tools/call turns a runner failure into a structured error', () async {
    final engine = _engine(
      <PluginRecord>[
        _plugin(tools: const <PluginTool>[PluginTool(name: 'forecast')]),
      ],
      runTool:
          ({
            required PluginRecord plugin,
            required PluginTool tool,
            required String argumentsJson,
          }) async => const PluginToolOutcome.failure('boom'),
    );

    final response = await _request(engine, 'tools/call', <String, dynamic>{
      'name': 'plugin_weather_forecast',
      'arguments': <String, dynamic>{},
    });
    final content = _content(response);

    expect((response['result'] as Map)['isError'], isTrue);
    final payload = jsonDecode(content['text'] as String) as Map;
    expect(payload['error'], 'tool_failed');
    expect(payload['message'], 'boom');
    expect(payload['tool'], 'plugin_weather_forecast');
  });

  test('a message that is not an object is rejected', () async {
    final response = await _engine(const <PluginRecord>[]).handleMessage(7);
    final error = (response as Map)['error'] as Map;
    expect(error['code'], -32600);
  });

  test('close stops the engine from answering', () async {
    final engine = _engine(const <PluginRecord>[]);
    engine.close();
    expect(await engine.handleMessage(<String, dynamic>{'jsonrpc': '2.0', 'id': 1}), isNull);
  });

  test('toolScript appends a shadowing on_request for the handler', () {
    final script = PluginLuaBridge.toolScript(
      script: 'function weather() end',
      function: 'weather.forecast',
      argumentsJson: '{"city":"Oslo"}',
    );

    expect(script, contains('function weather() end'));
    expect(script, contains('function on_request(ctx)'));
    expect(script, contains('__clab_resolve'));
    expect(script, contains('"weather", "forecast"'));
    expect(script, contains('"{\\"city\\":\\"Oslo\\"}"'));
  });

  test('stringLiteral escapes quotes and backslashes', () {
    expect(PluginLuaBridge.stringLiteral('a"b\\c'), '"a\\"b\\\\c"');
  });

  test('decode unwraps a structured failure and keeps plain values', () {
    final failure = PluginLuaBridge.decode(
      '$pluginLuaErrorPrefix{"error":"lua_error","message":"boom"}',
    );
    expect(failure.isError, isTrue);
    expect(failure.error, 'lua_error: boom');

    expect(PluginLuaBridge.decode('"hi"').text, 'hi');
    expect(PluginLuaBridge.decode('{"a":1}').text, '{"a":1}');
    expect(PluginLuaBridge.decode('').text, '');
  });
}
