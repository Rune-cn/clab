import 'dart:convert';

enum PluginPermission { network, files }

enum PluginFieldType { text, textarea, toggle, select, number, slider }

class PluginOption {
  const PluginOption(this.value, this.label);

  final String value;
  final String label;

  Map<String, dynamic> toJson() => {'value': value, 'label': label};

  static PluginOption fromJson(Map<String, dynamic> json) => PluginOption(
    (json['value'] as String?) ?? '',
    (json['label'] as String?) ?? '',
  );
}

class PluginField {
  const PluginField({
    required this.key,
    required this.label,
    this.type = PluginFieldType.text,
    this.defaultValue,
    this.options = const <PluginOption>[],
    this.min,
    this.max,
    this.hint,
  });

  final String key;
  final String label;
  final PluginFieldType type;
  final Object? defaultValue;
  final List<PluginOption> options;
  final double? min;
  final double? max;
  final String? hint;

  Map<String, dynamic> toJson() => {
    'key': key,
    'label': label,
    'type': type.name,
    if (defaultValue != null) 'default': defaultValue,
    if (options.isNotEmpty) 'options': options.map((e) => e.toJson()).toList(),
    if (min != null) 'min': min,
    if (max != null) 'max': max,
    if (hint != null) 'hint': hint,
  };

  static PluginField? fromJson(Map<String, dynamic> json) {
    final key = (json['key'] as String?)?.trim() ?? '';
    if (key.isEmpty) return null;
    final rawLabel = (json['label'] as String?)?.trim() ?? '';
    final label = rawLabel.isEmpty ? key : rawLabel;
    final type = PluginFieldType.values.firstWhere(
      (e) => e.name == json['type'],
      orElse: () => PluginFieldType.text,
    );
    final options = <PluginOption>[];
    final rawOptions = json['options'];
    if (rawOptions is List) {
      for (final entry in rawOptions) {
        if (entry is Map) {
          options.add(PluginOption.fromJson(entry.cast<String, dynamic>()));
        }
      }
    }
    return PluginField(
      key: key,
      label: label,
      type: type,
      defaultValue: json['default'],
      options: options,
      min: (json['min'] as num?)?.toDouble(),
      max: (json['max'] as num?)?.toDouble(),
      hint: json['hint'] as String?,
    );
  }
}

/// Per-language display metadata, mirroring DeepSeek Harness bundles
/// (locale/en.json -> meta.title / meta.description / meta.detail).
class PluginLocale {
  const PluginLocale({
    this.title = '',
    this.description = '',
    this.detail = '',
  });

  final String title;
  final String description;

  /// Package-relative path to a single-image detail document.
  final String detail;

  bool get isEmpty => title.isEmpty && description.isEmpty && detail.isEmpty;

  Map<String, dynamic> toJson() => {
    if (title.isNotEmpty) 'title': title,
    if (description.isNotEmpty) 'description': description,
    if (detail.isNotEmpty) 'detail': detail,
  };

  static PluginLocale fromJson(Map<String, dynamic> json) => PluginLocale(
    title: (json['title'] as String?)?.trim() ?? '',
    description: (json['description'] as String?)?.trim() ?? '',
    detail: (json['detail'] as String?)?.trim() ?? '',
  );
}

class PluginManifest {
  const PluginManifest({
    required this.id,
    required this.name,
    this.version = '1.0.0',
    this.description = '',
    this.author = '',
    this.entry = 'main.lua',
    this.icon = 'puzzle',
    this.permissions = const <PluginPermission>[],
    this.allowedHosts = const <String>[],
    this.settings = const <PluginField>[],
    this.locales = const <String, PluginLocale>{},
    this.iconSvg = '',
    this.docs = const <String, String>{},
    this.previews = const <String, String>{},
  });

  static const int schemaVersion = 2;

  final String id;
  final String name;
  final String version;
  final String description;
  final String author;
  final String entry;
  final String icon;
  final List<PluginPermission> permissions;
  final List<String> allowedHosts;
  final List<PluginField> settings;

  /// Localized display metadata keyed by language code (en, zh, ...).
  final Map<String, PluginLocale> locales;

  /// Inline SVG markup for the plugin icon. Empty means fall back to [icon].
  final String iconSvg;

  /// Detail document bodies keyed by language code.
  final Map<String, String> docs;

  /// Preview illustration markup keyed by language code.
  final Map<String, String> previews;

  bool allows(PluginPermission permission) => permissions.contains(permission);

