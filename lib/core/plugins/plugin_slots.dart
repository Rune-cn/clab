import '../models/plugin.dart';

/// One plugin's declaration of a slot at a supported host position.
///
/// A host renders one of these per enabled plugin that declares the slot;
/// [record] is the live plugin state, so settings are readable through
/// [PluginRecord.valueFor].
class PluginSlotEntry {
  const PluginSlotEntry({required this.record, required this.slot});

  final PluginRecord record;
  final PluginSlot slot;

  String get pluginId => record.manifest.id;

  String get pluginName => record.manifest.name;

  String get slotId => slot.id;

  /// The declaration as the manifest wrote it.
  String get text => slot.text;

  /// The Lua expression in [text], or null when the text is a static label.
  ///
  /// A leading '=' marks the remainder as an expression the host evaluates
  /// through the plugin script; anything else is display text.
  String? get luaExpressionSource {
    final trimmed = slot.text.trimLeft();
    if (!trimmed.startsWith('=')) return null;
    final expression = trimmed.substring(1).trim();
    return expression.isEmpty ? null : expression;
  }

  /// What the host shows when it does not evaluate [luaExpressionSource].
  String get label {
    final expression = luaExpressionSource;
    if (expression != null) return expression;
    return slot.text.trim();
  }
}

/// Resolves which slots a host position shows.
///
/// Kept free of Flutter imports so the filtering rules stay unit testable.
class PluginSlots {
  const PluginSlots._();

  /// True when [slotId] is one of the positions the host understands.
  static bool isKnown(String slotId) => PluginSlot.known.contains(slotId);

  /// Every slot [slotId] declared by an enabled plugin in [plugins], in load
  /// order. Plugins that are disabled never contribute.
  static List<PluginSlotEntry> entriesFor(
    Iterable<PluginRecord> plugins,
    String slotId,
  ) {
    final wanted = slotId.trim();
    if (wanted.isEmpty) return const <PluginSlotEntry>[];
    final entries = <PluginSlotEntry>[];
    for (final record in plugins) {
      if (!record.enabled) continue;
      for (final slot in record.manifest.slots) {
        if (slot.id.trim() != wanted) continue;
        entries.add(PluginSlotEntry(record: record, slot: slot));
      }
    }
    return entries;
  }
}
