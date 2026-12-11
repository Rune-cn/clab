import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/services/plugin_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/business_test_harness.dart';

PluginRecord _luaPlugin({bool enabled = true}) => PluginRecord(
  manifest: const PluginManifest(
    id: 'weather',
    name: 'Weather',
    tools: <PluginTool>[PluginTool(name: 'forecast')],
  ),
  script: 'function on_request(request)\nend',
  enabled: enabled,
);

PluginRecord _jsPlugin({bool enabled = true}) => PluginRecord(
  manifest: const PluginManifest(id: 'notes', name: 'Notes', entry: 'index.mjs'),
  script: '',
  files: const <String, String>{'index.mjs': 'export default () => {}' },
  enabled: enabled,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a plugin with declared tools turns the plugin server on', () async {
    final harness = await BusinessTestHarness.create();
    final provider = McpProvider(preferences: harness.preferences);
    await provider.loaded;
    expect(provider.getById('clab_plugin_tools')!.enabled, isFalse);

    await PluginStore(harness.preferences).save(<PluginRecord>[_luaPlugin()]);
    await provider.reconcilePluginServers();

    expect(provider.getById('clab_plugin_tools')!.enabled, isTrue);
  });

  test('a disabled plugin needs no runtime', () async {
    final harness = await BusinessTestHarness.create();
    final provider = McpProvider(preferences: harness.preferences);
    await provider.loaded;

    await PluginStore(
      harness.preferences,
    ).save(<PluginRecord>[_luaPlugin(enabled: false)]);
    await provider.reconcilePluginServers();

    expect(provider.getById('clab_plugin_tools')!.enabled, isFalse);
  });

  test('a server the user switched off stays off', () async {
    final harness = await BusinessTestHarness.create();
    final provider = McpProvider(preferences: harness.preferences);
    await provider.loaded;

    await provider.setServersEnabled(<String>{'clab_plugin_tools'}, false);
    await PluginStore(harness.preferences).save(<PluginRecord>[_luaPlugin()]);
    await provider.reconcilePluginServers();

    expect(provider.getById('clab_plugin_tools')!.enabled, isFalse);
  });

  test('the node host waits for its runtime', () async {
    final harness = await BusinessTestHarness.create();
    final provider = McpProvider(preferences: harness.preferences);
    await provider.loaded;

    await PluginStore(harness.preferences).save(<PluginRecord>[_jsPlugin()]);
    await provider.reconcilePluginServers();

    expect(provider.getById('clab_node_host')!.enabled, isFalse);
  });
}