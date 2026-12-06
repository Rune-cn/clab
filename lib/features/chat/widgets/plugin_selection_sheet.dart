import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/plugin_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Bottom sheet listing the installed plugins so the current assistant can
/// pick which ones run for its requests.
Future<void> showPluginSelectionSheet(
  BuildContext context, {
  required String? assistantId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.overlaySurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _PluginSelectionSheet(assistantId: assistantId),
  );
}

class _PluginSelectionSheet extends StatelessWidget {
  const _PluginSelectionSheet({required this.assistantId});

  final String? assistantId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      top: false,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        minChildSize: 0.4,
        maxChildSize: 0.85,
        builder: (ctx, controller) {
          final cs = Theme.of(ctx).colorScheme;
          final provider = ctx.watch<PluginProvider>();
          final items = provider.items;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 6, 4),
                child: Row(
                  children: [
                    Icon(Lucide.Package, size: 18, color: cs.onSurface),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.pluginsTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: AppFontWeights.semibold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(ctx).closeButtonTooltip,
                      icon: const Icon(Lucide.X, size: 20),
                      onPressed: () => Navigator.of(ctx).maybePop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 32, bottom: 24),
                        child: Center(
                          child: Text(
                            l10n.pluginsEmpty,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      )
                    else
                      for (final item in items)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            item.manifest.titleFor(
                              Localizations.localeOf(ctx).toString(),
                            ),
                          ),
                          subtitle: item.manifest.version.isEmpty
                              ? null
                              : Text(
                                  l10n.pluginsVersionLabel(
                                    item.manifest.version,
                                  ),
                                ),
                          value: provider.isActive(
                            item.manifest.id,
                            assistantId: assistantId,
                          ),
                          onChanged: item.enabled
                              ? (_) => provider.toggleActive(
                                  item.manifest.id,
                                  assistantId: assistantId,
                                )
                              : null,
                        ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
