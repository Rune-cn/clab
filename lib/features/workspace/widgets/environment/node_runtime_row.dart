import 'dart:async';

import 'package:flutter/material.dart';

import 'package:Kelivo/core/services/node/node_runtime.dart';
import 'package:Kelivo/features/workspace/widgets/environment/node_runtime_install_flow.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Environment row that installs the workspace Node.js runtime the
/// `@clab/node-host` MCP server launches, and reports the installed version.
class NodeRuntimeRow extends StatefulWidget {
  const NodeRuntimeRow({super.key, this.service});

  /// Overridable for tests; defaults to the workspace-backed service.
  final NodeRuntimeService? service;

  @override
  State<NodeRuntimeRow> createState() => _NodeRuntimeRowState();
}

class _NodeRuntimeRowState extends State<NodeRuntimeRow> {
  late final NodeRuntimeService _service =
      widget.service ?? NodeRuntimeService();
  NodeRuntimeStatus _status = NodeRuntimeStatus.absent;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final status = await _service.status();
    if (!mounted) return;
    setState(() => _status = status);
  }

  Future<void> _install() async {
    if (_busy) return;
    setState(() => _busy = true);
    await installNodeRuntimeWithProgress(
      context,
      service: _service,
      force: _status.installed,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final installed = _status.installed;
    final version = _status.version;
    return IosNavRow(
      icon: Lucide.Boxes,
      label: l10n.nodeRuntimeTitle,
      subtitle: l10n.nodeRuntimeSubtitle,
      subtitleMaxLines: 3,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (installed) ...[
            Icon(Lucide.Check, size: 14, color: colors.success),
            const SizedBox(width: 4),
          ],
          Text(
            installed
                ? l10n.nodeRuntimeInstalled(
                    version == null || version.isEmpty ? '—' : 'v$version',
                  )
                : l10n.nodeRuntimeNotInstalled,
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: installed ? 0.7 : 0.6),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonal(
            key: const ValueKey<String>('node-runtime-install'),
            onPressed: _busy ? null : () => unawaited(_install()),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: TextStyle(
                fontSize: 13,
                fontWeight: AppFontWeights.medium,
              ),
            ),
            child: Text(
              installed ? l10n.nodeRuntimeReinstall : l10n.nodeRuntimeInstall,
            ),
          ),
        ],
      ),
    );
  }
}
