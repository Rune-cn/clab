import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/plugins/lua_plugin_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

PluginRecord _plugin(String script, {List<PluginField> settings = const []}) =>
    PluginRecord(
      manifest: PluginManifest(id: 'test', name: 'Test', settings: settings),
      script: script,
      enabled: true,
    );

PluginEvalContext _context({Map<String, dynamic> results = const {}}) =>
    PluginEvalContext(
      model: 'gpt-test',
      providerId: 'p1',
      assistantId: 'a1',
      conversationId: 'c1',
      userText: 'hello',
      now: DateTime.utc(2026, 1, 2, 3, 4, 5),
      results: results,
    );

void main() {
  const runtime = LuaPluginRuntime();

  test('returns prompt fragments and params from on_request', () async {
    const script = r'''
function on_request(ctx)
  return {
    system_prompt_append = 'model=' .. ctx.model,
    user_prefix = 'PRE ',
    user_suffix = ' POST',
    params = { temperature = 0.3, max_tokens = 512 },
  }
end
''';
    final result = await runtime.evaluate(plugin: _plugin(script), context: _context());
    expect(result.error, isNull);
    expect(result.systemAppend, 'model=gpt-test');
    expect(result.userPrefix, 'PRE ');
    expect(result.userSuffix, ' POST');
    expect(result.params['temperature'], closeTo(0.3, 1e-9));
    expect(result.params['max_tokens'], 512);
    expect(result.requests, isEmpty);
  });

  test('settings reach the script with defaults applied', () async {
    const script = r'''
function on_request(ctx)
  return { system_prompt_append = 'tone=' .. tostring(clab.settings.tone) }
end
''';
    final result = await runtime.evaluate(
      plugin: _plugin(
        script,
        settings: const [
          PluginField(key: 'tone', label: 'Tone', defaultValue: 'calm'),
        ],
      ),
      context: _context(),
    );
    expect(result.error, isNull);
    expect(result.systemAppend, 'tone=calm');
  });

  test('dangerous globals are removed', () async {
    const script = r'''
function on_request(ctx)
  local names = {'os','io','package','debug','require','dofile','loadfile'}
  local out = {}
  for i = 1, #names do
    out[#out + 1] = names[i] .. '=' .. type(_G[names[i]])
  end
  return { system_prompt_append = table.concat(out, ',') }
end
''';
    final result = await runtime.evaluate(plugin: _plugin(script), context: _context());
    expect(result.error, isNull);
    expect(
      result.systemAppend,
      'os=nil,io=nil,package=nil,debug=nil,require=nil,dofile=nil,loadfile=nil',
    );
  });

  test('requests are returned for the host and results feed the second pass', () async {
    const script = r'''
function on_request(ctx)
  if clab.results.doc ~= nil then
    return { system_prompt_append = 'body=' .. clab.results.doc.body }
  end
  return {
    requests = {
      { id = 'doc', kind = 'http', url = 'https://example.com/doc', method = 'GET' },
    },
  }
end
''';
    final plugin = _plugin(script);
    final first = await runtime.evaluate(plugin: plugin, context: _context());
    expect(first.error, isNull);
    expect(first.requests, hasLength(1));
    expect(first.requests.single.id, 'doc');
    expect(first.requests.single.kind, 'http');
    expect(first.requests.single.url, 'https://example.com/doc');

    final second = await runtime.evaluate(
      plugin: plugin,
      context: _context(results: {
        'doc': {'status': 200, 'body': 'hello world'},
      }),
    );
    expect(second.error, isNull);
    expect(second.systemAppend, 'body=hello world');
    expect(second.requests, isEmpty);
  });

  test('a script without on_request is rejected', () async {
    final result = await runtime.evaluate(
      plugin: _plugin('local x = 1'),
      context: _context(),
    );
    expect(result.error, contains('missing_on_request'));
  });

  test('syntax errors surface as load failures', () async {
    final result = await runtime.evaluate(
      plugin: _plugin('function on_request(ctx) return { end'),
      context: _context(),
    );
    expect(result.error, contains('syntax error'));
  });

  test('an endless loop is killed by the timeout', () async {
    final result = await runtime.evaluate(
      plugin: _plugin('function on_request(ctx) while true do end end'),
      context: _context(),
    );
    expect(result.error, 'timeout');
  }, timeout: const Timeout(Duration(seconds: 20)));
}
