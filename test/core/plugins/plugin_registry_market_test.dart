import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/plugins/plugin_registry_service.dart';

void main() {
  group('version helpers', () {
    test('compares dotted versions segment by segment', () {
      expect(compareVersions('1.2.3', '1.2.3'), 0);
      expect(compareVersions('1.2.4', '1.2.3'), 1);
      expect(compareVersions('1.10.0', '1.9.9'), 1);
      expect(compareVersions('1.2', '1.2.0'), 0);
      expect(compareVersions('2', '1.99.99'), 1);
    });

    test('ignores build metadata and pre-release suffixes', () {
      expect(compareVersions('1.2.3+build.9', '1.2.3'), 0);
      expect(compareVersions('1.2.3-beta.1', '1.2.3'), 0);
    });

    test('detects a newer candidate and an unknown installed version', () {
      expect(versionIsNewer('1.3.0', '1.2.9'), isTrue);
      expect(versionIsNewer('1.2.9', '1.3.0'), isFalse);
      expect(versionIsNewer('1.0.0', ''), isTrue);
      expect(versionIsNewer('', '1.0.0'), isFalse);
    });
  });

  group('engine ranges', () {
    test('never blocks when the range or the host version is unknown', () {
      expect(enginesAllow('', '1.3.8'), isTrue);
      expect(enginesAllow('>=9.0.0', ''), isTrue);
    });

    test('honours >=, ^, <= and exact clauses', () {
      expect(enginesAllow('>=1.3.0', '1.3.8'), isTrue);
      expect(enginesAllow('>=1.4.0', '1.3.8'), isFalse);
      expect(enginesAllow('^1.3.0', '1.3.8'), isTrue);
      expect(enginesAllow('^1.3.0', '2.0.0'), isFalse);
      expect(enginesAllow('<=1.3.8', '1.3.8'), isTrue);
      expect(enginesAllow('1.3.8', '1.3.8'), isTrue);
      expect(enginesAllow('1.3.9', '1.3.8'), isFalse);
      expect(enginesAllow('>=9.0.0 || >=1.3.0', '1.3.8'), isTrue);
    });
  });

  group('index entries', () {
    test('parses the market fields of a full entry', () {
      final entry = PluginRegistryEntry.fromJson(<String, dynamic>{
        'id': 'clab.dice',
        'name': 'Dice',
        'version': '1.2.0',
        'url': 'https://example.com/dice.clabplugin',
        'description': 'Roll dice',
        'sha256': 'ABCDEF',
        'author': 'Rune-cn',
        'homepage': 'https://example.com',
        'tags': <String>['fun', ' ', 'tools'],
        'engines': '>=1.3.0',
        'size': 2048,
        'updatedAt': '2026-12-06',
      });
      expect(entry, isNotNull);
      expect(entry!.tags, <String>['fun', 'tools']);
      expect(entry.sha256, 'abcdef');
      expect(entry.size, 2048);
      expect(entry.isCompatibleWith('1.3.8'), isTrue);
      expect(entry.isCompatibleWith('1.2.0'), isFalse);
      expect(entry.upgrades('1.1.0'), isTrue);
      expect(entry.upgrades('1.2.0'), isFalse);
      expect(entry.upgrades(null), isFalse);
    });

    test('keeps the minimal legacy shape working', () {
      final entry = PluginRegistryEntry.fromJson(<String, dynamic>{
        'id': 'tiny',
        'url': 'https://example.com/tiny.zip',
      });
      expect(entry, isNotNull);
      expect(entry!.name, 'tiny');
      expect(entry.version, '');
      expect(entry.tags, isEmpty);
      expect(entry.isCompatibleWith('1.3.8'), isTrue);
    });

    test('drops entries without id or url', () {
      expect(PluginRegistryEntry.fromJson(<String, dynamic>{'id': 'x'}), isNull);
      expect(
        PluginRegistryEntry.fromJson(<String, dynamic>{
          'url': 'https://example.com/x.zip',
        }),
        isNull,
      );
    });

    test('collects the distinct tags of an index', () {
      const index = PluginIndex(
        plugins: <PluginRegistryEntry>[
          PluginRegistryEntry(
            id: 'a',
            name: 'A',
            version: '1.0.0',
            url: 'https://example.com/a.zip',
            tags: <String>['fun', 'tools'],
          ),
          PluginRegistryEntry(
            id: 'b',
            name: 'B',
            version: '1.0.0',
            url: 'https://example.com/b.zip',
            tags: <String>['tools'],
          ),
        ],
      );
      expect(index.tags, <String>{'fun', 'tools'});
    });
  });
}
