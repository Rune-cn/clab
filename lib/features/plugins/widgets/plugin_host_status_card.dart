import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

import '../../../core/providers/mcp_provider.dart';
import '../../../core/providers/plugin_provider.dart';
import '../../../core/services/node/node_runtime.dart';
import '../../../core/services/node/plugin_host_bridge.dart';
import '../../../features/workspace/widgets/environment/node_runtime_install_flow.dart';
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
  const PluginHostStatusCard({super.key, this.runtimeReady});

  /// Overridable for tests; defaults to asking the workspace runtime.
  final Future<bool> Function()? runtimeReady;

  @override
  State<PluginHostStatusCard> createState() => _PluginHostStatusCardState();
}

class _PluginHostStatusCardState extends State<PluginHostStatusCard> {
  _HostState _state = _HostState.hidden;
  String _signature = '';
  bool _probing = false;
  bool _busy = false;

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
      actionLabel: serverIssue
          ? l10n.pluginsHostEnableAction
          : l10n.nodeRuntimeInstall,
      onAction: serverIssue
          ? () => unawaited(_enableServer())
          : () => unawaited(_installRuntime()),
    );
  }

  Future<bool> _probeReady() async {
    final override = widget.runtimeReady;
    if (override != null) return override();
    final status = await NodeRuntimeService().status();
    return status.ready;
  }

  Future<void> _probeRuntime(int jsCount, bool serverOn) async {
    bool ready;
    try {
      ready = await _probeReady();
    } catch (_) {
      ready = false;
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
      _state = ready ? _HostState.hidden : _HostState.runtimeMissing;
    });
  }

  /// Re-queues the probe: clearing the signature makes the next build treat
  /// the card as stale and look at the runtime again.
  void _requeue() {
    setState(() {
      _signature = '';
      _probing = false;
    });
  }

  Future<void> _enableServer() async {
    if (_busy) return;
    final mcp = context.read<McpProvider?>();
    setState(() => _busy = true);
    try {
      await mcp?.setServersEnabled({PluginHostBridge.defaultServerId}, true);
    } catch (_) {
      // The card stays and the user can press the button again.
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _requeue();
  }

  Future<void> _installRuntime() async {
    if (_busy) return;
    setState(() => _busy = true);
    final installed = await installNodeRuntimeWithProgress(
      context,
      service: NodeRuntimeService(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!installed) return;
    // With the runtime in place the Node host can start on its own.
    try {
      await context.read<McpProvider?>()?.reconcilePluginServers();
    } catch (_) {
      // The card re-probes and offers the button again.
    }
    if (!mounted) return;
    _requeue();
  }

  Widget _card(
    BuildContext context, {
    required String title,
    required String body,
    required String actionLabel,
    required VoidCallback? onAction,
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
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonal(
                      key: const ValueKey<String>('plugin-host-action'),
                      onPressed: _busy ? null : onAction,
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: TextStyle(
                          fontSize: 13,
                          fontWeight: AppFontWeights.medium,
                        ),
                      ),
                      child: Text(actionLabel),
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
