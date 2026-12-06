import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/services/node/node_runtime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

PluginRecord _plugin({
  required String id,
  required String entry,
  Map<String, String>? files,
  bool enabled = true,
  Map<String, Object?> values = const <String, Object?>{},
}) {
  return PluginRecord(
    manifest: PluginManifest(
      id: id,
      name: id,
      version: '1.0.0',
      description: 'test',
      entry: entry,
    ),
    script: '',
    files: files ?? <String, String>{entry: 'export function apply() {}\n'},
    enabled: enabled,
    values: values,
  );
}

void main() {
  late Directory envDir;
  late Directory rootfs;

  setUp(() async {
    envDir = await Directory.systemTemp.createTemp('clab_host_sync');
    rootfs = Directory(p.join(envDir.path, 'rootfs'));
    await rootfs.create(recursive: true);
    await File(
      p.join(rootfs.path, NodeRuntimeService.rootfsVersionFile),
    ).writeAsString('ubuntu 24.04 arm64 noble\n');
  });

  tearDown(() async {
    if (await envDir.exists()) await envDir.delete(recursive: true);
  });

  test('writes enabled JS packages and lists them in plugins.json', () async {
    final service = NodeRuntimeService(environmentDir: envDir);
    final count = await service.syncPlugins(<PluginRecord>[
      _plugin(
        id: 'demo.notes',
        entry: 'index.mjs',
        files: <String, String>{
          'index.mjs': 'export function apply() {}\n',
          'lib/helper.js': 'export const answer = 42;\n',
        },
        values: const <String, Object?>{'greeting': 'hi'},
      ),
    ]);

    expect(count, 1);
    final hostDir = Directory(
      p.join(rootfs.path, 'root', '.clab', 'plugin-host'),
    );
    expect(
      await File(p.join(hostDir.path, 'plugins', 'demo.notes', 'index.mjs'))
          .exists(),
      isTrue,
    );
    expect(
      await File(
        p.join(hostDir.path, 'plugins', 'demo.notes', 'lib', 'helper.js'),
      ).exists(),
      isTrue,
    );
    final manifest = jsonDecode(
      await File(p.join(hostDir.path, 'plugins.json')).readAsString(),
    ) as Map<String, dynamic>;
    final plugins = manifest['plugins'] as List<dynamic>;
    expect(plugins, hasLength(1));
    final entry = plugins.single as Map<String, dynamic>;
    expect(entry['id'], 'demo.notes');
    expect(entry['entry'], 'index.mjs');
    expect(entry['enabled'], isTrue);
    expect((entry['config'] as Map<String, dynamic>)['greeting'], 'hi');
    expect(manifest['activation'], isNull);
  });

  test('carries the per-assistant selection into plugins.json', () async {
    final service = NodeRuntimeService(environmentDir: envDir);
    await service.syncPlugins(
      <PluginRecord>[_plugin(id: 'demo.notes', entry: 'index.mjs')],
      activeByAssistant: const <String, List<String>>{
        '__global__': <String>['demo.notes'],
        'assistant-1': <String>[],
      },
    );

    final manifest = jsonDecode(
      await File(
        p.join(
          rootfs.path,
          'root',
          '.clab',
          'plugin-host',
          'plugins.json',
        ),
      ).readAsString(),
    ) as Map<String, dynamic>;
    expect(manifest['activation'], <String, dynamic>{
      '__global__': <String>['demo.notes'],
      'assistant-1': <String>[],
    });
  });

  test('skips disabled, Lua and unknown-entry plugins', () async {
    final service = NodeRuntimeService(environmentDir: envDir);
    final count = await service.syncPlugins(<PluginRecord>[
      _plugin(id: 'off.plugin', entry: 'index.js', enabled: false),
      _plugin(id: 'lua.plugin', entry: 'main.lua'),
      _plugin(
        id: 'missing.plugin',
        entry: 'index.js',
        files: const <String, String>{'other.js': 'export {};\n'},
      ),
    ]);

    expect(count, 0);
    final manifest = jsonDecode(
      await File(
        p.join(
          rootfs.path,
          'root',
          '.clab',
          'plugin-host',
          'plugins.json',
        ),
      ).readAsString(),
    ) as Map<String, dynamic>;
    expect(manifest['plugins'], isEmpty);
  });

  test('drops the directory of a plugin that was switched off', () async {
    final service = NodeRuntimeService(environmentDir: envDir);
    await service.syncPlugins(<PluginRecord>[
      _plugin(id: 'temporary', entry: 'index.js'),
    ]);
    final stale = Directory(
      p.join(
        rootfs.path,
        'root',
        '.clab',
        'plugin-host',
        'plugins',
        'temporary',
      ),
    );
    expect(await stale.exists(), isTrue);

    await service.syncPlugins(<PluginRecord>[
      _plugin(id: 'temporary', entry: 'index.js', enabled: false),
    ]);
    expect(await stale.exists(), isFalse);
  });
}