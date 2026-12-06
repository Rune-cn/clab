import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/theme/app_semantic_colors.dart';

import '../../../core/providers/mcp_provider.dart';
import '../../../core/providers/plugin_provider.dart';
import '../../../core/services/node/node_runtime.dart';
import '../../../core/services/node/plugin_host_bridge.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';

enum _HostState { hidden, runtimeMissing, serverOff }

/// Tells the user why enabled JavaScript plugins are not doing anything.
///
/// JS plugins run inside the workspace node host, so two things must hold:
/// the node runtime must be installed and the @clab/node-host MCP server must
/// be enabled. When either is missing this card says which one, and renders
/// nothing once both are in place.
class PluginHostStatusCard extends StatefulWidget {
  const PluginHostStatusCard({super.key});

  @override
  State<PluginHostStatusCard> createState() => _PluginHostStatusCardState();
}

class _PluginHostStatusCardState extends State<PluginHostStatusCard> {
  _HostState _state = _HostState.hidden;
  String _signature = '';
  bool _probing = false;

  @override
  Widget build(BuildContext context) {
    final plugins = context.watch<PluginProvider>();
    final mcp = context.watch<McpProvider?>();
    final jsCount = plugins.items
        .where((record) => record.enabled && record.runsInNodeHost)
        .length;
    final serverOn =
        mcp?.getById(PluginHostBridge.defaultServerId)?.enabled == true;
    final signature = '$jsCount|$serverOn';
    if (signature != _signature) {
      _signature = signature;
      _state = jsCount == 0
          ? _HostState.hidden
          : (serverOn ? _HostState.hidden : _HostState.serverOff);
      if (jsCount > 0 && serverOn && !_probing) {
        _probing = true;
        unawaited(_probeRuntime(jsCount, serverOn));
      }
    }
    if (_state == _HostState.hidden) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final serverIssue = _state == _HostState.serverOff;
    return _card(
      context,
      title: serverIssue
          ? l10n.pluginsHostServerTitle
          : l10n.pluginsHostRuntimeTitle,
      body: serverIssue
          ? l10n.pluginsHostServerBody
          : l10n.pluginsHostRuntimeBody,
    );
  }

  Future<void> _probeRuntime(int jsCount, bool serverOn) async {
    NodeRuntimeStatus status;
    try {
      status = await NodeRuntimeService().status();
    } catch (_) {
      status = NodeRuntimeStatus.absent;
    }
    if (!mounted) return;
    final signature = '$jsCount|$serverOn';
    if (signature != _signature) {
      // The plugin set changed while the probe ran; the next build re-queues.
      _probing = false;
      setState(() {});
      return;
    }
    setState(() {
      _probing = false;
      _state = status.ready ? _HostState.hidden : _HostState.runtimeMissing;
    });
  }

  Widget _card(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: context.appColors.surfaceCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: isDark ? 0.1 : 0.08),
            width: 0.6,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Lucide.Terminal, size: 16, color: cs.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: cs.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
