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
  Map<String, String> files = const <String, String>{},
}) {
  return PluginRecord(
    manifest: PluginManifest(id: id, name: name, tools: tools),
    script: script,
    enabled: enabled,
    files: files,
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

    expect(tools.map((tool) => tool['name']), <String>[
      PluginToolsServerEngine.catalogToolName,
      'plugin_weather_forecast',
    ]);
    final exposed = tools.last;
    expect(exposed['description'], 'Read the forecast');
    final schema = (exposed['inputSchema'] as Map).cast<String, dynamic>();
    expect(schema['type'], 'object');
    expect(schema['properties'], isEmpty);
  });

  test('tools/list always offers the catalog tool', () async {
    final tools = _tools(await _request(_engine(const <PluginRecord>[]), 'tools/list'));

    expect(tools, hasLength(1));
    expect(tools.single['name'], PluginToolsServerEngine.catalogToolName);
    expect(tools.single['inputSchema'], isA<Map>());
  });

  test('tools/list leaves node-host plugins to @clab/node-host', () async {
    final engine = _engine(<PluginRecord>[
      _plugin(
        id: 'js',
        name: 'Js',
        tools: const <PluginTool>[PluginTool(name: 'search')],
        files: const <String, String>{'index.mjs': 'export {}'},
      ),
    ]);

    final names = _tools(await _request(engine, 'tools/list'))
        .map((tool) => tool['name'])
        .toList();

    expect(names, <String>[PluginToolsServerEngine.catalogToolName]);
  });

  test('the catalog tool explains every plugin it lists', () async {
    final engine = _engine(<PluginRecord>[
      _plugin(
        tools: const <PluginTool>[PluginTool(name: 'forecast')],
        script: 'function on_request(ctx) end',
      ),
      _plugin(id: 'off', name: 'Off', enabled: false),
      _plugin(
        id: 'js',
        name: 'Js',
        tools: const <PluginTool>[PluginTool(name: 'search')],
        files: const <String, String>{'index.mjs': 'export {}'},
      ),
    ]);

    final response = await _request(engine, 'tools/call', <String, dynamic>{
      'name': PluginToolsServerEngine.catalogToolName,
      'arguments': <String, dynamic>{},
    });
    final report = jsonDecode(_content(response)['text'] as String) as Map;
    final plugins = (report['plugins'] as List).cast<Map>();

    expect(report['exposedTools'], 2);
    expect(plugins.map((entry) => entry['id']), <String>['weather', 'off', 'js']);
    expect(plugins.first['runtime'], 'lua');
    expect(plugins.first['tools'], <String>['plugin_weather_forecast']);
    expect(plugins.first['note'], isNull);
    expect(plugins[1]['note'], 'the plugin is turned off');
    expect(plugins[2]['runtime'], 'node');
    expect(plugins[2]['declaredTools'], <String>['search']);
    expect(plugins[2]['note'], contains('@clab/node-host'));
  });

  test('tools/list keeps colliding names unique', () async {
    final engine = _engine(<PluginRecord>[
      _plugin(id: 'a.b', tools: const <PluginTool>[PluginTool(name: 'run')]),
      _plugin(id: 'a_b', tools: const <PluginTool>[PluginTool(name: 'run')]),
    ]);

    final names = _tools(await _request(engine, 'tools/list')).map((tool) => tool['name']).toList();

    expect(names, <String>[
      PluginToolsServerEngine.catalogToolName,
      'plugin_a_b_run',
      'plugin_a_b_run_2',
    ]);
  });

  test('tools/list records the plugin behind every exposed tool', () async {
    final engine = _engine(<PluginRecord>[
      _plugin(tools: const <PluginTool>[PluginTool(name: 'forecast')]),
      _plugin(id: 'notes', name: 'Notes', tools: const <PluginTool>[PluginTool(name: 'save')]),
    ]);

    await _request(engine, 'tools/list');

    expect(PluginToolsServerEngine.ownerOfTool('plugin_weather_forecast'), 'weather');
    expect(PluginToolsServerEngine.ownerOfTool('plugin_notes_save'), 'notes');
    expect(PluginToolsServerEngine.ownerOfTool(PluginToolsServerEngine.catalogToolName), isNull);
  });

  test('a tool is hidden only while its plugin is off for the assistant', () async {
    final engine = _engine(<PluginRecord>[
      _plugin(tools: const <PluginTool>[PluginTool(name: 'forecast')]),
    ]);
    await _request(engine, 'tools/list');

    final on = <String>{'weather'};
    expect(
      PluginToolsServerEngine.isToolAllowed(
        'plugin_weather_forecast',
        isEffective: on.contains,
      ),
      isTrue,
    );
    expect(
      PluginToolsServerEngine.isToolAllowed(
        'plugin_weather_forecast',
        isEffective: <String>{}.contains,
      ),
      isFalse,
    );
    // Nothing owns the catalogue, so it survives every gate.
    expect(
      PluginToolsServerEngine.isToolAllowed(
        PluginToolsServerEngine.catalogToolName,
        isEffective: <String>{}.contains,
      ),
      isTrue,
    );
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