  bool get isScriptable => entry.trim().isNotEmpty;

  static String _pick(Map<String, String> source, String? languageCode) {
    if (source.isEmpty) return '';
    final lang = (languageCode ?? '').trim().toLowerCase();
    if (lang.isNotEmpty) {
      final exact = source[lang];
      if (exact != null && exact.isNotEmpty) return exact;
      final base = lang.split(RegExp('[-_]')).first;
      final primary = source[base];
      if (primary != null && primary.isNotEmpty) return primary;
    }
    final fallback = source['en'];
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return source.values.firstWhere((e) => e.isNotEmpty, orElse: () => '');
  }

  PluginLocale localeFor(String? languageCode) {
    if (locales.isEmpty) return const PluginLocale();
    final lang = (languageCode ?? '').trim().toLowerCase();
    if (lang.isNotEmpty) {
      final exact = locales[lang];
      if (exact != null && !exact.isEmpty) return exact;
      final base = lang.split(RegExp('[-_]')).first;
      final primary = locales[base];
      if (primary != null && !primary.isEmpty) return primary;
    }
    final fallback = locales['en'];
    if (fallback != null && !fallback.isEmpty) return fallback;
    return const PluginLocale();
  }

  String titleFor(String? languageCode) {
    final title = localeFor(languageCode).title;
    return title.isEmpty ? name : title;
  }

  String descriptionFor(String? languageCode) {
    final description = localeFor(languageCode).description;
    return description.isEmpty ? this.description : description;
  }

  String detailFor(String? languageCode) => _pick(docs, languageCode);

  String previewFor(String? languageCode) => _pick(previews, languageCode);

  /// First image reference in the detail document: (alt, source).
  static ({String alt, String source})? firstDetailImage(String detail) {
    final match = RegExp(r'!\[([^\]]*)\]\(([^)\s]+)').firstMatch(detail);
    if (match == null) return null;
    return (alt: match.group(1) ?? '', source: match.group(2) ?? '');
  }

  PluginManifest copyWith({
    String? name,
    String? version,
    String? description,
    String? author,
    String? entry,
    String? icon,
    String? iconSvg,
    List<PluginField>? settings,
    Map<String, PluginLocale>? locales,
    Map<String, String>? docs,
    Map<String, String>? previews,
  }) => PluginManifest(
    id: id,
    name: name ?? this.name,
    version: version ?? this.version,
    description: description ?? this.description,
    author: author ?? this.author,
    entry: entry ?? this.entry,
    icon: icon ?? this.icon,
    iconSvg: iconSvg ?? this.iconSvg,
    permissions: permissions,
    allowedHosts: allowedHosts,
    settings: settings ?? this.settings,
    locales: locales ?? this.locales,
    docs: docs ?? this.docs,
    previews: previews ?? this.previews,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'name': name,
    'version': version,
    'description': description,
    'author': author,
    'entry': entry,
    'icon': icon,
    if (permissions.isNotEmpty)
      'permissions': permissions.map((e) => e.name).toList(),
    if (allowedHosts.isNotEmpty) 'allowedHosts': allowedHosts,
    if (settings.isNotEmpty) 'settings': settings.map((e) => e.toJson()).toList(),
    if (locales.isNotEmpty)
      'locales': locales.map((key, value) => MapEntry(key, value.toJson())),
    if (iconSvg.isNotEmpty) 'iconSvg': iconSvg,
    if (docs.isNotEmpty) 'docs': docs,
    if (previews.isNotEmpty) 'previews': previews,
  };

  static PluginManifest? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    if (id.isEmpty) return null;
    final rawPermissions = json['permissions'];
    final permissions = <PluginPermission>[];
    if (rawPermissions is List) {
      for (final entry in rawPermissions) {
        for (final value in PluginPermission.values) {
          if (value.name == entry) permissions.add(value);
        }
      }
    }
    final hosts = <String>[];
    final rawHosts = json['allowedHosts'];
    if (rawHosts is List) {
      for (final entry in rawHosts) {
        final host = entry?.toString().trim().toLowerCase() ?? '';
        if (host.isNotEmpty) hosts.add(host);
      }
    }
    final fields = <PluginField>[];
    final rawSettings = json['settings'];
    if (rawSettings is List) {
      for (final entry in rawSettings) {
        if (entry is Map) {
          final field = PluginField.fromJson(entry.cast<String, dynamic>());
          if (field != null) fields.add(field);
        }
      }
    }
    final locales = <String, PluginLocale>{};
    final rawLocales = json['locales'];
    if (rawLocales is Map) {
      rawLocales.forEach((key, value) {
        final lang = key.toString().trim().toLowerCase();
        if (lang.isEmpty || value is! Map) return;
        final locale = PluginLocale.fromJson(value.cast<String, dynamic>());
        if (!locale.isEmpty) locales[lang] = locale;
      });
    }
    Map<String, String> stringMap(Object? raw) {
      final out = <String, String>{};
      if (raw is! Map) return out;
      raw.forEach((key, value) {
        final lang = key.toString().trim().toLowerCase();
        final text = value?.toString() ?? '';
        if (lang.isNotEmpty && text.isNotEmpty) out[lang] = text;
      });
      return out;
    }

