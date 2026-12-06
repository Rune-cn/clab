import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/plugin.dart';
import '../../../core/plugins/lua_plugin_runtime.dart';
import '../../../core/plugins/plugin_slots.dart';
import '../../../core/providers/plugin_provider.dart';
import '../../../core/services/mcp/plugin_tools/plugin_tools_server.dart';
import 'plugin_icon.dart';

/// Renders the slots that one assistant's enabled plugins declare at [slotId].
///
/// The host is additive by contract: a position without declarations renders
/// [SizedBox.shrink]. Text starting with '=' is a Lua expression evaluated by
/// the plugin script; when that fails the authored text is shown instead.
class PluginSlotHost extends StatefulWidget {
  const PluginSlotHost({
    super.key,
    required this.slotId,
    this.assistantId,
    this.padding = EdgeInsets.zero,
  });

  /// One of [PluginSlot.known]; other ids never render.
  final String slotId;

  /// The assistant whose plugin set applies; null means the global set.
  final String? assistantId;

  final EdgeInsetsGeometry padding;

  @override
  State<PluginSlotHost> createState() => _PluginSlotHostState();
}

class _PluginSlotHostState extends State<PluginSlotHost> {
  final LuaPluginRuntime _runtime = const LuaPluginRuntime();
  final Map<String, Future<String>> _texts = <String, Future<String>>{};

  @override
  Widget build(BuildContext context) {
    final plugins = context.watch<PluginProvider>();
    final entries = PluginSlots.entriesFor(
      plugins.activesFor(widget.assistantId),
      widget.slotId,
    ).where((entry) => entry.text.trim().isNotEmpty).toList();
    if (entries.isEmpty) return const SizedBox.shrink();

    final children = <Widget>[];
    for (var index = 0; index < entries.length; index++) {
      if (index > 0) children.add(const SizedBox(height: 6));
      children.add(_buildEntry(context, entries[index]));
    }
    return Padding(
      padding: widget.padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _buildEntry(BuildContext context, PluginSlotEntry entry) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.25,
    );
    final expression = entry.luaExpressionSource;
    final Widget text;
    if (expression == null) {
      text = Text(
        entry.text.trim(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    } else {
      text = FutureBuilder<String>(
        future: _resolve(entry, expression),
        builder: (context, snapshot) {
          final value = snapshot.data;
          final shown = value ?? entry.text.trim();
          return Text(
            shown,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
        },
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: PluginIcon(
            manifest: entry.record.manifest,
            size: 14,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(child: text),
      ],
    );
  }

  Future<String> _resolve(PluginSlotEntry entry, String expression) {
    final key = [
      entry.pluginId,
      entry.slotId,
      expression,
      entry.record.script.hashCode.toString(),
    ].join('\u0000');
    final cached = _texts[key];
    if (cached != null) return cached;
    final future = _evaluate(entry, expression);
    _texts[key] = future;
    return future;
  }

  Future<String> _evaluate(PluginSlotEntry entry, String expression) async {
    final record = entry.record;
    try {
      final bridged = PluginRecord(
        manifest: record.manifest,
        script: PluginLuaBridge.expressionScript(
          script: record.script,
          expression: expression,
        ),
        builtIn: record.builtIn,
        enabled: true,
        granted: record.granted,
        values: record.values,
      );
      final result = await _runtime.evaluate(
        plugin: bridged,
        context: PluginEvalContext(
          model: '',
          providerId: '',
          assistantId: widget.assistantId ?? '',
          conversationId: '',
          userText: '',
          now: DateTime.now(),
        ),
      );
      if (result.error != null) return entry.text;
      final decoded = PluginLuaBridge.decode(result.systemAppend);
      if (decoded.isError) return entry.text;
      final text = decoded.text.trim();
      return text.isEmpty ? entry.text : text;
    } catch (_) {
      return entry.text;
    }
  }
}
