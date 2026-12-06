import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/providers/plugin_provider.dart';
import '../../features/plugins/pages/plugin_market_page.dart';
import '../../features/plugins/plugin_add_actions.dart';
import '../../features/plugins/widgets/plugin_host_status_card.dart';

import '../../features/plugins/widgets/plugin_list_view.dart';
import '../../icons/lucide_adapter.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_font_weights.dart';

class DesktopPluginsPane extends StatefulWidget {
  const DesktopPluginsPane({super.key});

  @override
  State<DesktopPluginsPane> createState() => _DesktopPluginsPaneState();
}

class _DesktopPluginsPaneState extends State<DesktopPluginsPane> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PluginProvider>().initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 40,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            l10n.pluginsTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: AppFontWeights.regular,
                              color: cs.onSurface.withValues(alpha: 0.9),
                            ),
                          ),
                          Text(
                            l10n.pluginsSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.pluginsMarketTitle,
                      icon: const Icon(Lucide.Sparkles, size: 18),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PluginMarketPage(),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.pluginsImportFile,
                      icon: const Icon(Lucide.FolderOpen, size: 18),
                      onPressed: () => importPluginFromFile(context),
                    ),
                    IconButton(
                      tooltip: l10n.pluginsImportUrl,
                      icon: const Icon(Lucide.Earth, size: 18),
                      onPressed: () => importPluginFromUrl(context),
                    ),
                    IconButton(
                      tooltip: l10n.pluginsCreate,
                      icon: const Icon(Lucide.Plus, size: 18),
                      onPressed: () => createPlugin(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              const PluginHostStatusCard(),
              const Expanded(child: PluginListView()),
            ],
          ),
        ),
      ),
    );
  }
}
