
import 'dart:convert';

import 'package:Kelivo/core/services/mcp/clab_plugin_dev/clab_plugin_dev_server.dart';
import 'package:flutter_test/flutter_test.dart';

Future<dynamic> _rpc(PluginDevMcpServerEngine engine, String method, [Map<String, dynamic> params = const {}]) {
  return engine.handleMessage({
    'jsonrpc': '2.0',
    'id': 1,
    'method': method,
    'params': params,
  });
}

Future<String> _callTool(PluginDevMcpServerEngine engine, String name, Map<String, dynamic> args) async {
  final res = await _rpc(engine, 'tools/call', {'name': name, 'arguments': args});
  final result = (res as Map)['result'] as Map;
  final content = result['content'] as List;
  return (content.first as Map)['text'] as String;
}

void main() {
  late PluginDevMcpServerEngine engine;
  setUp(() => engine = PluginDevMcpServerEngine());
  tearDown(() => engine.close());

  test('initialize reports the plugin-dev server', () async {
    final res = await _rpc(engine, 'initialize');
    final result = (res as Map)['result'] as Map;
    expect((result['serverInfo'] as Map)['name'], '@clab/plugin-dev');
  });

  test('tools/list exposes the four authoring tools', () async {
    final res = await _rpc(engine, 'tools/list');
    final tools = ((res as Map)['result'] as Map)['tools'] as List;
    final names = tools.map((t) => (t as Map)['name']).toList();
    expect(names, containsAll(['plugin_spec', 'plugin_scaffold', 'plugin_validate', 'plugin_try_script']));
  });

  test('plugin_spec explains the package layout', () async {
    final text = await _callTool(engine, 'plugin_spec', const {});
    expect(text, contains('plugin.json'));
    expect(text, contains('on_request'));
  });

  test('plugin_scaffold emits the package files', () async {
    final text = await _callTool(engine, 'plugin_scaffold', {
      'id': 'demo.scaffold',
      'name': 'Scaffold',
      'description': 'Scaffolded plugin',
    });
    final files = (jsonDecode(text) as Map).cast<String, dynamic>();
    expect(files.keys, contains('plugin.json'));
    expect(files.keys, contains('docs/DETAIL.md'));
    expect(files.keys, contains('docs/DETAIL.zh.md'));
    expect(files.keys, contains('icon.svg'));
    expect(files.keys, contains('main.lua'));
    final manifest = jsonDecode(files['plugin.json'] as String) as Map;
    expect(manifest['id'], 'demo.scaffold');
    expect(manifest['entry'], 'main.lua');
    expect((manifest['locales'] as Map).keys, containsAll(['en', 'zh']));
  });

  test('plugin_scaffold without a script drops the entry', () async {
    final text = await _callTool(engine, 'plugin_scaffold', {
      'id': 'demo.plain',
      'name': 'Plain',
      'with_script': false,
    });
    final files = (jsonDecode(text) as Map).cast<String, dynamic>();
    expect(files.containsKey('main.lua'), isFalse);
    final manifest = jsonDecode(files['plugin.json'] as String) as Map;
    expect(manifest['entry'], '');
  });

  test('plugin_validate rejects a bad id', () async {
    final text = await _callTool(engine, 'plugin_validate', {
      'manifest': {'id': '#bad', 'name': 'Bad', 'version': '1.0.0'},
    });
    final report = jsonDecode(text) as Map;
    expect(report['ok'], isFalse);
    final issues = (report['issues'] as List).cast<Map>();
    expect(issues.any((i) => i['field'] == 'id' && i['level'] == 'error'), isTrue);
  });

  test('plugin_validate rejects two detail images', () async {
    final text = await _callTool(engine, 'plugin_validate', {
      'manifest': {'id': 'demo.docs', 'name': 'Docs', 'version': '1.0.0'},
      'docs': {
        'en': '![a](a.svg)\n\n![b](b.svg)\n',
      },
    });
    final report = jsonDecode(text) as Map;
    expect(report['ok'], isFalse);
    final issues = (report['issues'] as List).cast<Map>();
    expect(issues.any((i) => i['field'] == 'docs.en' && i['level'] == 'error'), isTrue);
  });

  test('plugin_validate accepts a complete package', () async {
    final text = await _callTool(engine, 'plugin_validate', {
      'manifest': {
        'id': 'demo.ok',
        'name': 'Ok',
        'version': '1.0.0',
        'entry': 'main.lua',
      },
      'script': 'function on_request(ctx) return {} end',
      'locales': {
        'en': {'title': 'Ok', 'description': 'Fine'},
      },
    });
    final report = jsonDecode(text) as Map;
    expect(report['ok'], isTrue);
  });

  test('plugin_try_script runs the script and reports the injection', () async {
    final text = await _callTool(engine, 'plugin_try_script', {
      'script': 'function on_request(ctx) return {system_prompt_append = "hello from lua"} end',
    });
    final result = jsonDecode(text) as Map;
    expect(result['ok'], isTrue);
    expect(result['system_prompt_append'], 'hello from lua');
  });
}
