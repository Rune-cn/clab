import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/plugin.dart';
import '../../../core/providers/plugin_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import '../pages/plugin_detail_page.dart';
import 'plugin_icon.dart';

class PluginListView extends StatelessWidget {
  const PluginListView({super.key, this.assistantId});

  final String? assistantId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<PluginProvider>();
    final items = provider.items;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Lucide.Package,
                size: 64,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.pluginsEmpty,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = items[index];
        final active = provider.isActive(
          item.manifest.id,
          assistantId: assistantId,
        );
        return _PluginCard(
          record: item,
          active: active && item.enabled,
          inactiveForAssistant: active && !item.enabled,
          onToggle: (value) => provider.setActiveForAssistant(
            item.manifest.id,
            value,
            assistantId: assistantId,
          ),
        );
      },
    );
  }
}

class _PluginCard extends StatelessWidget {
  const _PluginCard({
    required this.record,
    required this.active,
    required this.inactiveForAssistant,
    required this.onToggle,
  });

  final PluginRecord record;
  final bool active;

  /// Activated for this assistant while the record gate is still closed.
  final bool inactiveForAssistant;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final language = Localizations.localeOf(context).toString();
    final title = record.manifest.titleFor(language);
    final description = record.manifest.descriptionFor(language).trim();
    return Material(
      color: context.appColors.surfaceCard,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PluginDetailPage(pluginId: record.manifest.id),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: isDark ? 0.1 : 0.08),
              width: 0.6,
            ),
          ),
          child: Row(
            children: [
              PluginIcon(manifest: record.manifest, size: 18, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: AppFontWeights.semibold,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        if (record.builtIn) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              l10n.pluginsBuiltinBadge,
                              style: TextStyle(
                                fontSize: 10,
                                color: cs.primary,
                                fontWeight: AppFontWeights.medium,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                    if (inactiveForAssistant) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Lucide.TriangleAlert, size: 12, color: cs.error),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              l10n.pluginsActivatedNotEnabled,
                              style: TextStyle(fontSize: 11, color: cs.error),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Switch.adaptive(value: active, onChanged: onToggle),
            ],
          ),
        ),
      ),
    );
  }
}
