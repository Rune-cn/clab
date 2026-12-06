import 'dart:convert';
import 'dart:typed_data';

import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/plugins/plugin_bundle_codec.dart';
import 'package:Kelivo/core/services/plugin_store.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/business_preferences_test_harness.dart';

Uint8List _zip(Map<String, Object> entries) {
  final archive = Archive();
  entries.forEach((name, value) {
    if (value is List<int>) {
      archive.add(ArchiveFile.bytes(name, value));
    } else {
      archive.add(ArchiveFile.string(name, value as String));
    }
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _zipFiles(List<ArchiveFile> files) {
  final archive = Archive();
  for (final file in files) {
    archive.add(file);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads a package.json bundle with exported locale files', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({
          'name': 'demo.pkg',
          'version': '2.1.0',
          'description': 'Package description',
          'author': {'name': 'Ada'},
          'icon': 'art/logo.svg',
          'dsh': {
            'bundle': {'patch': 'patch.js'},
          },
          'exports': {
            './icon': './art/logo.svg',
            './locale/*.json': './locale/*.json',
            '.': './index.js',
          },
          'files': ['index.js', 'patch.js', 'locale/en.json', 'art/logo.svg'],
        }),
        'art/logo.svg': '<svg id="logo"></svg>',
        'locale/en.json': jsonEncode({
          'meta': {'title': 'Demo', 'description': 'Desc'},
        }),
        'index.js': 'console.log(1);',
        'patch.js': 'export {};',
      }),
    );

    final manifest = bundle!.manifest;
    expect(manifest.id, 'demo.pkg');
    expect(manifest.name, 'demo.pkg');
    expect(manifest.version, '2.1.0');
    expect(manifest.description, 'Package description');
    expect(manifest.author, 'Ada');
    expect(manifest.entry, 'index.js');
    expect(manifest.locales['en']?.title, 'Demo');
    expect(manifest.resolvedIcon.kind, PluginIconKind.svg);
    expect(manifest.resolvedIcon.payload, contains('logo'));
    expect(bundle.script, contains('console.log'));
    expect(manifest.warnings, isEmpty);
  });

  test('package.json top-level icon wins over the ./icon export', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({
          'name': 'icon.pkg',
          'icon': './art/top.svg',
          'exports': {'./icon': './icon.svg'},
        }),
        'art/top.svg': '<svg id="top"></svg>',
        'icon.svg': '<svg id="export"></svg>',
      }),
    );

    final icon = bundle!.manifest.resolvedIcon;
    expect(icon.kind, PluginIconKind.svg);
    expect(icon.payload, contains('top'));
    expect(icon.payload, isNot(contains('export')));
  });

  test('raster package icon keeps its bytes through a zip round trip', () {
    final png = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({'name': 'raster.pkg', 'icon': 'icon.png'}),
        'icon.png': png,
      }),
    );

    final icon = bundle!.manifest.resolvedIcon;
    expect(icon.kind, PluginIconKind.png);
    expect(icon.payload, base64Encode(png));

    final encoded = PluginBundleCodec.encodeZip(bundle);
    final again = PluginBundleCodec.decodeZip(encoded)!;
    expect(again.manifest.resolvedIcon.kind, PluginIconKind.png);
    expect(base64Decode(again.manifest.resolvedIcon.payload), png);
    expect(
      PluginBundleCodec.readZipEntries(encoded).keys,
      contains('icon.png'),
    );
  });

  test('a declared detail document that is missing reports an error', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({'name': 'doc.pkg'}),
        'locale/en.json': jsonEncode({
          'meta': {'title': 'Doc', 'detail': 'docs/DETAIL.md'},
        }),
        'README.md': '# Readme fallback',
      }),
    );

    final manifest = bundle!.manifest;
    final detail = manifest.detailDocFor('en');
    expect(detail.error, contains('missing'));
    expect(detail.body, isEmpty);
    expect(detail.body, isNot(contains('Readme fallback')));
    expect(
      manifest.warnings.any(
        (warning) => warning.contains('declared detail document is missing'),
      ),
      isTrue,
    );
  });

  test('README is used when no locale declares a detail document', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({'name': 'readme.pkg'}),
        'locale/en.json': jsonEncode({
          'meta': {'title': 'Readme'},
        }),
        'README.md': '# Package readme',
      }),
    );

    final manifest = bundle!.manifest;
    expect(manifest.details, isEmpty);
    final detail = manifest.detailDocFor('en');
    expect(detail.error, isEmpty);
    expect(detail.path, 'README.md');
    expect(detail.body, contains('Package readme'));
  });

  test('an icon over 256 KiB is ignored with a warning', () {
    final svg = '<svg>${'x' * 262200}</svg>';
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({'name': 'big.icon', 'icon': 'icon.svg'}),
        'icon.svg': svg,
      }),
    );

    expect(bundle!.manifest.resolvedIcon.isEmpty, isTrue);
    expect(
      bundle.manifest.warnings.any((w) => w.contains('icon exceeds 256 KiB')),
      isTrue,
    );
  });

  test('a detail document over 1 MiB is an error', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({'name': 'big.doc'}),
        'locale/en.json': jsonEncode({
          'meta': {'detail': 'docs/DETAIL.md'},
        }),
        'docs/DETAIL.md': 'a' * (1024 * 1024 + 1),
      }),
    );

    final detail = bundle!.manifest.details['en']!;
    expect(detail.error, contains('exceeds 1 MiB'));
    expect(detail.body, isEmpty);
  });

  test('a detail image over 5 MiB warns but keeps the document', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({'name': 'big.image'}),
        'locale/en.json': jsonEncode({
          'meta': {'detail': 'docs/DETAIL.md'},
        }),
        'docs/DETAIL.md': '# Shot\n\n![shot](preview.png)',
        'docs/preview.png': Uint8List(5 * 1024 * 1024 + 1),
      }),
    );

    final detail = bundle!.manifest.details['en']!;
    expect(detail.body, contains('![shot](preview.png)'));
    expect(detail.error, isEmpty);
    expect(detail.image.isEmpty, isTrue);
    expect(
      bundle.manifest.warnings.any(
        (w) => w.contains('detail image exceeds 5 MiB'),
      ),
      isTrue,
    );
  });

  test('zip entries and detail paths that escape the package are rejected', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({'name': 'safe.pkg'}),
        '../evil.md': 'owned',
        '/abs.md': 'owned',
        'locale/en.json': jsonEncode({
          'meta': {'detail': '../../etc/passwd'},
        }),
      }),
    );

    final manifest = bundle!.manifest;
    expect(manifest.details['en']!.error, contains('escapes'));
    expect(
      manifest.warnings.any(
        (w) => w.contains('ignored unsafe package path'),
      ),
      isTrue,
    );
  });

  test('a zip symlink that escapes the package is dropped with a warning', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zipFiles([
        ArchiveFile.string('package.json', jsonEncode({'name': 'link.pkg'})),
        ArchiveFile.symlink('docs/DETAIL.md', '../../outside.md'),
      ]),
    );

    expect(bundle, isNotNull);
    expect(bundle!.manifest.details, isEmpty);
    expect(
      bundle.manifest.warnings.any((w) => w.contains('symlink')),
      isTrue,
    );
  });

  test('a files entry that is missing produces a warning', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'package.json': jsonEncode({
          'name': 'files.pkg',
          'files': ['locale/en.json', 'missing.js'],
        }),
        'locale/en.json': jsonEncode({
          'meta': {'title': 'Files'},
        }),
      }),
    );

    expect(bundle!.manifest.files, contains('missing.js'));
    expect(
      bundle.manifest.warnings.any(
        (w) => w.contains('declared file is missing: missing.js'),
      ),
      isTrue,
    );
  });

  test('encodeZip round trip keeps the icon, detail and readme', () {
    final manifest = PluginManifest(
      id: 'round.trip',
      name: 'Round Trip',
      description: 'Round trip bundle',
      entry: 'main.lua',
      locales: const {
        'en': PluginLocale(title: 'Title', detail: 'docs/DETAIL.md'),
      },
      details: const {
        'en': PluginDetail(
          path: 'docs/DETAIL.md',
          body: '# Body',
          imageAlt: 'shot',
          image: PluginIconData(PluginIconKind.svg, '<svg id="preview"/>'),
        ),
      },
      iconData: const PluginIconData(PluginIconKind.png, 'AQID'),
      readme: '# Readme',
    );
    final encoded = PluginBundleCodec.encodeZip(
      PluginBundle(manifest: manifest, script: 'function on_request() end'),
    );

    final again = PluginBundleCodec.decodeZip(encoded)!;
    expect(again.manifest.id, 'round.trip');
    expect(again.manifest.resolvedIcon.kind, PluginIconKind.png);
    expect(again.manifest.resolvedIcon.payload, 'AQID');
    expect(again.manifest.details['en']!.body, contains('# Body'));
    expect(again.manifest.details['en']!.image.payload, contains('preview'));
    expect(again.manifest.readme, contains('# Readme'));
    expect(again.script, contains('on_request'));
    expect(again.manifest.locales['en']?.detail, 'docs/DETAIL.md');
  });

  test('stored records without details migrate docs and previews', () async {
    final fixture = await BusinessPreferencesTestHarness.create();
    addTearDown(fixture.dispose);

    final session = await fixture.open();
    final legacy = {
      'manifest': {
        'schemaVersion': 1,
        'id': 'legacy.one',
        'name': 'Legacy',
        'iconSvg': '<svg id="legacy"/>',
        'docs': {'en': '# Legacy detail'},
        'previews': {'en': '<svg id="preview"/>'},
      },
      'script': '',
      'enabled': true,
    };
    await session.preferences.setString('plugins_v1', jsonEncode([legacy]));

    final store = PluginStore(session.preferences);
    final items = await store.getAll();

    expect(items, hasLength(1));
    final restored = items.single.manifest;
    expect(restored.resolvedIcon.kind, PluginIconKind.svg);
    expect(restored.resolvedIcon.payload, contains('legacy'));
    expect(restored.details['en']?.body, contains('# Legacy detail'));
    expect(restored.details['en']?.path, 'docs/DETAIL.md');
    expect(restored.details['en']?.image.payload, contains('preview'));
    expect(restored.docs['en'], contains('# Legacy detail'));

    await session.close();
  });
  test('a manifest that stores the icon as a map still decodes', () {
    final bundle = PluginBundleCodec.decodeAny(
      _zip({
        'plugin.json': jsonEncode({
          'id': 'icon.map',
          'name': 'Icon Map',
          'icon': {'kind': 'svg', 'payload': '<svg id="mapped"></svg>'},
        }),
      }),
    );

    expect(bundle, isNotNull);
    expect(bundle!.manifest.id, 'icon.map');
    expect(bundle.manifest.resolvedIcon.kind, PluginIconKind.svg);
    expect(bundle.manifest.resolvedIcon.payload, contains('mapped'));
  });

  test('stored records with a packaged icon map keep their icon', () async {
    final fixture = await BusinessPreferencesTestHarness.create();
    addTearDown(fixture.dispose);

    final session = await fixture.open();
    final stored = {
      'manifest': {
        'id': 'stored.icon',
        'name': 'Stored Icon',
        'icon': {'kind': 'png', 'payload': 'AQID'},
      },
      'script': '',
    };
    await session.preferences.setString('plugins_v1', jsonEncode([stored]));

    final items = await PluginStore(session.preferences).getAll();
    expect(items, hasLength(1));
    expect(items.single.manifest.resolvedIcon.kind, PluginIconKind.png);
    expect(items.single.manifest.resolvedIcon.payload, 'AQID');

    await session.close();
  });

  test('a JS package keeps its source files through a zip round trip', () {
    final bundle = PluginBundle(
      manifest: const PluginManifest(
        id: 'demo.js',
        name: 'Demo JS',
        version: '1.0.0',
        description: 'A scripted plugin',
        entry: 'index.mjs',
      ),
      script: '',
      files: const <String, String>{
        'index.mjs': 'export function apply(ctx) {}\n',
        'lib/helper.js': 'export const answer = 42;\n',
      },
    );

    final decoded = PluginBundleCodec.decodeZip(
      PluginBundleCodec.encodeZip(bundle),
    );

    expect(decoded, isNotNull);
    expect(decoded!.files['index.mjs'], contains('export function apply'));
    expect(decoded.files['lib/helper.js'], contains('answer = 42'));
    expect(decoded.manifest.entry, 'index.mjs');
  });
}