    return PluginManifest(
      id: id,
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? (json['name'] as String).trim()
          : id,
      version: (json['version'] as String?)?.trim().isNotEmpty == true
          ? (json['version'] as String).trim()
          : '1.0.0',
      description: (json['description'] as String?) ?? '',
      author: (json['author'] as String?) ?? '',
      entry: (json['entry'] as String?)?.trim().isNotEmpty == true
          ? (json['entry'] as String).trim()
          : 'main.lua',
      icon: (json['icon'] as String?)?.trim().isNotEmpty == true
          ? (json['icon'] as String).trim()
          : 'puzzle',
      permissions: permissions,
      allowedHosts: hosts,
      settings: fields,
      locales: locales,
      iconSvg: (json['iconSvg'] as String?) ?? '',
      docs: stringMap(json['docs']),
      previews: stringMap(json['previews']),
    );
  }
}

class PluginRecord {
  const PluginRecord({
    required this.manifest,
    required this.script,
    this.builtIn = false,
    this.enabled = false,
    this.granted = const <PluginPermission>{},
    this.values = const <String, Object?>{},
  });

  final PluginManifest manifest;
  final String script;
  final bool builtIn;
  final bool enabled;
  final Set<PluginPermission> granted;
  final Map<String, Object?> values;

  Object? valueFor(String key) {
    if (values.containsKey(key)) return values[key];
    for (final field in manifest.settings) {
      if (field.key == key) return field.defaultValue;
    }
    return null;
  }

  PluginRecord copyWith({
    PluginManifest? manifest,
    String? script,
    bool? builtIn,
    bool? enabled,
    Set<PluginPermission>? granted,
    Map<String, Object?>? values,
  }) => PluginRecord(
    manifest: manifest ?? this.manifest,
    script: script ?? this.script,
    builtIn: builtIn ?? this.builtIn,
    enabled: enabled ?? this.enabled,
    granted: granted ?? this.granted,
    values: values ?? this.values,
  );

  Map<String, dynamic> toJson() => {
    'manifest': manifest.toJson(),
    'script': script,
    'builtIn': builtIn,
    'enabled': enabled,
    'granted': granted.map((e) => e.name).toList(),
    'values': values,
  };

  static PluginRecord? fromJson(Map<String, dynamic> json) {
    final rawManifest = json['manifest'];
    if (rawManifest is! Map) return null;
    final manifest = PluginManifest.fromJson(rawManifest.cast<String, dynamic>());
    if (manifest == null) return null;
    final granted = <PluginPermission>{};
    final rawGranted = json['granted'];
    if (rawGranted is List) {
      for (final entry in rawGranted) {
        for (final value in PluginPermission.values) {
          if (value.name == entry) granted.add(value);
        }
      }
    }
    final values = <String, Object?>{};
    final rawValues = json['values'];
    if (rawValues is Map) {
      rawValues.forEach((key, value) {
        values[key.toString()] = value;
      });
    }
    return PluginRecord(
      manifest: manifest,
      script: (json['script'] as String?) ?? '',
      builtIn: json['builtIn'] == true,
      enabled: json['enabled'] == true,
      granted: granted,
      values: values,
    );
  }
}

class PluginBundle {
  const PluginBundle({required this.manifest, required this.script});

  final PluginManifest manifest;
  final String script;

  String encode() => const JsonEncoder.withIndent('  ').convert({
    'manifest': manifest.toJson(),
    'script': script,
  });

  static PluginBundle? decode(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final manifest = PluginManifest.fromJson(
        (json['manifest'] as Map).cast<String, dynamic>(),
      );
      if (manifest == null) return null;
      return PluginBundle(
        manifest: manifest,
        script: (json['script'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}
