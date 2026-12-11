import 'package:flutter/foundation.dart';

import '../database/business_preferences.dart';
import '../models/plugin.dart';
import '../plugins/builtin_plugins.dart';
import '../services/plugin_store.dart';

class PluginProvider with ChangeNotifier {
  PluginProvider({required BusinessPreferences preferences})
    : _store = PluginStore(preferences),
      _preferences = preferences;

  final PluginStore _store;
  final BusinessPreferences _preferences;

  /// Set once the legacy activation repair below has run.
  static const String _activationRepairKey = 'plugins_activation_repair_v1';
  List<PluginRecord> _items = const <PluginRecord>[];
  Map<String, List<String>> _activeIdsByAssistant =
      const <String, List<String>>{};
  bool _initialized = false;
  Future<void>? _initializationFuture;

  List<PluginRecord> get items => List<PluginRecord>.unmodifiable(_items);

  bool get isEmpty => _items.isEmpty;

  PluginRecord? byId(String id) {
    for (final item in _items) {
      if (item.manifest.id == id) return item;
    }
    return null;
  }

  List<String> activeIdsFor(String? assistantId) {
    final key = PluginStore.assistantKey(assistantId);
    if (_activeIdsByAssistant.containsKey(key)) {
      return List<String>.unmodifiable(_activeIdsByAssistant[key]!);
    }
    final fallback = _activeIdsByAssistant[PluginStore.assistantKey(null)] ??
        const <String>[];
    return List<String>.unmodifiable(fallback);
  }

  bool isActive(String id, {String? assistantId}) =>
      activeIdsFor(assistantId).contains(id);

  List<PluginRecord> get actives => activesFor(null);

