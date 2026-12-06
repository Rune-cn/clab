import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../../core/plugins/plugin_registry_service.dart';
import '../../../core/providers/plugin_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/snackbar.dart';

/// Browses a remote plugin index and installs or updates bundles from it.
///
/// Mirrors the DeepSeek Harness market flow: an index URL yields entries with
/// name, description, author, tags, version and an engine range; installing one
/// downloads the bundle, checks its sha256 and hands it to PluginProvider.
class PluginMarketPage extends StatefulWidget {
  const PluginMarketPage({super.key});

  @override
  State<PluginMarketPage> createState() => _PluginMarketPageState();
}

class _PluginMarketPageState extends State<PluginMarketPage> {
  static String _lastUrl = '';

  final TextEditingController _urlController = TextEditingController(text: _lastUrl);
  final TextEditingController _searchController = TextEditingController();

  PluginIndex? _index;
  String _error = '';
  bool _loading = false;
  String _busyId = '';
  String _tag = '';
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
    if (_lastUrl.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => _appVersion = info.version);
    } catch (_) {
      // An unknown host version never blocks an install.
    }
  }

  Future<void> _load() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final index = await PluginRegistryService.fetchIndex(url);
      _lastUrl = url;
      if (!mounted) return;
      setState(() => _index = index);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _index = null;
        _error = e.toString();
      });
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _install(PluginRegistryEntry entry) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<PluginProvider>();
    setState(() => _busyId = entry.id);
    try {
      final bundle = await PluginRegistryService.download(entry);
      await provider.install(bundle);
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.pluginsImportSuccess,
        type: NotificationType.success,
      );
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: '${l10n.pluginsImportFailed} ($e)',
        type: NotificationType.error,
      );
    }
    if (mounted) setState(() => _busyId = '');
  }

  List<PluginRegistryEntry> get _visibleEntries {
    final index = _index;
    if (index == null) return const <PluginRegistryEntry>[];
    final query = _searchController.text.trim().toLowerCase();
    return index.plugins.where((entry) {
      if (_tag.isNotEmpty && !entry.tags.contains(_tag)) return false;
      if (query.isEmpty) return true;
      final haystack = [
        entry.id,
        entry.name,
        entry.description,
        entry.author,
        ...entry.tags,
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final provider = context.watch<PluginProvider>();
    final index = _index;
    final tags = index == null ? const <String>[] : index.tags.toList()..sort();

    return Scaffold(
      appBar: AppBar(title: Text(l10n.pluginsMarketTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          TextField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _load(),
            decoration: InputDecoration(
              labelText: l10n.pluginsRegistryTitle,
              hintText: l10n.pluginsMarketUrlHint,
              prefixIcon: const Icon(Lucide.Earth, size: 18),
              suffixIcon: IconButton(
                icon: const Icon(Lucide.Download, size: 18),
                tooltip: l10n.pluginsMarketLoad,
                onPressed: _loading ? null : _load,
              ),
            ),
          ),
          if (_loading) const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l10n.pluginsMarketFailed}: $_error',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(onPressed: _load, child: Text(l10n.pluginsDetailRetry)),
                ],
              ),
            ),
          if (index != null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: l10n.pluginsMarketSearchHint,
                prefixIcon: const Icon(Lucide.Search, size: 18),
                isDense: true,
              ),
            ),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  ChoiceChip(
                    label: Text(l10n.pluginsMarketTagAll),
                    selected: _tag.isEmpty,
                    onSelected: (_) => setState(() => _tag = ''),
                  ),
                  for (final tag in tags)
                    ChoiceChip(
                      label: Text(tag),
                      selected: _tag == tag,
                      onSelected: (_) => setState(() => _tag = tag),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
          ],
          for (final entry in _visibleEntries)
            _MarketTile(
              entry: entry,
              installedVersion: provider.byId(entry.id)?.manifest.version,
              busy: _busyId == entry.id,
              compatible: entry.isCompatibleWith(_appVersion),
              onInstall: () => _install(entry),
            ),
          if (index != null && _visibleEntries.isEmpty && !_loading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  l10n.pluginsMarketEmpty,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MarketTile extends StatelessWidget {
  const _MarketTile({
    required this.entry,
    required this.installedVersion,
    required this.busy,
    required this.compatible,
    required this.onInstall,
  });

  final PluginRegistryEntry entry;
  final String? installedVersion;
  final bool busy;
  final bool compatible;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final installed = installedVersion != null;
    final upgrade = entry.upgrades(installedVersion);
    final label = !compatible
        ? l10n.pluginsMarketIncompatible
        : installed
        ? (upgrade ? l10n.pluginsMarketUpdate : l10n.pluginsMarketInstalled)
        : l10n.pluginsMarketInstall;
    final enabled = compatible && (!installed || upgrade) && !busy;
    final meta = [
      if (entry.author.isNotEmpty) entry.author,
      if (entry.version.isNotEmpty) l10n.pluginsVersionLabel(entry.version),
    ].join('  ·  ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Lucide.Package, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      entry.name,
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    FilledButton.tonal(
                      onPressed: enabled ? onInstall : null,
                      child: Text(label),
                    ),
                ],
              ),
              if (meta.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 26),
                  child: Text(
                    meta,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (entry.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    entry.description,
                    style: theme.textTheme.bodySmall,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (entry.tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in entry.tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(tag, style: theme.textTheme.labelSmall),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
