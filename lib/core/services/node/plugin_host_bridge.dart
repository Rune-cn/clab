import 'dart:convert';

import 'package:mcp_client/mcp_client.dart' as mcp;

import '../../providers/mcp_provider.dart';

/// One UI slot entry contributed by a JavaScript plugin running in the
/// workspace node host.
class HostSlotEntry {
  const HostSlotEntry({
    required this.pluginId,
    required this.slotId,
    required this.text,
    this.title,
    this.subtitle,
    this.kind = kindText,
    this.tone = toneNeutral,
    this.icon,
    this.order = 0,
  });

  /// A single line of text, the shape every host supported first.
  static const String kindText = 'text';

  /// A small card with a title and an optional subtitle.
  static const String kindCard = 'card';

  static const String toneNeutral = 'neutral';
  static const String toneInfo = 'info';
  static const String toneSuccess = 'success';
  static const String toneWarning = 'warning';
  static const String toneDanger = 'danger';

  final String pluginId;
  final String slotId;

  /// The one line the row shows; for a card this is the title.
  final String text;
  final String? title;
  final String? subtitle;
  final String kind;
  final String tone;
  final String? icon;
  final num order;

  bool get isCard => kind == kindCard;

  static String? _trimmed(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  static HostSlotEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final pluginId = raw['plugin_id'];
    final slotId = raw['slot_id'];
    if (pluginId is! String || slotId is! String) return null;
    final title = _trimmed(raw['title']);
    final subtitle = _trimmed(raw['subtitle']);
    final text = _trimmed(raw['text']) ?? title ?? subtitle;
    if (text == null) return null;
    final order = raw['order'];
    return HostSlotEntry(
      pluginId: pluginId,
      slotId: slotId,
      text: text,
      title: title,
      subtitle: subtitle,
      kind: raw['kind'] == kindCard ? kindCard : kindText,
      tone: _tone(raw['tone']),
      icon: _trimmed(raw['icon']),
      order: order is num ? order : 0,
    );
  }

  static String _tone(Object? value) {
    return switch (value) {
      toneInfo => toneInfo,
      toneSuccess => toneSuccess,
      toneWarning => toneWarning,
      toneDanger => toneDanger,
      _ => toneNeutral,
    };
  }
}

/// Reads the prompt and slot contributions of the workspace node host.
///
/// The host only exists once the workspace node runtime is installed and the
/// `@clab/node-host` server is enabled, so every call degrades to an empty
/// result instead of surfacing an error to the chat.
class PluginHostBridge {
  const PluginHostBridge({
    this.provider,
    this.serverId = defaultServerId,
    this.invoke,
    this.isAvailable,
  });

  static const String defaultServerId = 'clab_node_host';
  static const String promptTool = 'prompt_contributions';
  static const String slotsTool = 'slots_list';
  static const String statusTool = 'host_status';

  static Map<String, String> _toolOwners = const <String, String>{};

  /// Tool name to plugin id, from the last successful host reply. Empty until
  /// the host has answered once, which keeps the gate open for every tool it
  /// cannot attribute.
  static Map<String, String> get toolOwners => _toolOwners;

  static void _rememberOwners(Map<String, dynamic> payload) {
    final raw = payload['tool_owners'];
    if (raw is! Map) {
      _toolOwners = const <String, String>{};
      return;
    }
    final next = <String, String>{};
    raw.forEach((key, value) {
      if (key is String && value is String && value.isNotEmpty) {
        next[key] = value;
      }
    });
    _toolOwners = next;
  }

  final McpProvider? provider;

  /// Overrides the MCP call, so slot and prompt parsing can be tested without a
  /// live server.
  final Future<mcp.CallToolResult?> Function(
    String serverId,
    String tool,
    Map<String, dynamic> args,
  )? invoke;

  /// Overrides the server probe for the same reason.
  final bool Function(String serverId)? isAvailable;
  final String serverId;

  bool get _available {
    final probe = isAvailable;
    if (probe != null) return probe(serverId);
    final server = provider?.getById(serverId);
    return server != null && server.enabled;
  }

  /// System prompt text every ready plugin contributes for this request.
  Future<String> promptContributions({
    required String userText,
    String model = '',
    String providerId = '',
    String assistantId = '',
    String conversationId = '',
  }) async {
    final payload = await _call(promptTool, {
      'user_text': userText,
      'model': model,
      'provider_id': providerId,
      'assistant_id': assistantId,
      'conversation_id': conversationId,
    });
    if (payload == null) {
      // A host that cannot answer must not keep yesterday's owners alive.
      _toolOwners = const <String, String>{};
      return '';
    }
    _rememberOwners(payload);
    final append = payload['system_append'];
    return append is String ? append.trim() : '';
  }

  /// Slot entries the ready plugins register for [slotId] (all slots when
  /// [slotId] is null), already sorted by the host.
  Future<List<HostSlotEntry>> slots({
    String? slotId,
    String model = '',
    String assistantId = '',
    String conversationId = '',
  }) async {
    final payload = await _call(slotsTool, {
      if (slotId != null) 'slot_id': slotId,
      'model': model,
      'assistant_id': assistantId,
      'conversation_id': conversationId,
    });
    final raw = payload?['slots'];
    if (raw is! List) return const <HostSlotEntry>[];
    return raw
        .map(HostSlotEntry.fromJson)
        .whereType<HostSlotEntry>()
        .toList(growable: false);
  }

  Future<Map<String, dynamic>?> _call(
    String tool,
    Map<String, dynamic> args,
  ) async {
    if (!_available) return null;
    try {
      final call = invoke;
      final result = call != null
          ? await call(serverId, tool, args)
          : await provider?.callTool(serverId, tool, args);
      if (result == null || result.isError == true) return null;
      final text = result.content
          .whereType<mcp.TextContent>()
          .map((item) => item.text)
          .join();
      if (text.trim().isEmpty) return null;
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}