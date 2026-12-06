import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/plugins/plugin_slots.dart';
import 'package:Kelivo/core/providers/plugin_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/business_preferences_test_harness.dart';

PluginRecord _record({
  required String id,
  String name = 'Demo',
  bool enabled = true,
  List<PluginSlot> slots = const <PluginSlot>[],
}) {
  return PluginRecord(
    manifest: PluginManifest(id: id, name: name, slots: slots),
    script: 'function on_request(ctx) return {} end',
    enabled: enabled,
  );
}

void main() {
  test('entriesFor keeps the slots declared for one position', () {
    final dock = _record(
      id: 'a',
      slots: const <PluginSlot>[
        PluginSlot(id: PluginSlot.composerDock, text: 'Dock'),
        PluginSlot(id: PluginSlot.homeBanner, text: 'Banner'),
      ],
    );
    final footer = _record(
      id: 'b',
      slots: const <PluginSlot>[
        PluginSlot(id: PluginSlot.messageFooter, text: 'Footer'),
      ],
    );

    final entries = PluginSlots.entriesFor(<PluginRecord>[dock, footer], PluginSlot.composerDock);

    expect(entries.map((entry) => entry.pluginId), <String>['a']);
    expect(entries.single.text, 'Dock');
    expect(entries.single.slotId, PluginSlot.composerDock);
  });

  test('entriesFor shows nothing without declarations', () {
    expect(PluginSlots.entriesFor(const <PluginRecord>[], PluginSlot.homeBanner), isEmpty);
    expect(
      PluginSlots.entriesFor(<PluginRecord>[_record(id: 'quiet')], PluginSlot.homeBanner),
      isEmpty,
    );
  });

  test('entriesFor skips disabled plugins', () {
    final slots = const <PluginSlot>[PluginSlot(id: PluginSlot.messageFooter, text: 'x')];
    final disabled = _record(id: 'off', enabled: false, slots: slots);

    expect(PluginSlots.entriesFor(<PluginRecord>[disabled], PluginSlot.messageFooter), isEmpty);
  });

  test('isKnown accepts exactly the host positions', () {
    expect(PluginSlots.isKnown(PluginSlot.composerDock), isTrue);
    expect(PluginSlots.isKnown(PluginSlot.messageFooter), isTrue);
    expect(PluginSlots.isKnown(PluginSlot.homeBanner), isTrue);
    expect(PluginSlots.isKnown('conversation.sidebar'), isFalse);
  });

  test('a leading = marks the text as a Lua expression', () {
    final record = _record(
      id: 'a',
      slots: const <PluginSlot>[
        PluginSlot(id: PluginSlot.composerDock, text: '  = settings.token .. "!"  '),
        PluginSlot(id: PluginSlot.homeBanner, text: 'Plain label'),
      ],
    );

    final composer = PluginSlots.entriesFor(<PluginRecord>[record], PluginSlot.composerDock).single;
    final banner = PluginSlots.entriesFor(<PluginRecord>[record], PluginSlot.homeBanner).single;

    expect(composer.luaExpressionSource, 'settings.token .. "!"');
    expect(composer.label, 'settings.token .. "!"');
    expect(banner.luaExpressionSource, isNull);
    expect(banner.label, 'Plain label');
    expect(banner.text, 'Plain label');
  });

  test('entriesFor over activesFor only shows one assistant plugins', () async {
    final harness = await BusinessPreferencesTestHarness.create();
    addTearDown(harness.dispose);
    final session = await harness.open();
    final provider = PluginProvider(preferences: session.preferences);
    await provider.loadAll();

    const dock = <PluginSlot>[PluginSlot(id: PluginSlot.composerDock, text: 'Dock')];
    await provider.save(_record(id: 'slot.demo.a', name: 'A', slots: dock));
    await provider.save(_record(id: 'slot.demo.b', name: 'B', slots: dock));
    await provider.save(_record(id: 'slot.demo.off', name: 'Off', enabled: false, slots: dock));

    await provider.setActiveIds(<String>['slot.demo.a', 'slot.demo.off'], assistantId: 'assistant-a');
    await provider.setActiveIds(<String>['slot.demo.b'], assistantId: 'assistant-b');

    final forA = PluginSlots.entriesFor(provider.activesFor('assistant-a'), PluginSlot.composerDock);
    final forB = PluginSlots.entriesFor(provider.activesFor('assistant-b'), PluginSlot.composerDock);
    final forUnknown = PluginSlots.entriesFor(provider.activesFor('assistant-missing'), PluginSlot.composerDock);

    expect(forA.map((entry) => entry.pluginId), <String>['slot.demo.a']);
    expect(forB.map((entry) => entry.pluginId), <String>['slot.demo.b']);
    expect(forUnknown, isEmpty);
  });
}
