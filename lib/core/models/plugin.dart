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

/// Icon payload: inline SVG markup, or base64 bytes for raster formats.
enum PluginIconKind { none, svg, png, jpeg, webp }

class PluginIconData {
  const PluginIconData(this.kind, this.payload);

  static const PluginIconData empty = PluginIconData(PluginIconKind.none, '');

  final PluginIconKind kind;
  final String payload;

  bool get isEmpty => kind == PluginIconKind.none || payload.trim().isEmpty;

  Map<String, dynamic> toJson() => {'kind': kind.name, 'payload': payload};

  static PluginIconData fromJson(Object? raw) {
    if (raw is! Map) return empty;
    final kind = PluginIconKind.values.firstWhere(
      (e) => e.name == raw['kind'],
      orElse: () => PluginIconKind.none,
    );
    return PluginIconData(kind, raw['payload']?.toString() ?? '');
  }
}

/// One localized detail document, already resolved to its body and image.
class PluginDetail {
  const PluginDetail({
    this.path = '',
    this.body = '',
    this.imageAlt = '',
    this.image = PluginIconData.empty,
    this.error = '',
  });

  final String path;
  final String body;
  final String imageAlt;
  final PluginIconData image;

  /// Non-empty when a declared document could not be read.
  final String error;

  bool get isEmpty => body.trim().isEmpty && error.isEmpty;

  Map<String, dynamic> toJson() => {
    if (path.isNotEmpty) 'path': path,
    if (body.isNotEmpty) 'body': body,
    if (imageAlt.isNotEmpty) 'imageAlt': imageAlt,
    if (!image.isEmpty) 'image': image.toJson(),
    if (error.isNotEmpty) 'error': error,
  };

  static PluginDetail fromJson(Object? raw) {
    if (raw is! Map) return const PluginDetail();
    return PluginDetail(
      path: raw['path']?.toString() ?? '',
      body: raw['body']?.toString() ?? '',
      imageAlt: raw['imageAlt']?.toString() ?? '',
      image: PluginIconData.fromJson(raw['image']),
      error: raw['error']?.toString() ?? '',
    );
  }
}

/// A tool the plugin adds to the model, mirroring a Harness plugin's ctx.tools.
class PluginTool {
  const PluginTool({
    required this.name,
    this.description = '',
    this.parameters = const <String, Object?>{},
    this.handler = '',
  });

  final String name;
  final String description;
  final Map<String, Object?> parameters;

  /// Lua function in the entry script; defaults to [name] when empty.
  final String handler;

  Map<String, dynamic> toJson() => {
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (parameters.isNotEmpty) 'parameters': parameters,
    if (handler.isNotEmpty) 'handler': handler,
  };

  static PluginTool? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    final params = raw['parameters'];
    return PluginTool(
      name: name,
      description: raw['description']?.toString() ?? '',
      parameters: params is Map
          ? params.map((key, value) => MapEntry(key.toString(), value))
          : const <String, Object?>{},
      handler: raw['handler']?.toString() ?? '',
    );
  }
}

/// A place in the app where a plugin can contribute UI, mirroring a Harness slot.
class PluginSlot {
  const PluginSlot({required this.id, this.text = '', this.icon = ''});

  static const String composerDock = 'conversation.composer.dock';
  static const String messageFooter = 'conversation.message.footer';
  static const String homeBanner = 'home.banner';

  static const List<String> known = <String>[
    composerDock,
    messageFooter,
    homeBanner,
  ];

  final String id;

  /// Static label, or a Lua expression handled by the plugin script.
  final String text;
  final String icon;

  Map<String, dynamic> toJson() => {
    'id': id,
    if (text.isNotEmpty) 'text': text,
    if (icon.isNotEmpty) 'icon': icon,
  };

