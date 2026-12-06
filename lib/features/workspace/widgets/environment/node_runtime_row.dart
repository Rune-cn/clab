import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:Kelivo/core/services/node/node_runtime.dart';
import 'package:Kelivo/features/settings/widgets/custom_theme_widgets.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Phase text shown inside the install dialog.
String _phaseLabel(AppLocalizations l10n, NodeInstallPhase phase) =>
    switch (phase) {
      NodeInstallPhase.preparing => l10n.nodeRuntimePhasePreparing,
      NodeInstallPhase.downloading => l10n.nodeRuntimePhaseDownloading,
      NodeInstallPhase.verifying => l10n.nodeRuntimePhaseVerifying,
      NodeInstallPhase.extracting => l10n.nodeRuntimePhaseExtracting,
      NodeInstallPhase.host => l10n.nodeRuntimePhaseHost,
      NodeInstallPhase.done => l10n.nodeRuntimePhaseDone,
    };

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
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context, rootNavigator: true);
    final progress = ValueNotifier<NodeInstallProgress>(
      const NodeInstallProgress(NodeInstallPhase.preparing),
    );
    setState(() => _busy = true);
    final dialog = showAppDialog<void>(
      context,
      dismissible: false,
      maxWidth: 340,
      child: _InstallProgressDialog(progress: progress),
    );
    String? failure;
    try {
      await _service.install(
        force: _status.installed,
        onProgress: (value) => progress.value = value,
      );
    } on NodeInstallException catch (error) {
      failure = l10n.nodeRuntimeFailedToast(error.code);
    } on Object catch (error) {
      failure = l10n.nodeRuntimeFailedToast('$error');
    } finally {
      if (navigator.canPop()) navigator.pop();
      await dialog;
      progress.dispose();
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _refresh();
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: failure ?? l10n.nodeRuntimeInstalledToast,
      type: failure == null ? NotificationType.success : NotificationType.error,
    );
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

class _InstallProgressDialog extends StatelessWidget {
  const _InstallProgressDialog({required this.progress});

  final ValueListenable<NodeInstallProgress> progress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<NodeInstallProgress>(
      valueListenable: progress,
      builder: (context, value, _) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.nodeRuntimeTitle,
              style: TextStyle(
                fontSize: 16,
                fontWeight: AppFontWeights.semibold,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(3)),
              child: LinearProgressIndicator(
                value: value.fraction,
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _phaseLabel(l10n, value.phase),
              key: const ValueKey<String>('node-runtime-phase'),
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
