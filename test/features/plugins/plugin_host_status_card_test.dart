import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/plugin_provider.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_host_status_card.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

import '../../support/business_test_harness.dart';

const String _hostServerId = 'clab_node_host';

Future<bool> _runtimeMissing() async => false;

PluginRecord _jsPlugin({required String id}) => PluginRecord(
  manifest: PluginManifest(id: id, name: id, entry: 'index.mjs'),
  script: '',
  enabled: true,
  files: const {'index.mjs': 'export const apply = () => {};'},
);

Widget _app({
  required PluginProvider plugins,
  required McpProvider mcp,
  Widget card = const PluginHostStatusCard(),
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PluginProvider>.value(value: plugins),
      ChangeNotifierProvider<McpProvider>.value(value: mcp),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: card),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the card hides itself when no JavaScript plugin is on', (
    tester,
  ) async {
    final harness = await createBusinessTestHarness();
    final plugins = PluginProvider(preferences: harness.preferences);
    await plugins.loadAll();
    final mcp = McpProvider(preferences: harness.preferences);
    await mcp.loaded;

    await tester.pumpWidget(_app(plugins: plugins, mcp: mcp));
    await tester.pump();

    expect(find.byKey(const ValueKey<String>('plugin-host-action')), findsNothing);
    await harness.close();
  });

  testWidgets('the card turns the host server on from its button', (
    tester,
  ) async {
    final harness = await createBusinessTestHarness();
    final plugins = PluginProvider(preferences: harness.preferences);
    await plugins.loadAll();
    await plugins.save(_jsPlugin(id: 'demo.js'));
    final mcp = McpProvider(preferences: harness.preferences);
    await mcp.loaded;
    expect(mcp.getById(_hostServerId)?.enabled, isFalse);

    await tester.pumpWidget(_app(plugins: plugins, mcp: mcp));
    await tester.pump();

    final button = find.byKey(const ValueKey<String>('plugin-host-action'));
    expect(button, findsOneWidget);
    expect(find.text('@clab/node-host is turned off'), findsOneWidget);

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    expect(mcp.getById(_hostServerId)!.enabled, isTrue);
    await harness.close();
  });

  testWidgets('the card asks for the runtime once the server is on', (
    tester,
  ) async {
    final harness = await createBusinessTestHarness();
    final plugins = PluginProvider(preferences: harness.preferences);
    await plugins.loadAll();
    await plugins.save(_jsPlugin(id: 'demo.js'));
    final mcp = McpProvider(preferences: harness.preferences);
    await mcp.loaded;
    await mcp.setServersEnabled({_hostServerId}, true);

    await tester.pumpWidget(
      _app(
        plugins: plugins,
        mcp: mcp,
        card: const PluginHostStatusCard(runtimeReady: _runtimeMissing),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('JS plugins need the Node runtime'), findsOneWidget);
    expect(find.text('Install'), findsOneWidget);
    await harness.close();
  });
}
