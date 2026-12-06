
import 'dart:convert';

import 'package:Kelivo/core/services/mcp/clab_plugin_dev/clab_plugin_dev_server.dart';
import 'package:flutter_test/flutter_test.dart';

Future<dynamic> _rpc(
  PluginDevMcpServerEngine engine,
  String method, [
  Map<String, dynamic> params = const {},
]) {
  return engine.handleMessage({
    'jsonrpc': '2.0',
    'id': 1,
    'method': method,
    'params': params,
  });
}

Future<String> _callTool(
  PluginDevMcpServerEngine engine,
  String name,
  Map<String, dynamic> args,
) async {
  final res = await _rpc(engine, 'tools/call', {'name': name, 'arguments': args});
  final result = (res as Map)['result'] as Map;
  final content = result['content'] as List;
  return (content.first as Map)['text'] as String;
}

Future<Map<String, dynamic>> _json(
  PluginDevMcpServerEngine engine,
  String name,
  Map<String, dynamic> args,
) async {
  final text = await _callTool(engine, name, args);
  return jsonDecode(text) as Map<String, dynamic>;
}

void main() {
  late PluginDevMcpServerEngine engine;
  setUp(() => engine = PluginDevMcpServerEngine());
  tearDown(() => engine.close());

  Future<Map<String, String>> scaffold({bool withTool = false}) async {
    final text = await _callTool(engine, 'plugin_scaffold', <String, dynamic>{
      'id': 'demo.plugin',
      'name': 'Demo Plugin',
      'description': 'Shows a demo entry under the composer.',
      'languages': <String>['en', 'zh'],
      'with_tool': withTool,
    });
    final decoded = jsonDecode(text) as Map<String, dynamic>;
    final files = decoded['files'] as Map<String, dynamic>;
    return files.map((key, value) => MapEntry(key, value as String));
  }

  Future<Map<String, dynamic>> validate(Map<String, String> files) =>
      _json(engine, 'plugin_validate', <String, dynamic>{'files': files});

  Future<Map<String, dynamic>> tryLoad(Map<String, String> files) =>
      _json(engine, 'plugin_try_load', <String, dynamic>{'files': files});

  test('initialize reports the plugin-dev server', () async {
    final res = await _rpc(engine, 'initialize');
    final result = (res as Map)['result'] as Map;
    expect((result['serverInfo'] as Map)['name'], '@clab/plugin-dev');
    expect((result['serverInfo'] as Map)['version'], '0.2.0');
  });

  test('tools/list exposes the package authoring tools', () async {
    final res = await _rpc(engine, 'tools/list');
    final tools = ((res as Map)['result'] as Map)['tools'] as List;
    final names = tools.map((t) => (t as Map)['name']).toList();
    expect(
      names,
      containsAll(<String>[
        'plugin_spec',
        'plugin_scaffold',
        'plugin_validate',
        'plugin_try_load',
        'plugin_try_script',
      ]),
    );
  });

  test('plugin_spec describes the package layout', () async {
    final spec = await _callTool(engine, 'plugin_spec', const {});
    expect(spec, contains('package.json'));
    expect(spec, contains('exports["./locale/*.json"]'));
    expect(spec, contains('exports["./icon"]'));
    expect(spec, contains('256 KiB'));
    expect(spec, contains('1 MiB'));
    expect(spec, contains('5 MiB'));
    expect(spec, contains('meta.detail'));
    expect(spec, contains('docs/DETAIL.md'));
    expect(spec, contains('conversation.composer.dock'));
    expect(spec, contains('README.md'));
  });

  test('scaffold produces a package with every required file', () async {
    final files = await scaffold();
    expect(
      files.keys,
      containsAll(<String>[
        'package.json',
        'plugin.json',
        'locale/en.json',
        'locale/zh.json',
        'icon.svg',
        'docs/DETAIL.md',
        'README.md',
      ]),
    );
    expect(files.containsKey('index.js'), isFalse);
    final report = await validate(files);
    expect(report['ok'], isTrue, reason: '$report');
  });

  test('scaffold with a tool validates and loads', () async {
    final files = await scaffold(withTool: true);
    expect(files.keys, containsAll(<String>['index.js', 'main.lua']));
    final report = await validate(files);
    expect(report['ok'], isTrue, reason: '$report');
    final load = await tryLoad(files);
    expect(load['ok'], isTrue, reason: '$load');
    expect((load['entry'] as Map)['path'], 'main.lua');
    expect((load['entry'] as Map)['kind'], 'lua');
  });

  test('validate rejects an icon over 256 KiB', () async {
    final files = await scaffold();
    files['icon.svg'] = 'a' * 262200;
    final report = await validate(files);
    expect(report['ok'], isFalse);
    final problems = (report['problems'] as List).map((p) => (p as Map)['message']).join('\n');
    expect(problems, contains('icon exceeds 256 KiB'));
  });

  test('validate rejects a detail document with two images', () async {
    final files = await scaffold();
    files['docs/DETAIL.md'] =
        '# Demo\n\n![one](preview.svg)\n\n![two](preview.svg)\n';
    final report = await validate(files);
    expect(report['ok'], isFalse);
    final problems = (report['problems'] as List).map((p) => (p as Map)['message']).join('\n');
    expect(problems, contains('exactly one feature image'));
  });

  test('validate rejects a path that escapes the package', () async {
    final files = await scaffold();
    files['../evil.md'] = 'nope';
    final report = await validate(files);
    expect(report['ok'], isFalse);
    final problems = (report['problems'] as List).map((p) => (p as Map)['message']).join('\n');
    expect(problems, contains('must stay inside the package'));
  });

  test('try_load reports a missing entry file', () async {
    final files = await scaffold(withTool: true);
    files.remove('main.lua');
    final report = await tryLoad(files);
    expect(report['ok'], isFalse);
    final problems = (report['problems'] as List).map((p) => (p as Map)['message']).join('\n');
    expect(problems, contains('is not in the package'));
  });

  test('plugin_try_script answers with a deprecation notice', () async {
    final files = await scaffold();
    final report = await _json(
      engine,
      'plugin_try_script',
      <String, dynamic>{'files': files},
    );
    expect(report['deprecated'], isTrue);
    expect(report['notice'], contains('plugin_try_load'));
  });
}
