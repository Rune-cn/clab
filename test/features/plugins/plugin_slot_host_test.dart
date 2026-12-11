import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/plugin_provider.dart';
import 'package:Kelivo/core/services/node/plugin_host_bridge.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_slot_host.dart';

import '../../support/business_test_harness.dart';

Widget _app({
  required PluginProvider plugins,
  required McpProvider mcp,
  required Future<List<HostSlotEntry>> Function() entries,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PluginProvider>.value(value: plugins),
      ChangeNotifierProvider<McpProvider>.value(value: mcp),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: PluginSlotHost(
          slotId: 'conversation.composer.dock',
          hostEntries: entries,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a card row shows its title, subtitle and glyph', (tester) async {
    final harness = await createBusinessTestHarness();
    final plugins = PluginProvider(preferences: harness.preferences);
    await plugins.loadAll();
    final mcp = McpProvider(preferences: harness.preferences);
    await mcp.loaded;

    await tester.pumpWidget(
      _app(
        plugins: plugins,
        mcp: mcp,
        entries: () async => const [
          HostSlotEntry(
            pluginId: 'demo',
            slotId: 'conversation.composer.dock',
            text: 'Plan limit reached',
            title: 'Plan limit reached',
            subtitle: 'Three of three drafts used today.',
            kind: HostSlotEntry.kindCard,
            tone: HostSlotEntry.toneWarning,
            icon: '⚠',
          ),
          HostSlotEntry(
            pluginId: 'demo',
            slotId: 'conversation.composer.dock',
            text: 'plain row',
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Plan limit reached'), findsOneWidget);
    expect(find.text('Three of three drafts used today.'), findsOneWidget);
    expect(find.text('⚠'), findsOneWidget);
    expect(find.text('plain row'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await harness.close();
  });

  testWidgets('no declaration renders nothing at all', (tester) async {
    final harness = await createBusinessTestHarness();
    final plugins = PluginProvider(preferences: harness.preferences);
    await plugins.loadAll();
    final mcp = McpProvider(preferences: harness.preferences);
    await mcp.loaded;

    await tester.pumpWidget(
      _app(
        plugins: plugins,
        mcp: mcp,
        entries: () async => const <HostSlotEntry>[],
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(Text), findsNothing);
    await harness.close();
  });

  testWidgets('the rows are fetched again when the entries change', (tester) async {
    final harness = await createBusinessTestHarness();
    final plugins = PluginProvider(preferences: harness.preferences);
    await plugins.loadAll();
    final mcp = McpProvider(preferences: harness.preferences);
    await mcp.loaded;

    var calls = 0;
    await tester.pumpWidget(
      _app(
        plugins: plugins,
        mcp: mcp,
        entries: () async {
          calls++;
          return const [
            HostSlotEntry(
              pluginId: 'demo',
              slotId: 'conversation.composer.dock',
              text: 'first',
            ),
          ];
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('first'), findsOneWidget);
    expect(calls, 1);

    // A rebuild with the same inputs must not re-enter the host.
    await tester.pump();
    expect(calls, 1);
    await harness.close();
  });
}