  List<PluginRecord> activesFor(String? assistantId) {
    final ids = activeIdsFor(assistantId).toSet();
    return _items
        .where((item) => item.enabled && ids.contains(item.manifest.id))
        .toList(growable: false);
  }

  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initializationFuture ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      await loadAll();
      try {
        await _healActivatedRecords();
      } catch (e) {
        debugPrint('Failed to repair plugin activation: $e');
      }
      _initialized = true;
    } finally {
      _initializationFuture = null;
    }
  }

  /// Older builds let the per-assistant switch add an id to the active list
  /// without clearing the record-level gate, so [activesFor] kept returning
  /// nothing. Enable every record that is already activated somewhere, once:
  /// repairing on every start would undo a later global disable.
  Future<void> _healActivatedRecords() async {
    await _preferences.load();
    if (_preferences.getString(_activationRepairKey) == '1') return;
    final activated = <String>{
      for (final ids in _activeIdsByAssistant.values) ...ids,
    };
    final stale = _items.any(
      (item) => !item.enabled && activated.contains(item.manifest.id),
    );
    if (stale) {
      final healed = <PluginRecord>[
        for (final item in _items)
          !item.enabled && activated.contains(item.manifest.id)
              ? item.copyWith(enabled: true)
              : item,
      ];
      _items = healed;
      notifyListeners();
      await _store.save(healed);
    }
    await _preferences.setString(_activationRepairKey, '1');
  }

  Future<void> loadAll() async {
    try {
      var items = await _store.getAll();
      if (items.isEmpty) {
        items = List<PluginRecord>.from(builtinPlugins);
        await _store.save(items);
      } else {
        items = _mergeBuiltins(items);
      }
      _items = items;
      _activeIdsByAssistant = await _store.getActiveIdsByAssistant();
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load plugins: $e');
      _items = const <PluginRecord>[];
      _activeIdsByAssistant = const <String, List<String>>{};
      notifyListeners();
    }
  }

  List<PluginRecord> _mergeBuiltins(List<PluginRecord> stored) {
    final known = stored.map((e) => e.manifest.id).toSet();
    final missing = builtinPlugins
        .where((plugin) => !known.contains(plugin.manifest.id))
        .toList(growable: false);
    if (missing.isEmpty) return stored;
    final merged = <PluginRecord>[...stored, ...missing];
    _store.save(merged);
    return merged;
  }

  Future<void> save(PluginRecord record) async {
    await _store.upsert(record);
    await loadAll();
  }

  Future<void> install(PluginBundle bundle) async {
    final existing = byId(bundle.manifest.id);
    final record = PluginRecord(
      manifest: bundle.manifest,
      script: bundle.script,
      files: bundle.files,
      enabled: existing?.enabled ?? !bundle.manifest.disabledByDefault,
      granted: existing?.granted ?? const <PluginPermission>{},
      values: existing?.values ?? const <String, Object?>{},
    );
    await _store.upsert(record);
    await loadAll();
    if (record.enabled) await _activateWhereverMissing(record.manifest.id);
  }

  Future<void> delete(String id) async {
    await _store.delete(id);
    await loadAll();
  }

  Future<void> setEnabled(String id, bool enabled) async {
    final item = byId(id);
    if (item == null) return;
    await save(item.copyWith(enabled: enabled));
    if (!enabled) return;
    await _activateWhereverMissing(id);
  }

  /// An enabled record that sits in no activation list would never run, so
  /// enabling it also switches it on for every assistant. A plugin that is
  /// already activated somewhere keeps that narrower scope.
  Future<void> _activateWhereverMissing(String id) async {
    final listed = _activeIdsByAssistant.values.any(
      (ids) => ids.contains(id),
    );
    if (listed) return;
    final ids = activeIdsFor(null).toSet()..add(id);
    await setActiveIds(ids.toList(growable: false));
  }

  Future<void> setValues(String id, Map<String, Object?> values) async {
    final item = byId(id);
    if (item == null) return;
    final next = Map<String, Object?>.from(item.values)..addAll(values);
    await save(item.copyWith(values: next));
  }

  Future<void> setValue(String id, String key, Object? value) =>
      setValues(id, <String, Object?>{key: value});

  Future<void> grant(String id, PluginPermission permission, bool granted) async {
    final item = byId(id);
    if (item == null) return;
    final next = Set<PluginPermission>.from(item.granted);
    if (granted) {
      next.add(permission);
    } else {
      next.remove(permission);
    }
    await save(item.copyWith(granted: next));
  }

  Future<void> setActiveIds(List<String> ids, {String? assistantId}) async {
    final key = PluginStore.assistantKey(assistantId);
    final nextMap = Map<String, List<String>>.from(_activeIdsByAssistant);
    nextMap[key] = ids.toSet().toList(growable: false);
    _activeIdsByAssistant = nextMap;
    notifyListeners();
    await _store.setActiveIds(ids, assistantId: assistantId);
  }

  /// Whether [id] runs for [assistantId]: the record gate and the
  /// per-assistant activation both have to be open.
  bool isEffective(String id, {String? assistantId}) {
    final item = byId(id);
    return item != null &&
        item.enabled &&
        isActive(id, assistantId: assistantId);
  }

  /// Turns a plugin on or off for one assistant. Switching it on also clears
  /// the record-level gate, because [activesFor] requires both and this switch
  /// is the only control most users touch.
  Future<void> setActiveForAssistant(
    String id,
    bool active, {
    String? assistantId,
  }) async {
    final item = byId(id);
    if (item == null) return;
    if (active && !item.enabled) {
      await save(item.copyWith(enabled: true));
    }
    final ids = activeIdsFor(assistantId).toSet();
    final changed = active ? ids.add(id) : ids.remove(id);
    if (changed) {
      await setActiveIds(ids.toList(growable: false), assistantId: assistantId);
    }
  }

  Future<void> toggleActive(String id, {String? assistantId}) =>
      setActiveForAssistant(
        id,
        !isActive(id, assistantId: assistantId),
        assistantId: assistantId,
      );
}
