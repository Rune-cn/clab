import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/plugin.dart';
import '../../../core/plugins/lua_plugin_runtime.dart';
import '../../../core/plugins/plugin_slots.dart';
import '../../../core/providers/mcp_provider.dart';
import '../../../core/providers/plugin_provider.dart';
import '../../../core/services/mcp/plugin_tools/plugin_tools_server.dart';
import '../../../core/services/node/plugin_host_bridge.dart';
import '../../../icons/lucide_adapter.dart';
import 'plugin_icon.dart';

/// Renders the slots that one assistant's enabled plugins declare at [slotId].
///
/// Two providers feed the same position: the manifest slots of Lua/bundled
/// plugins and the live registrations of JavaScript plugins running in the
/// workspace node host. The host is additive by contract: a position without
/// declarations renders [SizedBox.shrink]. Text starting with '=' is a Lua
/// expression evaluated by the plugin script; when that fails the authored
/// text is shown instead.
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
  Future<List<HostSlotEntry>>? _hostSlots;
  String? _hostKey;

  /// Live JS slot registrations, fetched once per slot/assistant pair so a
  /// rebuild does not re-enter the MCP server.
  Future<List<HostSlotEntry>>? _hostEntries(McpProvider? provider) {
    if (provider == null) return null;
    final server = provider.getById(PluginHostBridge.defaultServerId);
    if (server == null || !server.enabled) return null;
    final key = [
      widget.slotId,
      widget.assistantId ?? '',
      _hostSignature(context.read<PluginProvider>()),
    ].join('\u0000');
    if (_hostKey == key && _hostSlots != null) return _hostSlots;
    _hostKey = key;
    _hostSlots = PluginHostBridge(provider: provider).slots(
      slotId: widget.slotId,
      assistantId: widget.assistantId ?? '',
    );
    return _hostSlots;
  }

  /// Enabled plugins and their settings decide what the host answers, so a
  /// change there must drop the cached slot list.
  String _hostSignature(PluginProvider plugins) {
    return plugins.items
        .where((record) => record.enabled)
        .map((record) {
          final values = record.values.entries
              .map((entry) => '${entry.key}=${entry.value}')
              .join('&');
          return '${record.manifest.id}:$values';
        })
        .join(',');
  }

  @override
  Widget build(BuildContext context) {
    final plugins = context.watch<PluginProvider>();
    final entries = PluginSlots.entriesFor(
      plugins.activesFor(widget.assistantId),
      widget.slotId,
    ).where((entry) => entry.text.trim().isNotEmpty).toList();
    final hostFuture = _hostEntries(context.read<McpProvider?>());
    if (hostFuture == null) {
      if (entries.isEmpty) return const SizedBox.shrink();
      return _column(_rows(context, entries, const <HostSlotEntry>[]));
    }
    return FutureBuilder<List<HostSlotEntry>>(
      future: hostFuture,
      builder: (context, snapshot) {
        final host = snapshot.data ?? const <HostSlotEntry>[];
        if (entries.isEmpty && host.isEmpty) return const SizedBox.shrink();
        return _column(_rows(context, entries, host));
      },
    );
  }

  Widget _column(List<Widget> rows) {
    return Padding(
      padding: widget.padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }

  List<Widget> _rows(
    BuildContext context,
    List<PluginSlotEntry> entries,
    List<HostSlotEntry> host,
  ) {
    final rows = <Widget>[];
    for (final entry in entries) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(_buildEntry(context, entry));
    }
    for (final entry in host) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(_buildHostEntry(context, entry));
    }
    return rows;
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

  /// A JS plugin may ship a short glyph (an emoji or a Lucide name it cannot
  /// import); anything longer is treated as decorative and replaced by the
  /// package glyph.
  Widget _buildHostEntry(BuildContext context, HostSlotEntry entry) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.25,
    );
    final icon = entry.icon?.trim() ?? '';
    final Widget leading;
    if (icon.isNotEmpty && icon.runes.length <= 2) {
      leading = Text(icon, style: const TextStyle(fontSize: 13));
    } else {
      leading = Icon(
        Lucide.Package,
        size: 14,
        color: theme.colorScheme.onSurfaceVariant,
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: leading),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            entry.text.trim(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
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
