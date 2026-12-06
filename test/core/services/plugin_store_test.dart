import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/services/plugin_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/business_preferences_test_harness.dart';

PluginRecord _record(String id, {bool builtIn = false}) => PluginRecord(
  manifest: PluginManifest(id: id, name: id),
  script: 'function on_request(ctx) return {} end',
  builtIn: builtIn,
  enabled: true,
  granted: const {PluginPermission.network},
  values: const {'tone': 'calm'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('records and active ids survive a reopen', () async {
    final fixture = await BusinessPreferencesTestHarness.create();
    addTearDown(fixture.dispose);

    final first = await fixture.open();
    final store = PluginStore(first.preferences);
    await store.upsert(_record('a.plugin'));
    await store.setActiveIds(['a.plugin'], assistantId: 'assistant-1');
    await first.close();

    final reopened = await fixture.open();
    final restored = PluginStore(reopened.preferences);
    final items = await restored.getAll();
    expect(items, hasLength(1));
    expect(items.single.manifest.id, 'a.plugin');
    expect(items.single.granted, {PluginPermission.network});
    expect(items.single.values['tone'], 'calm');
    expect(await restored.getActiveIds(assistantId: 'assistant-1'), [
      'a.plugin',
    ]);
    expect(await restored.getActiveIds(assistantId: 'assistant-2'), isEmpty);
  });

  test('upsert replaces an existing plugin instead of duplicating it', () async {
    final fixture = await BusinessPreferencesTestHarness.create();
    addTearDown(fixture.dispose);

    final session = await fixture.open();
    final store = PluginStore(session.preferences);
    await store.upsert(_record('a.plugin'));
    await store.upsert(_record('a.plugin').copyWith(enabled: false));
    final items = await store.getAll();
    expect(items, hasLength(1));
    expect(items.single.enabled, isFalse);
    await session.close();
  });

  test('deleting a plugin also clears it from active lists', () async {
    final fixture = await BusinessPreferencesTestHarness.create();
    addTearDown(fixture.dispose);

    final session = await fixture.open();
    final store = PluginStore(session.preferences);
    await store.upsert(_record('a.plugin'));
    await store.setActiveIds(['a.plugin'], assistantId: 'assistant-1');
    await store.delete('a.plugin');
    expect(await store.getAll(), isEmpty);
    expect(await store.getActiveIds(assistantId: 'assistant-1'), isEmpty);
    await session.close();
  });

  test('built-in plugins cannot be deleted', () async {
    final fixture = await BusinessPreferencesTestHarness.create();
    addTearDown(fixture.dispose);

    final session = await fixture.open();
    final store = PluginStore(session.preferences);
    await store.upsert(_record('builtin.demo', builtIn: true));
    await store.delete('builtin.demo');
    expect((await store.getAll()).single.manifest.id, 'builtin.demo');
    await session.close();
  });
}