  static PluginSlot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    return PluginSlot(
      id: id,
      text: raw['text']?.toString() ?? '',
      icon: raw['icon']?.toString() ?? '',
    );
  }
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
    this.iconData = PluginIconData.empty,
    this.readme = '',
    this.files = const <String>[],
    this.warnings = const <String>[],
    this.details = const <String, PluginDetail>{},
    this.tools = const <PluginTool>[],
    this.slots = const <PluginSlot>[],
    this.disabledByDefault = false,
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

  /// Package icon as delivered (SVG markup or base64 raster). Wins over [iconSvg].
  final PluginIconData iconData;

  /// Package README, the fallback body for the detail page.
  final String readme;

  /// Paths the package declares in its files list.
  final List<String> files;

  /// Non-fatal metadata problems, shown on the plugin page.
  final List<String> warnings;

  /// Localized detail documents keyed by language code.
  final Map<String, PluginDetail> details;

  /// Tools this plugin adds to the model.
  final List<PluginTool> tools;

  /// Places in the app this plugin contributes UI to.
  final List<PluginSlot> slots;

  /// Rows a bundle ships disabled, like a Harness patch row.
  final bool disabledByDefault;

  bool allows(PluginPermission permission) => permissions.contains(permission);

  bool get isScriptable => entry.trim().isNotEmpty;

  /// Language fallback chain: the exact tag, its base language, then English.
  static List<String> languageChain(String? languageCode) {
    final out = <String>[];
    void push(String value) {
      final key = value.trim().toLowerCase();
      if (key.isNotEmpty && !out.contains(key)) out.add(key);
    }

    final raw = (languageCode ?? '').trim();
    if (raw.isNotEmpty) {
      push(raw);
      push(raw.replaceAll('_', '-'));
      push(raw.replaceAll('-', '_'));
      push(raw.split(RegExp('[-_]')).first);
    }
    push('en');
    return out;
  }

  static String _pick(Map<String, String> source, String? languageCode) {
    for (final key in languageChain(languageCode)) {
      final value = source[key];
      if (value != null && value.isNotEmpty) return value;
    }
    return source.values.firstWhere((e) => e.isNotEmpty, orElse: () => '');
  }

  PluginLocale localeFor(String? languageCode) {
    for (final key in languageChain(languageCode)) {
      final locale = locales[key];
      if (locale != null && !locale.isEmpty) return locale;
    }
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

  /// Detail document for [languageCode], falling back to the README when no
  /// locale in the chain declares one (a Harness bundle does the same).
  PluginDetail detailDocFor(String? languageCode) {
    for (final key in languageChain(languageCode)) {
      final doc = details[key];
      if (doc != null && !doc.isEmpty) return doc;
    }
    if (readme.trim().isNotEmpty) {
      return PluginDetail(path: 'README.md', body: readme);
    }
    return const PluginDetail();
  }

  String? detailPathFor(String? languageCode) {
    for (final key in languageChain(languageCode)) {
      final locale = locales[key];
      if (locale != null && locale.detail.isNotEmpty) return locale.detail;
    }
    return null;
  }

  /// Icon to paint: the delivered package icon first, inline SVG second.
  PluginIconData get resolvedIcon =>
      iconData.isEmpty && iconSvg.trim().isEmpty
      ? PluginIconData.empty
      : (iconData.isEmpty
            ? PluginIconData(PluginIconKind.svg, iconSvg)
            : iconData);

  String previewFor(String? languageCode) => _pick(previews, languageCode);

  /// First image reference in the detail document: (alt, source).
  static ({String alt, String source})? firstDetailImage(String detail) {
    final match = RegExp(r'!\[([^\]]*)\]\(([^)\s]+)').firstMatch(detail);
    if (match == null) return null;
    return (alt: match.group(1) ?? '', source: match.group(2) ?? '');
  }

  static List<String> _stringList(Object? raw) {
    final out = <String>[];
    if (raw is! List) return out;
    for (final entry in raw) {
      final value = entry?.toString().trim() ?? '';
      if (value.isNotEmpty) out.add(value);
    }
    return out;
  }

  static Map<String, PluginDetail> _detailMap(Object? raw) {
    final out = <String, PluginDetail>{};
    if (raw is! Map) return out;
    raw.forEach((key, value) {
      final lang = key.toString().trim().toLowerCase();
      if (lang.isEmpty) return;
      final detail = PluginDetail.fromJson(value);
      if (!detail.isEmpty) out[lang] = detail;
    });
    return out;
  }

  static List<PluginTool> _toolList(Object? raw) {
    final out = <PluginTool>[];
    if (raw is! List) return out;
    for (final entry in raw) {
      final tool = PluginTool.fromJson(entry);
      if (tool != null) out.add(tool);
    }
    return out;
  }

  static List<PluginSlot> _slotList(Object? raw) {
    final out = <PluginSlot>[];
    if (raw is! List) return out;
    for (final entry in raw) {
      final slot = PluginSlot.fromJson(entry);
      if (slot != null) out.add(slot);
    }
    return out;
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
    PluginIconData? iconData,
    String? readme,
    List<String>? files,
    List<String>? warnings,
    Map<String, PluginDetail>? details,
    List<PluginTool>? tools,
    List<PluginSlot>? slots,
    bool? disabledByDefault,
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
    iconData: iconData ?? this.iconData,
    readme: readme ?? this.readme,
    files: files ?? this.files,
    warnings: warnings ?? this.warnings,
    details: details ?? this.details,
    tools: tools ?? this.tools,
    slots: slots ?? this.slots,
    disabledByDefault: disabledByDefault ?? this.disabledByDefault,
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
    if (!iconData.isEmpty) 'iconData': iconData.toJson(),
    if (readme.isNotEmpty) 'readme': readme,
    if (files.isNotEmpty) 'files': files,
    if (warnings.isNotEmpty) 'warnings': warnings,
    if (details.isNotEmpty)
      'details': details.map((key, value) => MapEntry(key, value.toJson())),
    if (tools.isNotEmpty) 'tools': tools.map((e) => e.toJson()).toList(),
    if (slots.isNotEmpty) 'slots': slots.map((e) => e.toJson()).toList(),
    if (disabledByDefault) 'disabledByDefault': true,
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
      iconData: PluginIconData.fromJson(
        json['iconData'] ?? (json['icon'] is Map ? json['icon'] : null),
      ),
      readme: (json['readme'] as String?) ?? '',
      files: _stringList(json['files']),
      warnings: _stringList(json['warnings']),
      details: _detailMap(json['details']),
      tools: _toolList(json['tools']),
      slots: _slotList(json['slots']),
      disabledByDefault: json['disabledByDefault'] == true,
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
    this.files = const <String, String>{},
  });

  final PluginManifest manifest;
  final String script;

  /// Package files (relative path to UTF-8 text) kept so a JS entry can be
  /// unpacked into the workspace plugin host without the original archive.
  final Map<String, String> files;
  final bool builtIn;
  final bool enabled;
  final Set<PluginPermission> granted;
  final Map<String, Object?> values;

  /// Whether the package ships a JavaScript entry that only the workspace
  /// node host can run. Lua packages report false even when they also carry an
  /// index.js for documentation.
  bool get runsInNodeHost =>
      files.keys.any(_isJavaScriptPath) || _isJavaScriptPath(manifest.entry);

  static bool _isJavaScriptPath(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.js') ||
        lower.endsWith('.mjs') ||
        lower.endsWith('.cjs');
  }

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
    Map<String, String>? files,
  }) => PluginRecord(
    manifest: manifest ?? this.manifest,
    script: script ?? this.script,
    builtIn: builtIn ?? this.builtIn,
    enabled: enabled ?? this.enabled,
    granted: granted ?? this.granted,
    values: values ?? this.values,
    files: files ?? this.files,
  );

  Map<String, dynamic> toJson() => {
    'manifest': manifest.toJson(),
    'script': script,
    'builtIn': builtIn,
    'enabled': enabled,
    'granted': granted.map((e) => e.name).toList(),
    'values': values,
    'files': files,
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
    final files = <String, String>{};
    final rawFiles = json['files'];
    if (rawFiles is Map) {
      rawFiles.forEach((key, value) {
        if (value is String) files[key.toString()] = value;
      });
    }
    return PluginRecord(
      manifest: manifest,
      script: (json['script'] as String?) ?? '',
      builtIn: json['builtIn'] == true,
      enabled: json['enabled'] == true,
      granted: granted,
      values: values,
      files: files,
    );
  }
}

class PluginBundle {
  const PluginBundle({
    required this.manifest,
    required this.script,
    this.files = const <String, String>{},
  });

  final PluginManifest manifest;
  final String script;

  /// Text files of the package (relative path to UTF-8 content).
  final Map<String, String> files;

  String encode() => const JsonEncoder.withIndent('  ').convert({
    'manifest': manifest.toJson(),
    'script': script,
    'files': files,
  });

  static PluginBundle? decode(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final manifest = PluginManifest.fromJson(
        (json['manifest'] as Map).cast<String, dynamic>(),
      );
      if (manifest == null) return null;
      final files = <String, String>{};
      final rawFiles = json['files'];
      if (rawFiles is Map) {
        rawFiles.forEach((key, value) {
          if (value is String) files[key.toString()] = value;
        });
      }
      return PluginBundle(
        manifest: manifest,
        script: (json['script'] as String?) ?? '',
        files: files,
      );
    } catch (_) {
      return null;
    }
  }
}
