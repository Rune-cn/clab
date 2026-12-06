import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../../core/models/plugin.dart';
import '../../../core/plugins/plugin_bundle_codec.dart';
import '../../../core/providers/plugin_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import '../widgets/plugin_icon.dart';
import 'plugin_editor_page.dart';

class PluginDetailPage extends StatefulWidget {
  const PluginDetailPage({super.key, required this.pluginId});

  final String pluginId;

  @override
  State<PluginDetailPage> createState() => _PluginDetailPageState();
}

class _PluginDetailPageState extends State<PluginDetailPage> {
  final Map<String, Timer> _debounces = <String, Timer>{};

  @override
  void dispose() {
    for (final timer in _debounces.values) {
      timer.cancel();
    }
    super.dispose();
  }

  void _writeValue(String key, Object? value, {bool debounce = false}) {
    final provider = context.read<PluginProvider>();
    if (!debounce) {
      provider.setValue(widget.pluginId, key, value);
      return;
    }
    _debounces[key]?.cancel();
    _debounces[key] = Timer(const Duration(milliseconds: 400), () {
      provider.setValue(widget.pluginId, key, value);
    });
  }

  Future<void> _editDefinition(PluginRecord record) async {
    final bundle = await Navigator.of(context).push<PluginBundle>(
      MaterialPageRoute(builder: (_) => PluginEditorPage(record: record)),
    );
    if (!mounted || bundle == null) return;
    final provider = context.read<PluginProvider>();
    await provider.save(
      record.copyWith(manifest: bundle.manifest, script: bundle.script),
    );
  }

