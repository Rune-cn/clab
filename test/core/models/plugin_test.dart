import 'package:Kelivo/core/models/plugin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('manifest round-trips settings, permissions and hosts', () {
    const manifest = PluginManifest(
      id: 'demo.plugin',
      name: 'Demo',
      version: '2.0.1',
      description: 'demo plugin',
      permissions: [PluginPermission.network, PluginPermission.files],
      allowedHosts: ['api.example.org', '.example.net'],
      settings: [
        PluginField(
          key: 'tone',
          label: 'Tone',
          type: PluginFieldType.select,
          defaultValue: 'friendly',
          options: [PluginOption('friendly', 'Friendly')],
        ),
        PluginField(
          key: 'budget',
          label: 'Budget',
          type: PluginFieldType.slider,
          defaultValue: 4,
          min: 1,
          max: 12,
        ),
      ],
    );

    final decoded = PluginManifest.fromJson(manifest.toJson());
    expect(decoded, isNotNull);
    expect(decoded!.id, 'demo.plugin');
    expect(decoded.permissions, [
      PluginPermission.network,
      PluginPermission.files,
    ]);
    expect(decoded.allowedHosts, ['api.example.org', '.example.net']);
    expect(decoded.settings, hasLength(2));
    expect(decoded.settings.first.type, PluginFieldType.select);
    expect(decoded.settings.first.options.single.label, 'Friendly');
    expect(decoded.settings.last.min, 1);
    expect(decoded.settings.last.max, 12);
  });

  test('manifest tolerates missing and mistyped fields', () {
    final manifest = PluginManifest.fromJson(<String, dynamic>{
      'id': '  bare  ',
      'version': '',
      'permissions': ['network', 'nope'],
      'settings': [
        {'key': '', 'label': 'skip'},{'key': 'x','label': '', 'type': 'unknown'},
      ],
    });
    expect(manifest, isNotNull);
    expect(manifest!.id, 'bare');
    expect(manifest.name, 'bare');
    expect(manifest.version, '1.0.0');
    expect(manifest.permissions, [PluginPermission.network]);
    expect(manifest.settings, hasLength(1));
    expect(manifest.settings.single.label, 'x');
    expect(manifest.settings.single.type, PluginFieldType.text);
    expect(PluginManifest.fromJson(<String, dynamic>{'id': '   '}), isNull);
  });

  test('record falls back to field defaults and round-trips grants', () {
    final record = PluginRecord(
      manifest: const PluginManifest(
        id: 'demo',
        name: 'Demo',
        settings: [PluginField(key: 'tone', label: 'Tone', defaultValue: 'calm')],
      ),
      script: 'return 1',
      enabled: true,
      granted: {PluginPermission.files},
      values: const {'extra': 3},
    );

    expect(record.valueFor('tone'), 'calm');
    expect(record.valueFor('extra'), 3);
    expect(record.valueFor('missing'), isNull);

    final decoded = PluginRecord.fromJson(record.toJson());
    expect(decoded, isNotNull);
    expect(decoded!.granted, {PluginPermission.files});
    expect(decoded.enabled, isTrue);
    expect(decoded.script, 'return 1');
    expect(decoded.values['extra'], 3);
  });

  test('bundle encodes and decodes, and rejects malformed payloads', () {
    const bundle = PluginBundle(
      manifest: PluginManifest(id: 'demo', name: 'Demo'),
      script: 'function on_request(ctx) return {} end',
    );
    final decoded = PluginBundle.decode(bundle.encode());
    expect(decoded, isNotNull);
    expect(decoded!.manifest.id, 'demo');
    expect(decoded.script, contains('on_request'));

    expect(PluginBundle.decode('not json'), isNull);
    expect(PluginBundle.decode('[1,2,3]'), isNull);
    expect(PluginBundle.decode('{"script":"x"}'), isNull);
  });

  test('a packaged icon survives the manifest round trip', () {
    const manifest = PluginManifest(
      id: 'demo.icon',
      name: 'Demo',
      iconData: PluginIconData(PluginIconKind.svg, '<svg/>'),
    );
    final json = manifest.toJson();
    expect(json['icon'], isA<String>());
    final decoded = PluginManifest.fromJson(json)!;
    expect(decoded.iconData.kind, PluginIconKind.svg);
    expect(decoded.iconData.payload, '<svg/>');
    expect(PluginBundle.decode('{"script":"x"}'), isNull);
  });

  test('runsInNodeHost follows the JavaScript entry', () {
    const jsEntry = PluginRecord(
      manifest: PluginManifest(id: 'demo.js', name: 'Demo', entry: 'index.js'),
      script: '',
    );
    const luaEntry = PluginRecord(
      manifest: PluginManifest(id: 'demo.lua', name: 'Demo', entry: 'main.lua'),
      script: '',
      files: <String, String>{'README.md': 'docs'},
    );
    const packagedJs = PluginRecord(
      manifest: PluginManifest(id: 'demo.pkg', name: 'Demo'),
      script: '',
      files: <String, String>{'main.lua': '', 'build/index.mjs': 'export {};'},
    );
    expect(jsEntry.runsInNodeHost, isTrue);
    expect(luaEntry.runsInNodeHost, isFalse);
    expect(packagedJs.runsInNodeHost, isTrue);
  });
}
