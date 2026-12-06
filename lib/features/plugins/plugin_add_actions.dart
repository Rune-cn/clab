import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/plugin.dart';
import '../../core/plugins/plugin_bundle_codec.dart';
import '../../core/plugins/plugin_registry_service.dart';
import '../../core/providers/plugin_provider.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/snackbar.dart';
import 'pages/plugin_editor_page.dart';

Future<void> installPluginBundle(BuildContext context, PluginBundle bundle) async {
  final l10n = AppLocalizations.of(context)!;
  try {
    await context.read<PluginProvider>().install(bundle);
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: l10n.pluginsImportSuccess,
      type: NotificationType.success,
    );
  } catch (_) {
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: l10n.pluginsImportFailed,
      type: NotificationType.error,
    );
  }
}

Future<void> importPluginFromFile(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await FilePicker.platform.pickFiles(
    withData: true,
    type: FileType.custom,
    allowedExtensions: const ['clabplugin', 'zip', 'json'],
  );
  if (!context.mounted || result == null || result.files.isEmpty) return;
  final file = result.files.first;
  Uint8List? bytes;
  if (file.bytes != null && file.bytes!.isNotEmpty) {
    bytes = file.bytes;
  } else if (file.path != null) {
    try {
      bytes = await File(file.path!).readAsBytes();
    } catch (_) {
      bytes = null;
    }
  }
  final bundle = bytes == null ? null : PluginBundleCodec.decodeAny(bytes);
  if (bundle == null) {
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: l10n.pluginsInvalidBundle,
      type: NotificationType.error,
    );
    return;
  }
  if (!context.mounted) return;
  await installPluginBundle(context, bundle);
}

Future<void> importPluginFromUrl(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final controller = TextEditingController();
  final url = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.pluginsRegistryTitle),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(
          hintText: l10n.pluginsRegistryUrlHint,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onSubmitted: (value) => Navigator.of(ctx).pop(value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(l10n.providerDetailPageCancelButton),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
          child: Text(l10n.pluginsRegistryLoad),
        ),
      ],
    ),
  );
  if (!context.mounted || url == null || url.isEmpty) return;
  final List<PluginRegistryEntry> entries;
  try {
    entries = (await PluginRegistryService.fetchIndex(url)).plugins;
  } catch (e) {
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: '${l10n.pluginsImportFailed} ($e)',
      type: NotificationType.error,
    );
    return;
  }
  if (!context.mounted) return;
  if (entries.isEmpty) {
    showAppSnackBar(
      context,
      message: l10n.pluginsRegistryEmpty,
      type: NotificationType.info,
    );
    return;
  }
  final selected = await showDialog<PluginRegistryEntry>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(l10n.pluginsRegistryTitle),
      children: [
        for (final entry in entries)
          SimpleDialogOption(
            onPressed: () => Navigator.of(ctx).pop(entry),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.name),
                if (entry.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      entry.description,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(
                          ctx,
                        ).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
  if (!context.mounted || selected == null) return;
  try {
    final bundle = await PluginRegistryService.download(selected);
    if (!context.mounted) return;
    await installPluginBundle(context, bundle);
  } catch (e) {
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: '${l10n.pluginsImportFailed} ($e)',
      type: NotificationType.error,
    );
  }
}

Future<void> createPlugin(BuildContext context) async {
  final bundle = await Navigator.of(context).push<PluginBundle>(
    MaterialPageRoute(builder: (_) => const PluginEditorPage()),
  );
  if (!context.mounted || bundle == null) return;
  await installPluginBundle(context, bundle);
}
