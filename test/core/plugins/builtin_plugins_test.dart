import 'package:Kelivo/core/plugins/builtin_plugins.dart';
import 'package:Kelivo/core/plugins/lua_plugin_runtime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const runtime = LuaPluginRuntime();

  test('built-in plugins have unique ids and settings keys', () {
    final ids = builtinPlugins.map((e) => e.manifest.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    for (final plugin in builtinPlugins) {
      expect(plugin.builtIn, isTrue);
      expect(plugin.manifest.name, isNotEmpty);
      final keys = plugin.manifest.settings.map((e) => e.key).toList();
      expect(keys.toSet(), hasLength(keys.length), reason: plugin.manifest.id);
      expect(plugin.script, contains('function on_request'));
    }
  });

  for (final plugin in builtinPlugins) {
    test('${plugin.manifest.id} evaluates with default settings', () async {
      final result = await runtime.evaluate(
        plugin: plugin,
        context: PluginEvalContext(
          model: 'gpt-test',
          providerId: 'openai',
          assistantId: 'a1',
          conversationId: 'c1',
          userText: 'hello',
          now: DateTime.utc(2026, 12, 6, 9),
        ),
      );
      expect(result.error, isNull, reason: plugin.manifest.id);
      expect(result.requests, isEmpty);
      if (plugin.manifest.id != 'builtin.persona') {
        expect(
          (result.systemAppend ?? '').trim(),
          isNotEmpty,
          reason: plugin.manifest.id,
        );
      }
    });
  }
}
