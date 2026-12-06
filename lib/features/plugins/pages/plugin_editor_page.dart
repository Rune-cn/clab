import 'package:flutter/material.dart';

import '../../../core/models/plugin.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';

class PluginEditorPage extends StatefulWidget {
  const PluginEditorPage({super.key, this.record});

  final PluginRecord? record;

  @override
  State<PluginEditorPage> createState() => _PluginEditorPageState();
}

class _PluginEditorPageState extends State<PluginEditorPage> {
  static const String _defaultScript = 'function on_request(ctx)\n'
      '  -- ctx.model, ctx.user_text, clab.settings, clab.ctx.assistant_id\n'
      '  return {\n'
      '    system_prompt_append = "",\n'
      '  }\n'
      'end\n';

  static const Set<String> _iconExtensions = <String>{
    'svg',
    'png',
    'jpg',
    'jpeg',
    'webp',
  };
  static const Set<String> _detailExtensions = <String>{'md', 'markdown'};

  late final TextEditingController _idController;
  late final TextEditingController _nameController;
  late final TextEditingController _versionController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _hostsController;
  late final TextEditingController _iconController;
  late final TextEditingController _detailController;
  late final TextEditingController _scriptController;
  final Set<PluginPermission> _permissions = <PluginPermission>{};
  String? _error;

  /// Locale key the detail document is written to; the UI language.
  String _detailLanguage = 'en';
  bool _detailSeeded = false;

