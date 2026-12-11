import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/providers/plugin_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/business_test_harness.dart';

PluginRecord _record({required String id, bool enabled = true}) {
  return PluginRecord(
    manifest: PluginManifest(id: id, name: id),
    script: 'function on_request(ctx) return {} end',
    enabled: enabled,
  );
}

Future<PluginProvider> _open(BusinessTestHarness harness) async {
  final provider = PluginProvider(preferences: harness.preferences);
  await provider.loadAll();
  return provider;
}

List<String> _activeIds(PluginProvider provider, String assistantId) =>
    provider.activesFor(assistantId).map((item) => item.manifest.id).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('switching a plugin on for one assistant makes it run', () async {
    final harness = await createBusinessTestHarness();
    final provider = await _open(harness);
    await provider.save(_record(id: 'demo.on', enabled: false));
    expect(provider.activesFor('assistant-a'), isEmpty);

    await provider.setActiveForAssistant(
      'demo.on',
      true,
      assistantId: 'assistant-a',
    );

    expect(provider.byId('demo.on')!.enabled, isTrue);
    expect(_activeIds(provider, 'assistant-a'), <String>['demo.on']);
    expect(provider.isEffective('demo.on', assistantId: 'assistant-a'), isTrue);
  });

  test('switching a plugin off stops it without disabling the record', () async {
    final harness = await createBusinessTestHarness();
    final provider = await _open(harness);
    await provider.save(_record(id: 'demo.off'));

    await provider.setActiveForAssistant(
      'demo.off',
      true,
      assistantId: 'assistant-a',
    );
    expect(_activeIds(provider, 'assistant-a'), <String>['demo.off']);

    await provider.setActiveForAssistant(
      'demo.off',
      false,
      assistantId: 'assistant-a',
    );

    expect(provider.byId('demo.off')!.enabled, isTrue);
    expect(provider.isActive('demo.off', assistantId: 'assistant-a'), isFalse);
    expect(provider.activesFor('assistant-a'), isEmpty);
  });

  test('initialize repairs records that are active but disabled', () async {
    final harness = await createBusinessTestHarness();
    final seed = await _open(harness);
    await seed.save(_record(id: 'demo.legacy', enabled: false));
    await seed.setActiveIds(
      <String>['demo.legacy'],
      assistantId: 'assistant-a',
    );

    final provider = PluginProvider(preferences: harness.preferences);
    await provider.initialize();

    expect(provider.byId('demo.legacy')!.enabled, isTrue);
    expect(_activeIds(provider, 'assistant-a'), <String>['demo.legacy']);

    final reread = PluginProvider(preferences: harness.preferences);
    await reread.initialize();
    expect(reread.byId('demo.legacy')!.enabled, isTrue);
  });

  test('enabling a record that is activated nowhere makes it run', () async {
    final harness = await createBusinessTestHarness();
    final provider = await _open(harness);
    await provider.save(_record(id: 'demo.switch', enabled: false));
    expect(provider.activesFor('assistant-a'), isEmpty);

    await provider.setEnabled('demo.switch', true);

    expect(provider.isEffective('demo.switch'), isTrue);
    expect(
      provider.isEffective('demo.switch', assistantId: 'assistant-a'),
      isTrue,
    );
  });

  test('enabling keeps a narrower per-assistant activation', () async {
    final harness = await createBusinessTestHarness();
    final provider = await _open(harness);
    await provider.save(_record(id: 'demo.narrow', enabled: false));
    await provider.setActiveForAssistant(
      'demo.narrow',
      true,
      assistantId: 'assistant-a',
    );

    await provider.setEnabled('demo.narrow', false);
    await provider.setEnabled('demo.narrow', true);

    expect(_activeIds(provider, 'assistant-a'), <String>['demo.narrow']);
    expect(provider.activeIdsFor(null), isEmpty);
    expect(
      provider.isActive('demo.narrow', assistantId: 'assistant-b'),
      isFalse,
    );
  });

  test('one assistant activation does not leak into another', () async {
    final harness = await createBusinessTestHarness();
    final provider = await _open(harness);
    await provider.save(_record(id: 'demo.a'));
    await provider.save(_record(id: 'demo.b'));

    await provider.setActiveForAssistant(
      'demo.a',
      true,
      assistantId: 'assistant-a',
    );
    await provider.setActiveForAssistant(
      'demo.b',
      true,
      assistantId: 'assistant-b',
    );

    expect(_activeIds(provider, 'assistant-a'), <String>['demo.a']);
    expect(_activeIds(provider, 'assistant-b'), <String>['demo.b']);
    expect(provider.isActive('demo.a', assistantId: 'assistant-b'), isFalse);
    expect(provider.activesFor('assistant-c'), isEmpty);
  });
}
