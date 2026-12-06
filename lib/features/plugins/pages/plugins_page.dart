import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/plugin_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../plugin_add_actions.dart';
import '../widgets/plugin_host_status_card.dart';

import '../widgets/plugin_list_view.dart';
import 'plugin_market_page.dart';

enum _AddAction { market, importFile, importUrl, create }

class PluginsPage extends StatefulWidget {
  const PluginsPage({super.key});

  @override
  State<PluginsPage> createState() => _PluginsPageState();
}

class _PluginsPageState extends State<PluginsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PluginProvider>().initialize();
    });
  }

  Future<void> _handleAction(_AddAction action) async {
    switch (action) {
      case _AddAction.market:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const PluginMarketPage()),
        );
      case _AddAction.importFile:
        await importPluginFromFile(context);
      case _AddAction.importUrl:
        await importPluginFromUrl(context);
      case _AddAction.create:
        await createPlugin(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.pluginsTitle),
        actions: [
          PopupMenuButton<_AddAction>(
            tooltip: l10n.pluginsAddTitle,
            onSelected: _handleAction,
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: _AddAction.market,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Lucide.Sparkles, size: 18),
                  title: Text(l10n.pluginsMarketTitle),
                ),
              ),
              PopupMenuItem(
                value: _AddAction.importFile,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Lucide.FolderOpen, size: 18),
                  title: Text(l10n.pluginsImportFile),
                ),
              ),
              PopupMenuItem(
                value: _AddAction.importUrl,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Lucide.Earth, size: 18),
                  title: Text(l10n.pluginsImportUrl),
                ),
              ),
              PopupMenuItem(
                value: _AddAction.create,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Lucide.Plus, size: 18),
                  title: Text(l10n.pluginsCreate),
                ),
              ),
            ],
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PluginHostStatusCard(),
          Expanded(child: PluginListView()),
        ],
      ),
    );
  }
}
