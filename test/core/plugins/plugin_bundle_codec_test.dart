
import 'dart:convert';
import 'dart:typed_data';

import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/plugins/plugin_bundle_codec.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

const String _icon = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<circle cx="12" cy="12" r="9"/></svg>';
const String _preview = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 300">'
    '<rect width="640" height="300" fill="#eee"/></svg>';
const String _script = 'function on_request(ctx)\n  return {}\nend\n';

PluginBundle _sample() {
  return PluginBundle(
    manifest: PluginManifest(
      id: 'demo.one',
      name: 'Demo',
      version: '1.2.0',
      description: 'A demo plugin',
      entry: 'main.lua',
      icon: 'icon.svg',
      permissions: const [PluginPermission.network],
      allowedHosts: const ['api.example.com'],
      settings: const [
        PluginField(key: 'tone', label: 'Tone', type: PluginFieldType.text),
      ],
      locales: const {
        'en': PluginLocale(title: 'Demo', description: 'English'),
        'zh': PluginLocale(title: '演示', description: '中文'),
      },
      iconSvg: _icon,
      docs: const {
        'en': 'Hello\n\n![preview](preview.svg)\n',
        'zh': '你好\n\n![预览](preview.svg)\n',
      },
      previews: const {'en': _preview, 'zh': _preview},
    ),
    script: _script,
  );
}

void main() {
  test('zip round trip keeps manifest, locales, docs, previews and script', () {
    final bytes = PluginBundleCodec.encodeZip(_sample());
    expect(PluginBundleCodec.looksLikeZip(bytes), isTrue);

    final decoded = PluginBundleCodec.decodeZip(bytes);
    expect(decoded, isNotNull);
    final bundle = decoded!;
    expect(bundle.manifest.id, 'demo.one');
    expect(bundle.manifest.version, '1.2.0');
    expect(bundle.manifest.permissions, contains(PluginPermission.network));
    expect(bundle.manifest.allowedHosts, ['api.example.com']);
    expect(bundle.manifest.locales['zh']!.title, '演示');
    expect(bundle.manifest.iconSvg, contains('circle'));
    expect(bundle.manifest.docs['en'], contains('![preview]'));
    expect(bundle.manifest.previews['en'], contains('<rect'));
    expect(bundle.script, contains('on_request'));
    expect(bundle.manifest.settings.single.key, 'tone');
  });

  test('decodeAny accepts a zip package', () {
    final bundle = PluginBundleCodec.decodeAny(PluginBundleCodec.encodeZip(_sample()));
    expect(bundle, isNotNull);
    expect(bundle!.manifest.id, 'demo.one');
  });

  test('decodeAny accepts a legacy JSON bundle', () {
    final text = _sample().encode();
    final bundle = PluginBundleCodec.decodeAny(Uint8List.fromList(utf8.encode(text)));
    expect(bundle, isNotNull);
    expect(bundle!.manifest.id, 'demo.one');
    expect(bundle.script, contains('on_request'));
  });

  test('decodeAny returns null for garbage', () {
    expect(PluginBundleCodec.decodeAny(Uint8List.fromList(utf8.encode('nope'))), isNull);
    expect(PluginBundleCodec.decodeAny(Uint8List.fromList(const [1, 2, 3])), isNull);
  });

  test('a package wrapped in one directory still decodes', () {
    final archive = Archive();
    archive.add(ArchiveFile.string(
      'demo/plugin.json',
      jsonEncode({
        'schemaVersion': 2,
        'id': 'demo.wrapped',
        'name': 'Wrapped',
        'version': '0.1.0',
        'entry': 'main.lua',
        'icon': 'icon.svg',
      }),
    ));
    archive.add(ArchiveFile.string('demo/icon.svg', _icon));
    archive.add(ArchiveFile.string('demo/main.lua', _script));
    archive.add(ArchiveFile.string(
      'demo/locale/en.json',
      jsonEncode({
        'meta': {'title': 'Wrapped', 'description': 'Wrapped bundle', 'detail': 'docs/DETAIL.md'},
      }),
    ));
    archive.add(ArchiveFile.string(
      'demo/docs/DETAIL.md',
      'Wrapped docs\n\n![shot](preview.svg)\n',
    ));
    archive.add(ArchiveFile.string('demo/docs/preview.svg', _preview));

    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final bundle = PluginBundleCodec.decodeZip(bytes);
    expect(bundle, isNotNull);
    expect(bundle!.manifest.id, 'demo.wrapped');
    expect(bundle.manifest.locales['en']!.title, 'Wrapped');
    expect(bundle.manifest.docs['en'], contains('Wrapped docs'));
    expect(bundle.manifest.previews['en'], contains('<rect'));
    expect(bundle.script, contains('on_request'));
    expect(bundle.manifest.iconSvg, contains('circle'));
  });

  test('detail and preview paths follow the language convention', () {
    expect(PluginBundleCodec.detailPath('en'), 'docs/DETAIL.md');
    expect(PluginBundleCodec.detailPath('zh'), 'docs/DETAIL.zh.md');
    expect(PluginBundleCodec.previewPath('en'), 'docs/preview.svg');
    expect(PluginBundleCodec.previewPath('ko'), 'docs/preview.ko.svg');
  });
}