  Future<void> _export(PluginRecord record) async {
    final l10n = AppLocalizations.of(context)!;
    final bytes = PluginBundleCodec.encodeZip(
      PluginBundle(manifest: record.manifest, script: record.script),
    );
    try {
      final path = await FilePicker.platform.saveFile(
        fileName: '${record.manifest.id}.clabplugin',
        type: FileType.custom,
        allowedExtensions: const ['clabplugin'],
        bytes: bytes,
      );
      if (path != null &&
          (Platform.isMacOS || Platform.isLinux || Platform.isWindows)) {
        await File(path).writeAsBytes(bytes);
      }
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.pluginsExportSuccess,
        type: NotificationType.success,
      );
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.pluginsImportFailed,
        type: NotificationType.error,
      );
    }
  }

  Future<void> _delete(PluginRecord record) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.pluginsDeleteConfirmTitle),
        content: Text(l10n.pluginsDeleteConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.providerDetailPageCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.quickPhraseDeleteButton),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await context.read<PluginProvider>().delete(record.manifest.id);
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final record = context.watch<PluginProvider>().byId(widget.pluginId);
    if (record == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.pluginsTitle)),
        body: const SizedBox.shrink(),
      );
    }
    final language = Localizations.localeOf(context).toString();
    final title = record.manifest.titleFor(language);
    final description = record.manifest.descriptionFor(language).trim();
    final detail = record.manifest.detailFor(language);
    final detailText = detail
        .replaceAll(RegExp(r'!\[[^\]]*\]\([^)\s]+\)'), '')
        .trim();
    final preview = _previewSvg(record.manifest, language, detail);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            PluginIcon(manifest: record.manifest, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.pluginsExportTooltip,
            icon: const Icon(Lucide.Download, size: 20),
            onPressed: () => _export(record),
          ),
          IconButton(
            tooltip: l10n.pluginsEditScriptTooltip,
            icon: const Icon(Lucide.FileCode, size: 20),
            onPressed: () => _editDefinition(record),
          ),
          if (!record.builtIn)
            IconButton(
              tooltip: l10n.quickPhraseDeleteButton,
              icon: Icon(Lucide.Trash2, size: 20, color: cs.error),
              onPressed: () => _delete(record),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.pluginsEnabledLabel),
            subtitle: record.manifest.version.isEmpty
                ? null
                : Text(l10n.pluginsVersionLabel(record.manifest.version)),
            value: record.enabled,
            onChanged: (value) => context.read<PluginProvider>().setEnabled(
              record.manifest.id,
              value,
            ),
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              description,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
          if (detailText.isNotEmpty || preview.isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionTitle(l10n.pluginsSectionDetail),
            if (preview.isNotEmpty) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 640 / 300,
                  child: Container(
                    color: context.appColors.surfaceCard,
                    padding: const EdgeInsets.all(8),
                    child: SvgPicture.string(
                      preview,
                      fit: BoxFit.contain,
                      placeholderBuilder: (_) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ],
            if (detailText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                detailText,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: cs.onSurface.withValues(alpha: 0.75),
                ),
              ),
            ],
          ],
          if (record.manifest.settings.isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionTitle(l10n.pluginsSectionSettings),
            for (final field in record.manifest.settings)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _buildField(record, field),
              ),
          ],
          if (record.manifest.permissions.isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionTitle(l10n.pluginsSectionPermissions),
            for (final permission in record.manifest.permissions)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  permission == PluginPermission.network
                      ? l10n.pluginsPermissionNetwork
                      : l10n.pluginsPermissionFiles,
                ),
                subtitle: Text(
                  permission == PluginPermission.network
                      ? l10n.pluginsPermissionNetworkHint
                      : l10n.pluginsPermissionFilesHint,
                ),
                value: record.granted.contains(permission),
                onChanged: (value) => context.read<PluginProvider>().grant(
                  record.manifest.id,
                  permission,
                  value,
                ),
              ),
            if (record.manifest.allowedHosts.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                l10n.pluginsAllowedHosts,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: AppFontWeights.medium,
                  color: cs.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final host in record.manifest.allowedHosts)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: context.appColors.surfaceCard,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.4),
                          width: 0.6,
                        ),
                      ),
                      child: Text(
                        host,
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurface.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
          if (record.script.trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionTitle(l10n.pluginsSectionScript),
            const SizedBox(height: 8),
            Container(
                constraints: const BoxConstraints(maxHeight: 260),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.appColors.surfaceCard,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                  width: 0.6,
                ),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  record.script,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    height: 1.45,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _previewSvg(PluginManifest manifest, String language, String detail) {
    final direct = manifest.previewFor(language);
    if (direct.isNotEmpty) return direct;
    final image = PluginManifest.firstDetailImage(detail);
    if (image == null) return '';
    final source = image.source;
    return manifest.previews[source] ??
        manifest.previews[source.split('/').last] ??
        '';
  }

  Widget _buildField(PluginRecord record, PluginField field) {
    final value = record.valueFor(field.key);
    switch (field.type) {
      case PluginFieldType.toggle:
        return SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label),
          subtitle: field.hint == null ? null : Text(field.hint!),
          value: value == true,
          onChanged: (v) => _writeValue(field.key, v),
        );
      case PluginFieldType.select:
        final options = field.options;
        if (options.isEmpty) {
          return _FieldShell(label: field.label, hint: field.hint, child: const SizedBox.shrink());
        }
        final current = value?.toString() ?? '';
        final safe = options.any((o) => o.value == current)
            ? current
            : options.first.value;
        return _FieldShell(
          label: field.label,
          hint: field.hint,
          child: DropdownButtonFormField<String>(
            initialValue: safe,
            isDense: true,
            items: [
              for (final option in options)
                DropdownMenuItem(
                  value: option.value,
                  child: Text(
                    option.label.isEmpty ? option.value : option.label,
                  ),
                ),
            ],
            onChanged: (v) => _writeValue(field.key, v),
          ),
        );
      case PluginFieldType.number:
        return _FieldShell(
          label: field.label,
          hint: field.hint,
          child: TextFormField(
            initialValue: value?.toString() ?? '',
            keyboardType: const TextInputType.numberWithOptions(
              signed: true,
              decimal: true,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) =>
                _writeValue(field.key, num.tryParse(v.trim()), debounce: true),
          ),
        );
      case PluginFieldType.slider:
        final min = field.min ?? 0;
        final max = field.max ?? 10;
        final current = (value is num ? value.toDouble() : min).clamp(min, max);
        return _FieldShell(
          label: '${field.label}  ${current.toStringAsFixed(0)}',
          hint: field.hint,
          child: Slider(
            min: min,
            max: max,
            divisions: (max - min).round().abs().clamp(1, 100),
            value: current,
            onChanged: (v) => _writeValue(field.key, v.round()),
          ),
        );
      case PluginFieldType.textarea:
        return _FieldShell(
          label: field.label,
          hint: field.hint,
          child: TextFormField(
            initialValue: value?.toString() ?? '',
            minLines: 3,
            maxLines: 8,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => _writeValue(field.key, v, debounce: true),
          ),
        );
      case PluginFieldType.text:
        return _FieldShell(
          label: field.label,
          hint: field.hint,
          child: TextFormField(
            initialValue: value?.toString() ?? '',
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => _writeValue(field.key, v, debounce: true),
          ),
        );
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: AppFontWeights.emphasis,
        letterSpacing: 0.2,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
      ),
    );
  }
}

class _FieldShell extends StatelessWidget {
  const _FieldShell({required this.label, required this.child, this.hint});

  final String label;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13)),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              hint!,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}