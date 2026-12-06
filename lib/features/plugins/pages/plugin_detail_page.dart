import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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

  /// Re-reads the bundle so a document that failed to load is parsed again.
  Future<void> _retryDetail() async {
    final provider = context.read<PluginProvider>();
    await provider.loadAll();
    if (!mounted) return;
    setState(() {});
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
    final manifest = record.manifest;
    final language = Localizations.localeOf(context).toString();
    final title = manifest.titleFor(language);
    final description = manifest.descriptionFor(language).trim();
    final detail = manifest.detailDocFor(language);
    return Scaffold(
      appBar: AppBar(
        title: Text(title, overflow: TextOverflow.ellipsis),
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
          _DetailHeader(
            manifest: manifest,
            title: title,
            description: description,
          ),
          if (manifest.warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            _MetadataDiagnostic(warnings: manifest.warnings),
          ],
          const SizedBox(height: 4),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.pluginsEnabledLabel),
            subtitle: manifest.version.isEmpty
                ? null
                : Text(l10n.pluginsVersionLabel(manifest.version)),
            value: record.enabled,
            onChanged: (value) => context.read<PluginProvider>().setEnabled(
              manifest.id,
              value,
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle(l10n.pluginsSectionDetail),
          const SizedBox(height: 8),
          _DetailDocument(detail: detail, onRetry: _retryDetail),
          if (manifest.settings.isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionTitle(l10n.pluginsSectionSettings),
            for (final field in manifest.settings)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _buildField(record, field),
              ),
          ],
          if (manifest.permissions.isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionTitle(l10n.pluginsSectionPermissions),
            for (final permission in manifest.permissions)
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
                  manifest.id,
                  permission,
                  value,
                ),
              ),
            if (manifest.allowedHosts.isNotEmpty) ...[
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
                  for (final host in manifest.allowedHosts)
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
          return _FieldShell(
            label: field.label,
            hint: field.hint,
            child: const SizedBox.shrink(),
          );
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

/// Localized title and description at the top of the page.
class _DetailHeader extends StatelessWidget {
  const _DetailHeader({
    required this.manifest,
    required this.title,
    required this.description,
  });

  final PluginManifest manifest;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: PluginIcon(manifest: manifest, size: 36, color: cs.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: AppFontWeights.semibold,
                  color: cs.onSurface,
                ),
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: cs.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// DSH metadata diagnostic: non-fatal problems, one bar above the document.
class _MetadataDiagnostic extends StatelessWidget {
  const _MetadataDiagnostic({required this.warnings});

  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.error.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.error.withValues(alpha: 0.28), width: 0.6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Lucide.CircleAlert, size: 14, color: cs.error),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${AppLocalizations.of(context)!.pluginsDetailMetadataDiagnostic}: ',
                    style: TextStyle(fontWeight: AppFontWeights.semibold),
                  ),
                  TextSpan(text: warnings.join(' · ')),
                ],
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: cs.onSurface.withValues(alpha: 0.78),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The detail section: failure, empty, or the document body and its image.
class _DetailDocument extends StatelessWidget {
  const _DetailDocument({required this.detail, required this.onRetry});

  final PluginDetail detail;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final error = detail.error.trim();
    if (error.isNotEmpty) {
      return _DetailError(path: detail.path, error: error, onRetry: onRetry);
    }
    final body = _stripImages(detail.body).trim();
    final image = detail.image;
    final alt = detail.imageAlt.trim().isNotEmpty
        ? detail.imageAlt.trim()
        : (PluginManifest.firstDetailImage(detail.body)?.alt.trim() ?? '');
    if (body.isEmpty && image.isEmpty) return const _DetailEmpty();
    final readme = _isReadme(detail.path);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (readme) ...[
          const _ReadmeFallbackNote(),
          const SizedBox(height: 10),
        ],
        if (!image.isEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              color: context.appColors.surfaceCard,
              padding: const EdgeInsets.all(8),
              child: AspectRatio(
                aspectRatio: 640 / 300,
                child: PluginImage(
                  data: image,
                  fit: BoxFit.contain,
                  semanticLabel: alt.isEmpty ? null : alt,
                  fallback: const _UnavailableImage(),
                ),
              ),
            ),
          ),
          if (alt.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                alt,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.4,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (body.isNotEmpty) _DetailMarkdown(body: body),
      ],
    );
  }

  static String _stripImages(String body) =>
      body.replaceAll(RegExp(r'!\[[^\]]*\]\([^)\s]+\)'), '');

  static bool _isReadme(String path) =>
      path.trim().toLowerCase().endsWith('readme.md');
}

class _ReadmeFallbackNote extends StatelessWidget {
  const _ReadmeFallbackNote();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            Lucide.BookOpen,
            size: 13,
            color: cs.onSurface.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            AppLocalizations.of(context)!.pluginsDetailReadmeFallback,
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: cs.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailEmpty extends StatelessWidget {
  const _DetailEmpty();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: context.appColors.surfaceCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.35),
          width: 0.6,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Lucide.FileText,
              size: 14,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.pluginsDetailEmpty,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({
    required this.path,
    required this.error,
    required this.onRetry,
  });