  bool get _isNew => widget.record == null;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    final manifest = record?.manifest;
    _idController = TextEditingController(text: manifest?.id ?? '');
    _nameController = TextEditingController(text: manifest?.name ?? '');
    _versionController = TextEditingController(
      text: manifest?.version ?? '1.0.0',
    );
    _descriptionController = TextEditingController(
      text: manifest?.description ?? '',
    );
    _hostsController = TextEditingController(
      text: manifest?.allowedHosts.join(', ') ?? '',
    );
    _iconController = TextEditingController(text: manifest?.icon ?? '');
    _detailController = TextEditingController();
    _scriptController = TextEditingController(
      text: (record?.script.trim().isEmpty ?? true)
          ? _defaultScript
          : record!.script,
    );
    if (manifest != null) _permissions.addAll(manifest.permissions);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_detailSeeded) return;
    _detailSeeded = true;
    // Seed from this exact locale: reading through the fallback chain would
    // copy another language's path into the user's language on save.
    _detailLanguage = Localizations.localeOf(context).toString().toLowerCase();
    _detailController.text =
        widget.record?.manifest.locales[_detailLanguage]?.detail ?? '';
  }

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    _versionController.dispose();
    _descriptionController.dispose();
    _hostsController.dispose();
    _iconController.dispose();
    _detailController.dispose();
    _scriptController.dispose();
    super.dispose();
  }

  /// A path a bundle may declare: relative, posix separators, inside the
  /// package (DeepSeek Harness rejects absolute paths, URLs and escapes).
  static bool _isPackagePath(String value) {
    if (value.isEmpty) return false;
    if (value.startsWith('/') || value.contains('\\')) return false;
    if (value.contains('://')) return false;
    if (RegExp(r'^[A-Za-z]:').hasMatch(value)) return false;
    for (final segment in value.split('/')) {
      if (segment.isEmpty || segment == '.' || segment == '..') return false;
    }
    return true;
  }

  static bool _hasExtension(String value, Set<String> allowed) {
    final dot = value.lastIndexOf('.');
    if (dot < 0 || dot == value.length - 1) return false;
    return allowed.contains(value.substring(dot + 1).toLowerCase());
  }

  void _save() {
    final l10n = AppLocalizations.of(context)!;
    final id = _idController.text.trim();
    final name = _nameController.text.trim();
    if (id.isEmpty || name.isEmpty) {
      setState(() => _error = l10n.pluginsIdRequired);
      return;
    }
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(id)) {
      setState(() => _error = l10n.pluginsIdInvalid);
      return;
    }
    final iconPath = _iconController.text.trim();
    if (iconPath.isNotEmpty &&
        (!_isPackagePath(iconPath) ||
            !_hasExtension(iconPath, _iconExtensions))) {
      setState(() => _error = AppLocalizations.of(context)!.pluginsEditorIconInvalid);
      return;
    }
    final detailPath = _detailController.text.trim();
    if (detailPath.isNotEmpty &&
        (!_isPackagePath(detailPath) ||
            !_hasExtension(detailPath, _detailExtensions))) {
      setState(() => _error = AppLocalizations.of(context)!.pluginsEditorDetailInvalid);
      return;
    }
    final previous = widget.record?.manifest;
    final hosts = _hostsController.text
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final locales = Map<String, PluginLocale>.from(
      previous?.locales ?? const <String, PluginLocale>{},
    );
    final existingLocale = locales[_detailLanguage] ?? const PluginLocale();
    if (detailPath.isEmpty && existingLocale.isEmpty) {
      locales.remove(_detailLanguage);
    } else {
      locales[_detailLanguage] = PluginLocale(
        title: existingLocale.title,
        description: existingLocale.description,
        detail: detailPath,
      );
    }
    final previousIcon = previous?.icon.trim() ?? '';
    final manifest = PluginManifest(
      id: id,
      name: name,
      version: _versionController.text.trim().isEmpty
          ? '1.0.0'
          : _versionController.text.trim(),
      description: _descriptionController.text.trim(),
      author: previous?.author ?? '',
      entry: previous?.entry ?? 'main.lua',
      icon: iconPath.isNotEmpty
          ? iconPath
          : (previousIcon.isEmpty ? 'puzzle' : previousIcon),
      permissions: PluginPermission.values
          .where(_permissions.contains)
          .toList(growable: false),
      allowedHosts: hosts,
      settings: previous?.settings ?? const <PluginField>[],
      locales: locales,
      iconSvg: previous?.iconSvg ?? '',
      docs: previous?.docs ?? const <String, String>{},
      previews: previous?.previews ?? const <String, String>{},
      iconData: previous?.iconData ?? PluginIconData.empty,
      readme: previous?.readme ?? '',
      files: previous?.files ?? const <String>[],
      warnings: previous?.warnings ?? const <String>[],
      details: previous?.details ?? const <String, PluginDetail>{},
      tools: previous?.tools ?? const <PluginTool>[],
      slots: previous?.slots ?? const <PluginSlot>[],
      disabledByDefault: previous?.disabledByDefault ?? false,
    );
    Navigator.of(
      context,
    ).pop(PluginBundle(manifest: manifest, script: _scriptController.text));
  }

  bool get _hasPackageFields {
    final manifest = widget.record?.manifest;
    if (manifest == null) return false;
    return manifest.iconSvg.trim().isNotEmpty ||
        !manifest.iconData.isEmpty ||
        manifest.docs.isNotEmpty ||
        manifest.locales.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l10n.pluginsNewTitle : l10n.pluginsEditTitle),
        actions: [
          TextButton(
            onPressed: _save,
            child: Text(l10n.providerDetailPageSaveButton),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _EditorField(
            label: l10n.pluginsFieldId,
            hint: l10n.pluginsFieldIdHint,
            child: TextField(
              controller: _idController,
              readOnly: !_isNew,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EditorField(
            label: l10n.pluginsFieldName,
            child: TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EditorField(
            label: l10n.pluginsFieldVersion,
            child: TextField(
              controller: _versionController,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EditorField(
            label: l10n.pluginsFieldDescription,
            child: TextField(
              controller: _descriptionController,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EditorField(
            label: AppLocalizations.of(context)!.pluginsEditorIconLabel,
            hint: AppLocalizations.of(context)!.pluginsEditorIconHint,
            child: TextField(
              controller: _iconController,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                hintText: 'icon.svg',
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EditorField(
            label: AppLocalizations.of(context)!.pluginsEditorDetailLabel,
            hint: AppLocalizations.of(context)!.pluginsEditorDetailHint,
            child: TextField(
              controller: _detailController,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                hintText: 'docs/DETAIL.md',
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EditorField(
            label: l10n.pluginsFieldHosts,
            hint: l10n.pluginsFieldHostsHint,
            child: TextField(
              controller: _hostsController,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                hintText: 'api.example.com, .example.org',
              ),
            ),
          ),
          if (_hasPackageFields) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Lucide.CircleAlert,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.pluginsPackageFieldsHint,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.pluginsPermissionNetwork),
            subtitle: Text(l10n.pluginsPermissionNetworkHint),
            value: _permissions.contains(PluginPermission.network),
            onChanged: (value) => setState(() {
              if (value) {
                _permissions.add(PluginPermission.network);
              } else {
                _permissions.remove(PluginPermission.network);
              }
            }),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.pluginsPermissionFiles),
            subtitle: Text(l10n.pluginsPermissionFilesHint),
            value: _permissions.contains(PluginPermission.files),
            onChanged: (value) => setState(() {
              if (value) {
                _permissions.add(PluginPermission.files);
              } else {
                _permissions.remove(PluginPermission.files);
              }
            }),
          ),
          const SizedBox(height: 12),
          _EditorField(
            label: l10n.pluginsFieldScript,
            hint: l10n.pluginsFieldScriptHint,
            child: TextField(
              controller: _scriptController,
              minLines: 12,
              maxLines: 24,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                height: 1.45,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EditorField extends StatelessWidget {
  const _EditorField({required this.label, required this.child, this.hint});

  final String label;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              hint!,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}
