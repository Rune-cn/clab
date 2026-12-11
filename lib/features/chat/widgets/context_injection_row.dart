import 'package:flutter/material.dart';

import '../../../core/models/context_injection.dart';
import '../../../l10n/app_localizations.dart';

/// Collapsible summary of the context injected into the request behind one
/// assistant reply, shown above the bubble. Presentation only: the rows arrive
/// already decoded on [ChatMessage.contextInjections]; nothing is fetched here.
class ContextInjectionRow extends StatefulWidget {
  const ContextInjectionRow({super.key, required this.injections});

  final List<ContextInjection> injections;

  @override
  State<ContextInjectionRow> createState() => _ContextInjectionRowState();
}

class _ContextInjectionRowState extends State<ContextInjectionRow> {
  static const int _maxVisiblePills = 3;
  static const double _bodyMaxHeight = 220;

  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final injections = widget.injections;
    if (injections.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final tokens = injections.fold<int>(0, (sum, row) => sum + row.tokens);
    final labels = <String>[];
    for (final row in injections) {
      final label = _sourceLabel(l10n, row);
      if (!labels.contains(label)) labels.add(label);
    }
    final visible = labels.take(_maxVisiblePills).toList(growable: false);
    final hidden = labels.length - visible.length;
    final summaryStyle = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: _expanded
                  ? l10n.contextInjectionCollapse
                  : l10n.contextInjectionExpand,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.layers_outlined,
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.contextInjectionTitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final label in visible) _pill(theme, label),
                              if (hidden > 0) _pill(theme, '+$hidden'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.contextInjectionSummary(
                          injections.length,
                          tokens,
                        ),
                        style: summaryStyle,
                      ),
                      Icon(
                        _expanded ? Icons.expand_less : Icons.expand_more,
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < injections.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            _segment(theme, cs, l10n, injections[i]),
                          ],
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(ThemeData theme, String label) {
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cs.secondaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSecondaryContainer,
            ),
          ),
        ),
      ),
    );
  }

  Widget _segment(
    ThemeData theme,
    ColorScheme cs,
    AppLocalizations l10n,
    ContextInjection injection,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _sourceLabel(l10n, injection),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              l10n.contextLogSnapshotTokens(injection.tokens),
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _bodyMaxHeight),
          child: SingleChildScrollView(
            child: SelectableText(
              injection.text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurface,
                height: 1.45,
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _sourceLabel(AppLocalizations l10n, ContextInjection injection) {
    switch (injection.source) {
      case 'systemPrompt':
        return l10n.contextLogSourceSystemPrompt;
      case 'memoryRules':
        return l10n.contextLogSourceMemoryRules;
      case 'memorySnapshot':
        return l10n.contextLogSourceMemorySnapshot;
      case 'searchPrompt':
        return l10n.contextLogSourceSearchPrompt;
      case 'instructionInjection':
        return l10n.contextLogSourceInstructionInjection;
      case 'worldBook':
        return l10n.contextLogSourceWorldBook;
      case 'plugin':
        return l10n.contextLogSourcePlugin;
      case 'skills':
        return l10n.contextLogSourceSkills;
      case 'workspace':
        return l10n.contextLogSourceWorkspace;
      case 'chatHistory':
        return l10n.contextLogSourceChatHistory;
      case 'toolCall':
        return l10n.contextLogSourceToolCall;
      case 'toolResult':
        return l10n.contextLogSourceToolResult;
      default:
        return injection.label;
    }
  }
}