  final String path;
  final String error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.error.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.error.withValues(alpha: 0.28), width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Lucide.CircleAlert, size: 15, color: cs.error),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.pluginsDetailFailed,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: AppFontWeights.semibold,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
          if (path.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                path.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: cs.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              error,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Lucide.RefreshCw, size: 14),
              label: Text(AppLocalizations.of(context)!.pluginsDetailRetry),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnavailableImage extends StatelessWidget {
  const _UnavailableImage();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Lucide.ImageOff,
            size: 18,
            color: cs.onSurface.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 6),
          Text(
            AppLocalizations.of(context)!.pluginsDetailImageUnavailable,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }
}

/// A deliberately small markdown renderer: paragraphs, headings, lists, code
/// blocks, block quotes, bold and inline code. Links become plain text and
/// raw HTML is left alone, as the DSH detail document specifies.
class _DetailMarkdown extends StatelessWidget {
  const _DetailMarkdown({required this.body});

  final String body;

  static final RegExp _heading = RegExp(r'^(#{1,6})\s+(.*)$');
  static final RegExp _bullet = RegExp(r'^[-*+]\s+(.*)$');
  static final RegExp _ordered = RegExp(r'^(\d{1,3})[.)]\s+(.*)$');
  static final RegExp _quote = RegExp(r'^>\s?(.*)$');
  static final RegExp _rule = RegExp(r'^(-{3,}|\*{3,}|_{3,})$');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = TextStyle(
      fontSize: 13,
      height: 1.55,
      color: cs.onSurface.withValues(alpha: 0.78),
    );
    final lines = body
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final blocks = <Widget>[];
    final paragraph = <String>[];
    var index = 0;

    void flushParagraph() {
      final text = paragraph.join(' ').trim();
      paragraph.clear();
      if (text.isEmpty) return;
      blocks.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _rich(text, base, cs),
        ),
      );
    }

    while (index < lines.length) {
      final raw = lines[index];
      final trimmed = raw.trim();
      if (trimmed.startsWith('```')) {
        flushParagraph();
        final code = <String>[];
        index++;
        while (index < lines.length && !lines[index].trim().startsWith('```')) {
          code.add(lines[index]);
          index++;
        }
        if (index < lines.length) index++;
        blocks.add(_codeBlock(code.join('\n'), cs));
        continue;
      }
      if (trimmed.isEmpty) {
        flushParagraph();
        index++;
        continue;
      }
      final heading = _heading.firstMatch(trimmed);
      if (heading != null) {
        flushParagraph();
        final level = heading.group(1)!.length;
        final size = switch (level) {
          1 => 16.0,
          2 => 15.0,
          3 => 14.0,
          _ => 13.0,
        };
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: _rich(
              heading.group(2) ?? '',
              base.copyWith(
                fontSize: size,
                fontWeight: AppFontWeights.semibold,
              ),
              cs,
            ),
          ),
        );
        index++;
        continue;
      }
      final bullet = _bullet.firstMatch(trimmed);
      if (bullet != null) {
        flushParagraph();
        blocks.add(
          _listItem('•', bullet.group(1) ?? '', _indent(raw), base, cs),
        );
        index++;
        continue;
      }
      final ordered = _ordered.firstMatch(trimmed);
      if (ordered != null) {
        flushParagraph();
        blocks.add(
          _listItem(
            '${ordered.group(1)}.',
            ordered.group(2) ?? '',
            _indent(raw),
            base,
            cs,
          ),
        );
        index++;
        continue;
      }
      if (_rule.hasMatch(trimmed)) {
        flushParagraph();
        blocks.add(const Divider(height: 16));
        index++;
        continue;
      }
      final quote = _quote.firstMatch(trimmed);
      if (quote != null) {
        flushParagraph();
        blocks.add(
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.7),
                  width: 2,
                ),
              ),
            ),
            child: _rich(
              quote.group(1) ?? '',
              base.copyWith(color: cs.onSurface.withValues(alpha: 0.62)),
              cs,
            ),
          ),
        );
        index++;
        continue;
      }
      paragraph.add(trimmed);
      index++;
    }
    flushParagraph();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: blocks);
  }

  static double _indent(String line) {
    final spaces = line.length - line.trimLeft().length;
    return (spaces > 8 ? 8 : spaces) * 4.0;
  }

  static Widget _rich(String text, TextStyle style, ColorScheme cs) =>
      Text.rich(TextSpan(children: _spans(text, cs)), style: style);

  static Widget _listItem(
    String marker,
    String text,
    double indent,
    TextStyle base,
    ColorScheme cs,
  ) {
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            child: Text(
              marker,
              style: base.copyWith(color: cs.onSurface.withValues(alpha: 0.55)),
            ),
          ),
          Expanded(child: _rich(text, base, cs)),
        ],
      ),
    );
  }

  static Widget _codeBlock(String code, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cs.onSurface.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.35),
            width: 0.6,
          ),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Text(
            code,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              height: 1.45,
            ),
          ),
        ),
      ),
    );
  }

  static List<InlineSpan> _spans(String text, ColorScheme cs) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(
      r'(\*\*|__)(.+?)\1|`([^`]+)`|\[([^\]]*)\]\([^)]*\)',
    );
    var cursor = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final code = match.group(3);
      final link = match.group(4);
      if (code != null) {
        spans.add(
          TextSpan(
            text: code,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              backgroundColor: cs.onSurface.withValues(alpha: 0.06),
            ),
          ),
        );
      } else if (link != null) {
        spans.add(TextSpan(text: link));
      } else {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return spans;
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
