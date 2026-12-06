import 'dart:convert';

import '../models/plugin.dart';
import '../plugins/plugin_bundle_codec.dart';
import 'json_blob_store.dart';

class PluginStore extends JsonBlobStore<PluginRecord> {
  PluginStore(super._preferences);

  @override
  Future<R> runExclusive<R>(Future<R> Function() operation) =>
      preferences.runExclusiveMutation(operation);

  static const String _itemsKey = 'plugins_v1';
  static const String _activeIdsByAssistantKey =
      'plugins_active_ids_by_assistant_v1';
  static const String _defaultAssistantKey = '__global__';

  @override
  String get storageKey => _itemsKey;

  @override
  PluginRecord decodeItem(Map<String, dynamic> json) {
    final iconData = _storedIconData(json);
    final record = PluginRecord.fromJson(_sanitizeIcon(json));
    if (record == null) throw const FormatException('plugin_record_invalid');
    // Older records kept iconSvg/docs/previews as flat fields; fold the detail
    // documents into the model the UI and the bundle codec now share, and lift
    // a package icon that was stored as a map back into iconData.
    final manifest = iconData.isEmpty
        ? record.manifest
        : record.manifest.copyWith(iconData: iconData);
    return record.copyWith(manifest: PluginBundleCodec.migrateManifest(manifest));
  }

  static PluginIconData _storedIconData(Map<String, dynamic> json) {
    final rawManifest = json['manifest'];
    if (rawManifest is! Map) return PluginIconData.empty;
    return PluginIconData.fromJson(rawManifest['icon']);
  }

  /// [PluginRecord.fromJson] hands "icon" straight to the manifest parser, which
  /// only accepts the icon name string; a packaged icon map is removed here and
  /// re-applied by [decodeItem].
  static Map<String, dynamic> _sanitizeIcon(Map<String, dynamic> json) {
    final rawManifest = json['manifest'];
    if (rawManifest is! Map) return json;
    final manifest = rawManifest.cast<String, dynamic>();
    if (manifest['icon'] is! Map) return json;
    return <String, dynamic>{
      ...json,
      'manifest': <String, dynamic>{...manifest}..remove('icon'),
    };
  }

  @override
  Map<String, dynamic> encodeItem(PluginRecord item) => item.toJson();

  static String assistantKey(String? assistantId) {
    final id = (assistantId ?? '').trim();
    return id.isEmpty ? _defaultAssistantKey : id;
  }

  static List<String> _cleanIds(Iterable<dynamic> ids) => ids
      .map((e) => e.toString().trim())
      .where((e) => e.isNotEmpty)
      .toSet()
      .toList(growable: false);

  Future<List<PluginRecord>> getAll() => runExclusive(_getAllDirect);

  Future<List<PluginRecord>> _getAllDirect() async {
    await preferences.load();
    final raw = preferences.getString(_itemsKey);
    if (raw != null && raw.isNotEmpty) {
      final items = decodeAll(raw);
      if (items.isNotEmpty) return items;
    }
    return const <PluginRecord>[];
  }

  Future<void> save(List<PluginRecord> items) =>
      runExclusive(() => writeAll(items));

  Future<void> upsert(PluginRecord record) {
    return runExclusive(() async {
      final all = List<PluginRecord>.of(await _getAllDirect());
      final index = all.indexWhere((e) => e.manifest.id == record.manifest.id);
      if (index == -1) {
        all.add(record);
      } else {
        all[index] = record;
      }
      await writeAll(all);
    });
  }

  Future<void> delete(String id) {
    return runExclusive(() async {
      final all = List<PluginRecord>.of(await _getAllDirect());
      all.removeWhere(
        (item) => item.manifest.id == id && !item.builtIn,
      );
      await writeAll(all);
      final map = await _loadActiveIdsMap();
      var removed = false;
      final next = <String, List<String>>{};
      for (final entry in map.entries) {
        final filtered = entry.value.where((value) => value != id).toList();
        if (filtered.length != entry.value.length) removed = true;
        next[entry.key] = filtered;
      }
      if (removed) await _persistActiveIdsMap(next);
    });
  }

  Future<List<String>> getActiveIds({String? assistantId}) async {
    final map = await _loadActiveIdsMap();
    final key = assistantKey(assistantId);
    if (map.containsKey(key)) return List<String>.from(map[key]!);
    final fallback = map[_defaultAssistantKey];
    return fallback == null ? const <String>[] : List<String>.from(fallback);
  }

  Future<Map<String, List<String>>> getActiveIdsByAssistant() async {
    final map = await _loadActiveIdsMap();
    return {
      for (final entry in map.entries) entry.key: List<String>.from(entry.value),
    };
  }

  Future<void> setActiveIds(List<String> ids, {String? assistantId}) =>
      runExclusive(() async {
        final map = await _loadActiveIdsMap();
        map[assistantKey(assistantId)] = _cleanIds(ids);
        await _persistActiveIdsMap(map);
      });

  Future<void> setActiveIdsMap(Map<String, List<String>> map) async {
    final next = <String, List<String>>{};
    map.forEach((key, value) {
      next[key] = _cleanIds(value).toList(growable: false);
    });
    await _persistActiveIdsMap(next);
  }

  Future<Map<String, List<String>>> _loadActiveIdsMap() async {
    await preferences.load();
    final raw = preferences.getString(_activeIdsByAssistantKey);
    if (raw == null || raw.isEmpty) return <String, List<String>>{};
    try {
      final decoded = jsonDecode(raw) as Map;
      return {
        for (final entry in decoded.entries)
          entry.key.toString(): _cleanIds(
            entry.value is List ? entry.value as List : const <dynamic>[],
          ),
      };
    } catch (_) {
      return <String, List<String>>{};
    }
  }

  Future<void> _persistActiveIdsMap(Map<String, List<String>> map) {
    return preferences.setString(_activeIdsByAssistantKey, jsonEncode(map));
  }
}
