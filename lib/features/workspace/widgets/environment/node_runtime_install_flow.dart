import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:Kelivo/core/services/node/node_runtime.dart';
import 'package:Kelivo/features/settings/widgets/custom_theme_widgets.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/theme/app_font_weights.dart';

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

/// Installs the workspace Node.js runtime behind the shared progress dialog
/// and reports the outcome with a snack bar.
///
/// Both the environment row and the plugin host card start the same install,
/// so the flow lives here instead of inside one of them. Returns true once the
/// runtime reported progress up to [NodeInstallPhase.done].
Future<bool> installNodeRuntimeWithProgress(
  BuildContext context, {
  required NodeRuntimeService service,
  bool force = false,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final navigator = Navigator.of(context, rootNavigator: true);
  final progress = ValueNotifier<NodeInstallProgress>(
    const NodeInstallProgress(NodeInstallPhase.preparing),
  );
  final dialog = showAppDialog<void>(
    context,
    dismissible: false,
    maxWidth: 340,
    child: NodeInstallProgressDialog(progress: progress),
  );
  String? failure;
  try {
    await service.install(
      force: force,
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
  if (!context.mounted) return failure == null;
  showAppSnackBar(
    context,
    message: failure ?? l10n.nodeRuntimeInstalledToast,
    type: failure == null ? NotificationType.success : NotificationType.error,
  );
  return failure == null;
}

/// Progress dialog used by [installNodeRuntimeWithProgress].
class NodeInstallProgressDialog extends StatelessWidget {
  const NodeInstallProgressDialog({super.key, required this.progress});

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
