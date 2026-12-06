// The clab plugin package contract, its scaffold and its static checks.
//
// The package rules are not re-implemented here: validatePluginPackage encodes
// the file map into an in-memory zip and lets PluginBundleCodec.decodeZip decide
// the size caps, the path safety, the icon and detail handling and the files
// declarations. This file only adds the package-level rules the codec leaves out.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../../../models/plugin.dart';
import '../../../plugins/plugin_bundle_codec.dart';

/// Severity of a [PackageProblem].
enum PackageProblemLevel { error, warning }

/// One diagnostic about a plugin package.
class PackageProblem {
  const PackageProblem(this.level, this.file, this.field, this.message);

  final PackageProblemLevel level;

  /// Package relative path the problem belongs to, empty when it is global.
  final String file;

  /// Field path inside that file, for example exports["./icon"].
  final String field;

  final String message;

  bool get isError => level == PackageProblemLevel.error;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'level': level.name,
        if (file.isNotEmpty) 'file': file,
        if (field.isNotEmpty) 'field': field,
        'message': message,
      };
}

const Map<String, (String, PackageProblemLevel)> _codecWarningRules =
    <String, (String, PackageProblemLevel)>{
  'icon exceeds 256 KiB: ': ('package.json icon', PackageProblemLevel.error),
  'icon file is missing: ': ('package.json icon', PackageProblemLevel.error),
  'unsupported icon format: ': ('package.json icon', PackageProblemLevel.error),
  'ignored unsafe icon path: ': ('package.json icon', PackageProblemLevel.error),
  'ignored unsafe package path: ': (
    'package.json files[]',
    PackageProblemLevel.error,
  ),
  'declared file is missing: ': (
    'package.json files[]',
    PackageProblemLevel.error,
  ),
  'files entry is not a package path': (
    'package.json files[]',
    PackageProblemLevel.error,
  ),
  'files entry escapes the package': (
    'package.json files[]',
    PackageProblemLevel.error,
  ),
  'declared detail document is missing: ': (
    'locale meta.detail',
    PackageProblemLevel.error,
  ),
  'detail document exceeds 1 MiB: ': (
    'locale meta.detail',
    PackageProblemLevel.error,
  ),
  'detail document must end in .md or .markdown': (
    'locale meta.detail',
    PackageProblemLevel.error,
  ),
  'detail path escapes the package root': (
    'locale meta.detail',
    PackageProblemLevel.error,
  ),
  'detail path must use / separators': (
    'locale meta.detail',
    PackageProblemLevel.error,
  ),
  'detail path must stay inside the package': (
    'locale meta.detail',
    PackageProblemLevel.error,
  ),
  'detail path is empty': ('locale meta.detail', PackageProblemLevel.error),
  'detail image is missing: ': ('detail image', PackageProblemLevel.error),
  'detail image is not packaged: ': ('detail image', PackageProblemLevel.error),
  'detail image escapes the package: ': (
    'detail image',
    PackageProblemLevel.error,
  ),
  'detail image exceeds 5 MiB: ': ('detail image', PackageProblemLevel.error),
  'unsupported detail image format: ': (
    'detail image',
    PackageProblemLevel.error,
  ),
  'unreadable locale file: ': ('locale', PackageProblemLevel.error),
  'unreadable plugin manifest: ': ('plugin.json', PackageProblemLevel.error),
  'unreadable package manifest: ': ('package.json', PackageProblemLevel.error),
  'ignored symlink escaping the package: ': ('files', PackageProblemLevel.error),
  'symlink target is missing: ': ('files', PackageProblemLevel.error),
  'bundle patch is missing: ': (
    'package.json dsh.bundle.patch',
    PackageProblemLevel.warning,
  ),
};

final RegExp _packageNamePattern =
    RegExp(r'^(@[a-z0-9][a-z0-9._-]*/)?[a-z0-9][a-z0-9._-]*$');
final RegExp _semverPattern = RegExp(r'^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$');
final RegExp _languagePattern = RegExp(r'^[a-z]{2,3}(-[a-z0-9]{2,8})*$');
final RegExp _toolNamePattern = RegExp(r'^[a-z][a-z0-9_]*$');
final RegExp _luaIdentifierPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _detailImagePattern = RegExp(r'!\[([^\]]*)\]\(([^)\s]+)\)');
final RegExp _drivePattern = RegExp(r'^[A-Za-z]:[\\/]');
final RegExp _urlPattern = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://');

/// Validates a package given as tool arguments: either {"files": {...}} or the
/// file map itself. Returns ok, counts, files and problems.
Map<String, dynamic> validatePluginPackage(Map<String, dynamic> arguments) {
  final collected = _collect(arguments['files'] ?? arguments);
  final List<String> paths = collected.files.keys.toList()..sort();
  return <String, dynamic>{
    'ok': collected.problems.ok,
    'files': paths,
    'counts': collected.counts,
    'problems': collected.problemJson,
  };
}

/// Validates a package and reports whether clab could load it: the resolved
/// entry, the declared tools and slots and the static script checks.
///
/// Nothing is executed; the report only reads the package.
Map<String, dynamic> loadPluginPackage(Map<String, dynamic> arguments) {
  final collected = _collect(arguments['files'] ?? arguments);
  final problems = collected.problems;
  final files = collected.files;
  final packageJson = collected.packageJson;
  final pluginJson = collected.pluginJson ?? const <String, dynamic>{};

  final Object? rawExports = packageJson['exports'];
  final String? exportedMain =
      rawExports is Map ? _exportPath(rawExports['.']) : null;
  String? entryPath;
  String entrySource = '';
  void consider(String label, String? value) {
    if (entryPath != null || value == null) return;
    entryPath = value;
    entrySource = label;
  }

  consider('plugin.json entry', _text(pluginJson['entry']));
  consider('package.json exports["."]', exportedMain);
  consider('package.json main', _text(packageJson['main']));
  consider('package.json module', _text(packageJson['module']));

  final String? declared = entryPath;
  final Map<String, dynamic> entry = <String, dynamic>{};
  if (declared == null) {
    entry['kind'] = 'declarative';
    entry['note'] = 'No runtime entry is declared: this package ships only '
        'locale, icon and docs, which is what a display-only plugin needs.';
  } else {
    final clean = _packagePath(declared);
    entry['source'] = entrySource;
    if (clean == null) {
      entry['path'] = declared;
      problems.error(declared, entrySource,
          'the declared entry "$declared" must stay inside the package');
    } else {
      entry['path'] = clean;
      final bytes = files[clean];
      if (bytes == null) {
        problems.error(
          clean,
          entrySource,
          'the declared entry "$clean" is not in the package: ship it or drop the declaration',
        );
      } else {
        final kind = _entryKind(clean);
        final source = utf8.decode(bytes, allowMalformed: true);
        entry['kind'] = kind;
        if (source.trim().isEmpty) {
          problems.error(clean, entrySource, 'the entry "$clean" is empty');
        } else if (kind == 'lua') {
          _checkLuaEntry(clean, source, pluginJson, problems);
        } else if (kind == 'javascript') {
          _checkJsEntry(clean, source, problems);
        } else {
          problems.error(
            clean,
            entrySource,
            'clab cannot load "$clean": a clab package runs main.lua or declares no runtime entry at all',
          );
        }
      }
    }
  }

  final manifest = collected.bundle?.manifest;
  final List<String> languages;
  if (manifest == null) {
    languages = <String>[];
  } else {
    languages = manifest.locales.keys.toList()..sort();
  }
  final String? readme = manifest?.readme;

  return <String, dynamic>{
    'ok': problems.ok,
    'entry': entry,
    'manifest': <String, dynamic>{
      'id': manifest?.id,
      'name': manifest?.name,
      'version': manifest?.version,
      'entry_of_record': manifest?.entry,
      'tools': <String>[
        for (final tool in manifest?.tools ?? const <PluginTool>[]) tool.name,
      ],
      'slots': <String>[
        for (final slot in manifest?.slots ?? const <PluginSlot>[]) slot.id,
      ],
      'locales': languages,
      'icon': manifest == null ? 'none' : manifest.iconData.kind.name,
      'readme': readme != null && readme.trim().isNotEmpty,
    },
    'counts': collected.counts,
    'problems': collected.problemJson,
  };
}

/// Generates a package that passes [validatePluginPackage]: package.json,
/// plugin.json, locale files, icon.svg, docs and README.md, plus index.js and
/// main.lua when a tool is requested.
Map<String, String> buildPluginScaffold(Map<String, dynamic> arguments) {
  final String id = _pluginId(_text(arguments['id']) ?? 'demo.plugin');
  final String name = _text(arguments['name']) ?? _titleFromId(id);
  final String description =
      _text(arguments['description']) ?? 'A clab plugin package for $name.';
  final List<String> languages = _languages(arguments['languages']);
  final bool withTool = _flag(arguments['with_tool'] ?? arguments['with_script']);
  final String slug = id.replaceAll(RegExp(r'[^a-z0-9._-]'), '-');
  const String toolName = 'echo';

  final Map<String, String> files = <String, String>{};
  files['package.json'] = _jsonText(<String, dynamic>{
    'name': '@local/$slug',
    'version': '1.0.0',
    'private': true,
    'type': 'module',
    'description': description,
    'exports': <String, dynamic>{
      if (withTool) '.': './index.js',
      './locale/*.json': './locale/*.json',
      './icon': './icon.svg',
    },
    'files': <String>[
      'plugin.json',
      if (withTool) ...<String>['index.js', 'main.lua'],
      'locale/*.json',
      'docs',
      'icon.svg',
      'README.md',
    ],
  });

  files['plugin.json'] = _jsonText(<String, dynamic>{
    'id': id,
    'name': name,
    'version': '1.0.0',
    'description': description,
    if (withTool) 'entry': 'main.lua',
    if (withTool)
      'tools': <dynamic>[
        <String, dynamic>{
          'name': toolName,
          'description': '$name: $description',
          'parameters': <String, dynamic>{
            'type': 'object',
            'properties': <String, dynamic>{
              'text': <String, dynamic>{
                'type': 'string',
                'description': 'Text to send back.',
              },
            },
            'required': <String>['text'],
          },
          'handler': toolName,
        },
      ],
    'slots': <dynamic>[
      <String, dynamic>{
        'id': 'conversation.composer.dock',
        'text': withTool ? '"$name"' : name,
        'icon': 'puzzle',
      },
    ],
    if (withTool)
      'settings': <dynamic>[
        <String, dynamic>{
          'key': 'greeting',
          'label': 'Greeting',
          'type': 'text',
          'default': 'Hello',
          'hint': 'Prefix of the echo reply, read by the script as clab.settings.greeting.',
        },
      ],
  });

  for (final lang in languages) {
    final detail = PluginBundleCodec.detailPath(lang);
    files['locale/$lang.json'] = _jsonText(<String, dynamic>{
      'meta': <String, dynamic>{
        'title': name,
        'description': description,
        'detail': detail,
      },
    });
    files[detail] = _detailDoc(lang: lang, name: name, description: description);
  }

  files['icon.svg'] = _iconSvg;
  files['docs/preview.svg'] = _previewSvg;
  files['README.md'] =
      _readme(name: name, description: description, withTool: withTool);
  if (withTool) {
    files['index.js'] = _jsEntry(slug: slug, name: name);
    files['main.lua'] = _luaEntry(name: name, tool: toolName);
  }
  return files;
}

class _Problems {
  final List<PackageProblem> _items = <PackageProblem>[];
  final Set<String> _seen = <String>{};

  void add(PackageProblem problem) {
    final key = '${problem.level.name}:${problem.message}';
    if (!_seen.add(key)) return;
    _items.add(problem);
  }

  void error(String file, String field, String message) =>
      add(PackageProblem(PackageProblemLevel.error, file, field, message));

  void warning(String file, String field, String message) =>
      add(PackageProblem(PackageProblemLevel.warning, file, field, message));

  bool get ok => !_items.any((problem) => problem.isError);

  List<Map<String, dynamic>> get json =>
      <Map<String, dynamic>>[for (final problem in _items) problem.toJson()];
}

class _Collected {
  _Collected({
    required this.files,
    required this.problems,
    this.bundle,
    this.packageJson = const <String, dynamic>{},
    this.pluginJson,
  });

  final Map<String, Uint8List> files;
  final _Problems problems;
  final PluginBundle? bundle;
  final Map<String, dynamic> packageJson;
  final Map<String, dynamic>? pluginJson;

  Map<String, dynamic> get counts {
    final int errors =
        problems._items.where((problem) => problem.isError).length;
    return <String, dynamic>{
      'errors': errors,
      'warnings': problems._items.length - errors,
    };
  }

  List<Map<String, dynamic>> get problemJson => problems.json;
}

_Collected _collect(Object? rawFiles) {
  final problems = _Problems();
  final files = _readFiles(rawFiles, problems);
  if (files == null) {
    return _Collected(files: const <String, Uint8List>{}, problems: problems);
  }
  final packageJson =
      _readManifest(
        files,
        PluginBundleCodec.packageFileName,
        problems,
        required: true,
      ) ??
      const <String, dynamic>{};
  final pluginJson =
      _readManifest(files, PluginBundleCodec.manifestFileName, problems);

  PluginBundle? bundle;
  if (files.isNotEmpty) {
    try {
      bundle = PluginBundleCodec.decodeZip(_encodeZip(files));
    } catch (error) {
      problems.error('', 'package', 'the package could not be decoded: $error');
    }
  }
  if (bundle == null) {
    problems.error(
      'package.json',
      'package',
      'the file map holds no readable package: ship package.json and plugin.json at the package root',
    );
    return _Collected(
      files: files,
      problems: problems,
      packageJson: packageJson,
      pluginJson: pluginJson,
    );
  }

  _checkDetails(bundle, problems);
  _applyCodecWarnings(bundle, problems);
  _checkPackageJson(packageJson, files, problems);
  _checkLocales(bundle, problems);
  _checkTools(pluginJson, problems);
  _checkSlots(pluginJson, problems);
  _checkSettings(pluginJson, problems);
  return _Collected(
    files: files,
    problems: problems,
    bundle: bundle,
    packageJson: packageJson,
    pluginJson: pluginJson,
  );
}

Map<String, Uint8List>? _readFiles(Object? raw, _Problems problems) {
  Object? value = raw;
  if (value is String) {
    try {
      value = jsonDecode(value);
    } on FormatException catch (error) {
      problems.error(
        '',
        'files',
        'the file map is not valid JSON: ${error.message}',
      );
      return null;
    }
  }
  if (value is! Map || value.isEmpty) {
    problems.error(
      '',
      'files',
      'pass the package as a file map, {"files": {"package.json": "<json>", '
          '"locale/en.json": "<json>", "icon.svg": "<svg>"}}, exactly the shape '
          'plugin_scaffold returns',
    );
    return null;
  }
  final files = <String, Uint8List>{};
  for (final entry in value.entries) {
    final name = (entry.key ?? '').toString().trim();
    if (name.isEmpty) {
      problems.error('', 'files', 'the file map holds an entry with an empty path');
      continue;
    }
    final clean = _packagePath(name);
    if (clean == null) {
      problems.error(
        name,
        'files',
        'the path "$name" must stay inside the package: use a relative path such as "docs/DETAIL.md"',
      );
      continue;
    }
    final bytes = _contentBytes(entry.value, clean, problems);
    if (bytes == null) continue;
    files[clean] = bytes;
  }
  return files;
}

Uint8List? _contentBytes(Object? content, String name, _Problems problems) {
  if (content is String) return Uint8List.fromList(utf8.encode(content));
  if (content is List) {
    final ints = <int>[];
    for (final item in content) {
      if (item is! int) {
        problems.error(
          name,
          'files',
          'the byte list of $name holds a non-integer value',
        );
        return null;
      }
      ints.add(item);
    }
    return Uint8List.fromList(ints);
  }
  if (content is Map) {
    final encoded = content['base64'];
    if (encoded is String) {
      try {
        return base64Decode(encoded.replaceAll(RegExp(r'\s'), ''));
      } on FormatException {
        problems.error(
          name,
          'files',
          'the base64 content of $name is not valid base64',
        );
        return null;
      }
    }
  }
  problems.error(
    name,
    'files',
    'the content of $name must be a string, a byte list or {"base64": "..."}',
  );
  return null;
}

Uint8List _encodeZip(Map<String, Uint8List> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Map<String, dynamic>? _readManifest(
  Map<String, Uint8List> files,
  String name,
  _Problems problems, {
  bool required = false,
}) {
  final bytes = files[name];
  if (bytes == null) {
    if (required) {
      problems.error(
        name,
        name,
        'the package needs $name at its root: {"name": "@local/my-plugin", '
            '"version": "1.0.0", "exports": {"./locale/*.json": "./locale/*.json", '
            '"./icon": "./icon.svg"}, "files": [...]}',
      );
    }
    return null;
  }
  try {
    final decoded = jsonDecode(utf8.decode(bytes, allowMalformed: true));
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
    problems.error(name, name, '$name must hold a JSON object');
  } on FormatException catch (error) {
    problems.error(name, name, '$name is not valid JSON: ${error.message}');
  }
  return null;
}

void _applyCodecWarnings(PluginBundle bundle, _Problems problems) {
  for (final warning in bundle.manifest.warnings) {
    problems.add(_codecProblem(warning));
  }
}

PackageProblem _codecProblem(String warning) {
  for (final entry in _codecWarningRules.entries) {
    if (!warning.startsWith(entry.key)) continue;
    final (String field, PackageProblemLevel level) = entry.value;
    final tail = entry.key.endsWith(': ')
        ? warning.substring(entry.key.length).split(' -> ').first.trim()
        : '';
    return PackageProblem(level, tail, field, warning);
  }
  return PackageProblem(PackageProblemLevel.error, '', 'package', warning);
}

void _checkDetails(PluginBundle bundle, _Problems problems) {
  for (final entry in bundle.manifest.details.entries) {
    final String lang = entry.key;
    final detail = entry.value;
    final String path =
        detail.path.isEmpty ? PluginBundleCodec.detailPath(lang) : detail.path;
    final String field = 'locale/$lang.json meta.detail';
    if (detail.error.isNotEmpty) {
      problems.error(path, field, detail.error);
      continue;
    }
    if (detail.body.trim().isEmpty) {
      problems.warning(path, field, 'the detail document $path is empty');
      continue;
    }
    final images = _imageRefs(detail.body);
    if (images.length > 1) {
      problems.error(
        path,
        field,
        'a detail document shows exactly one feature image, but $path holds '
            '${images.length}: keep one line and move the rest into prose',
      );
    } else if (images.length == 1 && images.first.alt.trim().isEmpty) {
      problems.warning(
        path,
        field,
        'the feature image of $path has no alternative text: write '
            '![what it shows](preview.svg)',
      );
    }
  }
}

List<({String alt, String source})> _imageRefs(String body) =>
    <({String alt, String source})>[
      for (final match in _detailImagePattern.allMatches(body))
        (alt: match.group(1) ?? '', source: match.group(2) ?? ''),
    ];

void _checkPackageJson(
  Map<String, dynamic> packageJson,
  Map<String, Uint8List> files,
  _Problems problems,
) {
  if (packageJson.isEmpty) return;
  final String? name = _text(packageJson['name']);
  if (name == null) {
    problems.error(
      'package.json',
      'name',
      'package.json needs "name": a lowercase npm name such as "@local/my-plugin"',
    );
  } else if (!_packageNamePattern.hasMatch(name)) {
    problems.error(
      'package.json',
      'name',
      '"$name" is not a legal package name: lowercase letters, digits, ".", "_" '
          'and "-", optionally behind an "@scope/"',
    );
  }
  final String? version = _text(packageJson['version']);
  if (version == null) {
    problems.error(
      'package.json',
      'version',
      'package.json needs "version": a semver string such as "1.0.0"',
    );
  } else if (!_semverPattern.hasMatch(version)) {
    problems.warning(
      'package.json',
      'version',
      '"$version" is not a semver version; write "1.0.0"',
    );
  }

  final Object? rawExports = packageJson['exports'];
  final Map<dynamic, dynamic>? exports = rawExports is Map ? rawExports : null;
  if (exports == null) {
    problems.error(
      'package.json',
      'exports',
      'package.json needs an "exports" object: {"./locale/*.json": '
          '"./locale/*.json", "./icon": "./icon.svg"}; a single string is not read by clab',
    );
  } else {
    for (final entry in exports.entries) {
      final String key = entry.key.toString();
      final String? target = _exportPath(entry.value);
      if (target == null) {
        problems.error(
          'package.json',
          'exports["$key"]',
          'exports["$key"] must point at a file inside the package',
        );
        continue;
      }
      if (_packagePath(target) == null) {
        problems.error(
          'package.json',
          'exports["$key"]',
          'exports["$key"] = "$target" leaves the package: use a path relative '
              'to the package root',
        );
      }
    }
  }

  final String? iconExport =
      exports == null ? null : _exportPath(exports['./icon']);
  if (iconExport == null && _text(packageJson['icon']) == null) {
    problems.warning(
      'package.json',
      'exports["./icon"]',
      'declare the icon as exports["./icon"] = "./icon.svg" or as a top-level '
          '"icon" path; clab falls back to icon.svg only when neither is declared',
    );
  }
  if (exports != null &&
      _exportPath(exports['./locale/*.json']) == null &&
      _hasLocaleFiles(files)) {
    problems.warning(
      'package.json',
      'exports["./locale/*.json"]',
      'declare exports["./locale/*.json"] = "./locale/*.json" so the Host finds '
          'the language files; clab falls back to the locale directory',
    );
  }
  final String? mainExport = exports == null ? null : _exportPath(exports['.']);
  if (mainExport != null) {
    final clean = _packagePath(mainExport);
    if (clean != null && !files.containsKey(clean)) {
      problems.error(
        clean,
        'package.json exports["."]',
        'the package entry "$clean" is missing: ship it or drop exports["."]',
      );
    }
  }

  final Object? rawFiles = packageJson['files'];
  if (rawFiles is! List) {
    problems.error(
      'package.json',
      'files',
      'package.json needs "files": the paths that go into the package, for '
          'example ["plugin.json", "main.lua", "locale/*.json", "docs", "icon.svg", "README.md"]',
    );
    return;
  }
  final declared = <String>[
    for (final entry in rawFiles)
      if (entry is String && entry.trim().isNotEmpty) entry.trim(),
  ];
  if (declared.isEmpty) {
    problems.warning(
      'package.json',
      'files',
      '"files" is empty: the package would ship almost nothing, list its paths',
    );
  }
  final List<String> paths = files.keys.toList()..sort();
  for (final path in paths) {
    if (path == 'package.json') continue;
    if (declared.any((entry) => _covers(entry, path))) continue;
    problems.warning(
      path,
      'package.json files[]',
      '"$path" is not covered by package.json files[]: add the file or its '
          'directory or it will not be packed',
    );
  }
}

bool _hasLocaleFiles(Map<String, Uint8List> files) {
  for (final path in files.keys) {
    if (p.posix.dirname(path) != 'locale') continue;
    if (p.posix.extension(path).toLowerCase() != '.json') continue;
    return true;
  }
  return false;
}

void _checkLocales(PluginBundle bundle, _Problems problems) {
  final locales = bundle.manifest.locales;
  if (locales.isEmpty) {
    problems.warning(
      'locale/',
      'meta.title',
      'no locale/<lang>.json: clab shows the package name and description '
          'instead of a localised title',
    );
    return;
  }
  final List<String> languages = locales.keys.toList()..sort();
  for (final lang in languages) {
    final locale = locales[lang]!;
    final String file = 'locale/$lang.json';
    if (locale.title.trim().isEmpty) {
      problems.warning(
        file,
        'meta.title',
        'meta.title is empty: clab shows the package name instead',
      );
    }
    if (locale.description.trim().isEmpty) {
      problems.warning(
        file,
        'meta.description',
        'meta.description is empty: one sentence on what the plugin changes',
      );
    }
  }
  final bool declaresDetail =
      locales.values.any((locale) => locale.detail.trim().isNotEmpty);
  if (!declaresDetail) {
    final String readme = bundle.manifest.readme;
    if (readme.trim().isEmpty) {
      problems.warning(
        'locale/en.json',
        'meta.detail',
        'no locale declares meta.detail and the package has no README.md: the '
            'detail page stays empty',
      );
    } else {
      problems.warning(
        'README.md',
        'meta.detail',
        'no locale declares meta.detail: the detail page falls back to README.md',
      );
    }
  }
  if (!locales.containsKey('en')) {
    problems.warning(
      'locale/en.json',
      'meta.title',
      'ship locale/en.json: it is the last link of the language chain for every user',
    );
  }
}

void _checkTools(Map<String, dynamic>? pluginJson, _Problems problems) {
  if (pluginJson == null) return;
  final raw = pluginJson['tools'];
  if (raw == null) return;
  if (raw is! List) {
    problems.error(
      'plugin.json',
      'tools',
      'tools must be a list of {name, description, parameters, handler} objects',
    );
    return;
  }
  final seen = <String>{};
  for (var index = 0; index < raw.length; index++) {
    final field = 'tools[$index]';
    final item = raw[index];
    if (item is! Map) {
      problems.error('plugin.json', field, 'a tool declaration must be an object');
      continue;
    }
    final map = item.map((key, value) => MapEntry(key.toString(), value));
    final String? name = _text(map['name']);
    if (name == null) {
      problems.error(
        'plugin.json',
        '$field.name',
        'a tool needs a non-empty name; clab exposes it as <plugin-id>_<name>',
      );
      continue;
    }
    if (!_toolNamePattern.hasMatch(name)) {
      problems.error(
        'plugin.json',
        '$field.name',
        'tool name "$name" is not legal: use ^[a-z][a-z0-9_]*\$, it doubles as '
            'the Lua function name',
      );
    }
    if (!seen.add(name)) {
      problems.error('plugin.json', '$field.name', 'duplicate tool name "$name"');
    }
    final String? handler = _text(map['handler']);
    if (handler != null && !_luaIdentifierPattern.hasMatch(handler)) {
      problems.error(
        'plugin.json',
        '$field.handler',
        'handler "$handler" is not a Lua identifier: clab calls the global '
            'function of that name',
      );
    }
    final Object? parameters = map['parameters'];
    if (parameters != null && parameters is! Map) {
      problems.warning(
        'plugin.json',
        '$field.parameters',
        'parameters should be a JSON schema object so the model knows the arguments',
      );
    }
  }
}

void _checkSlots(Map<String, dynamic>? pluginJson, _Problems problems) {
  if (pluginJson == null) return;
  final raw = pluginJson['slots'];
  if (raw == null) return;
  final String known = PluginSlot.known.join(', ');
  if (raw is! List) {
    problems.error(
      'plugin.json',
      'slots',
      'slots must be a list of {id, text, icon} objects',
    );
    return;
  }
  for (var index = 0; index < raw.length; index++) {
    final field = 'slots[$index]';
    final item = raw[index];
    if (item is! Map) {
      problems.error('plugin.json', field, 'a slot declaration must be an object');
      continue;
    }
    final map = item.map((key, value) => MapEntry(key.toString(), value));
    final String? id = _text(map['id']);
    if (id == null) {
      problems.error(
        'plugin.json',
        '$field.id',
        'a slot needs an id: one of $known',
      );
      continue;
    }
    if (!PluginSlot.known.contains(id)) {
      problems.error(
        'plugin.json',
        '$field.id',
        'slot id "$id" is not rendered anywhere: use one of $known',
      );
    }
  }
}

void _checkSettings(Map<String, dynamic>? pluginJson, _Problems problems) {
  if (pluginJson == null) return;
  final raw = pluginJson['settings'];
  if (raw == null) return;
  if (raw is! List) {
    problems.error(
      'plugin.json',
      'settings',
      'settings must be a list of {key, label, type, default, options, min, max, hint} objects',
    );
    return;
  }
  const types = <String>{
    'text',
    'textarea',
    'toggle',
    'select',
    'number',
    'slider',
  };
  final String typeList = types.join(', ');
  final seen = <String>{};
  for (var index = 0; index < raw.length; index++) {
    final field = 'settings[$index]';
    final item = raw[index];
    if (item is! Map) {
      problems.error('plugin.json', field, 'a setting must be an object');
      continue;
    }
    final map = item.map((key, value) => MapEntry(key.toString(), value));
    final String? key = _text(map['key']);
    if (key == null) {
      problems.error(
        'plugin.json',
        '$field.key',
        'a setting needs a non-empty key: the script reads it as clab.settings.<key>',
      );
      continue;
    }
    if (!seen.add(key)) {
      problems.error('plugin.json', '$field.key', 'duplicate setting key "$key"');
    }
    final String type = _text(map['type']) ?? 'text';
    if (!types.contains(type)) {
      problems.error(
        'plugin.json',
        '$field.type',
        'unknown setting type "$type": use $typeList',
      );
    }
    if (type == 'select') {
      final options = map['options'];
      if (options is! List || options.isEmpty) {
        problems.error(
          'plugin.json',
          '$field.options',
          'a select setting needs a non-empty options list',
        );
      }
    }
    if (_text(map['label']) == null) {
      problems.warning(
        'plugin.json',
        '$field.label',
        'a setting without a label is hard to read in the settings page',
      );
    }
  }
}

String _entryKind(String path) {
  final extension = p.posix.extension(path).toLowerCase();
  if (extension == '.lua') return 'lua';
  if (extension == '.js' || extension == '.mjs' || extension == '.cjs') {
    return 'javascript';
  }
  return 'unknown';
}

void _checkLuaEntry(
  String path,
  String script,
  Map<String, dynamic> pluginJson,
  _Problems problems,
) {
  final raw = pluginJson['tools'];
  var declared = 0;
  if (raw is List) {
    for (var index = 0; index < raw.length; index++) {
      final item = raw[index];
      if (item is! Map) continue;
      final String? name = _text(item['name']);
      if (name == null) continue;
      final String handler = _text(item['handler']) ?? name;
      declared++;
      if (!_definesLuaFunction(script, handler)) {
        problems.error(
          path,
          'tools[$index].handler',
          'the Lua entry does not define function "$handler" for tool "$name": '
              'clab calls the global Lua function of that name with one argument, '
              'the JSON string of the tool arguments',
        );
      }
    }
  }
  if (declared == 0) {
    final slots = pluginJson['slots'];
    final bool hasSlots = slots is List && slots.isNotEmpty;
    if (!hasSlots) {
      problems.warning(
        path,
        'entry',
        'the Lua entry is never called: the manifest declares neither tools nor slots',
      );
    }
  }
}

bool _definesLuaFunction(String script, String name) {
  final String escaped = RegExp.escape(name);
  return RegExp(r'function\s+' + escaped + r'\s*\(').hasMatch(script) ||
      RegExp(escaped + r'\s*=\s*function').hasMatch(script);
}

void _checkJsEntry(String path, String source, _Problems problems) {
  final bool applies =
      RegExp(r'export\s+(async\s+)?function\s+apply').hasMatch(source) ||
          RegExp(r'export\s+(const|let|var)\s+apply\s*=').hasMatch(source);
  final bool defaults = RegExp(r'export\s+default').hasMatch(source);
  if (!applies && !defaults) {
    problems.warning(
      path,
      '.js entry',
      'the JavaScript entry exports neither apply nor a default export, so a DSH '
          'Host would load nothing from it',
    );
  }
  problems.warning(
    path,
    '.js entry',
    'clab never executes JavaScript: tools run from the Lua entry, this file '
        'only matters inside a DSH Host',
  );
}

String? _exportPath(Object? value) {
  final direct = _text(value);
  if (direct != null) return direct;
  if (value is List) {
    for (final entry in value) {
      final resolved = _exportPath(entry);
      if (resolved != null) return resolved;
    }
    return null;
  }
  if (value is Map) {
    for (final key in const <String>['default', 'import', 'require', 'node']) {
      final resolved = _exportPath(value[key]);
      if (resolved != null) return resolved;
    }
    for (final entry in value.values) {
      final resolved = _exportPath(entry);
      if (resolved != null) return resolved;
    }
  }
  return null;
}

String? _packagePath(String raw) {
  var value = raw.trim().replaceAll('\\', '/');
  if (value.isEmpty) return null;
  if (value.startsWith('/')) return null;
  if (_drivePattern.hasMatch(value)) return null;
  if (_urlPattern.hasMatch(value)) return null;
  while (value.startsWith('./')) {
    value = value.substring(2);
  }
  if (value.split('/').contains('..')) return null;
  final clean = p.posix.normalize(value);
  if (clean == '.' || clean == '..' || clean.startsWith('../')) return null;
  return clean;
}

bool _covers(String entry, String path) {
  final String? target = _packagePath(entry);
  if (target == null) return false;
  if (!entry.contains('*') && !entry.contains('?')) {
    return path == target || path.startsWith('$target/');
  }
  return RegExp(_globPattern(target)).hasMatch(path);
}

String _globPattern(String pattern) {
  final buffer = StringBuffer('^');
  for (final rune in pattern.runes) {
    final char = String.fromCharCode(rune);
    if (char == '*') {
      buffer.write('[^/]*');
    } else if (char == '?') {
      buffer.write('[^/]');
    } else {
      buffer.write(RegExp.escape(char));
    }
  }
  buffer.write(r'$');
  return buffer.toString();
}

String? _text(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

bool _flag(Object? raw) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    final value = raw.trim().toLowerCase();
    return value == 'true' || value == '1' || value == 'yes';
  }
  return false;
}

List<String> _languages(Object? raw) {
  final values = <String>[];
  void add(String value) {
    final tag = value.trim().toLowerCase().replaceAll('_', '-');
    if (tag.isEmpty) return;
    if (!_languagePattern.hasMatch(tag)) return;
    if (!values.contains(tag)) values.add(tag);
  }

  if (raw is List) {
    for (final entry in raw) {
      add(entry.toString());
    }
  } else if (raw is String) {
    for (final entry in raw.split(RegExp(r'[,\s]+'))) {
      add(entry);
    }
  }
  if (values.isEmpty) values.addAll(const <String>['en', 'zh']);
  if (!values.contains('en')) values.insert(0, 'en');
  return values;
}

String _pluginId(String raw) {
  var value = raw.trim().toLowerCase();
  if (value.startsWith('@')) value = value.substring(1);
  value = value.replaceAll('/', '.').replaceAll(RegExp(r'[^a-z0-9._-]'), '-');
  while (value.isNotEmpty && !RegExp(r'[a-z0-9]').hasMatch(value[0])) {
    value = value.substring(1);
  }
  if (value.isEmpty) return 'local.plugin';
  return value;
}

String _titleFromId(String id) {
  final parts = id.split('.').where((part) => part.trim().isNotEmpty).toList();
  final String segment = parts.isEmpty ? id : parts.last;
  final source = segment.replaceAll(RegExp(r'[-_]'), ' ').trim();
  if (source.isEmpty) return 'New plugin';
  return source[0].toUpperCase() + source.substring(1);
}

String _jsonText(Object? value) {
  final text = const JsonEncoder.withIndent('  ').convert(value);
  return '$text\n';
}

String _detailDoc({
  required String lang,
  required String name,
  required String description,
}) {
  final bool zh = lang.startsWith('zh');
  final String alt = zh ? '$name 在输入区的样子' : '$name in the composer';
  final String solve = zh ? '它解决什么' : 'What it solves';
  final String body = zh
      ? '- 在输入区下方留一个入口，点开就是 $name。\n- 关掉插件后入口立刻消失，不留下状态。'
      : '- Leaves an entry under the composer that opens $name.\n- Switching the plugin off removes the entry and leaves no state behind.';
  final String usage = zh ? '怎么用' : 'How to use it';
  final String steps = zh
      ? '1. 在「设置 - 插件」里导入这个包。\n2. 打开插件，回到对话页看输入区下方。'
      : '1. Import the package in Settings - Plugins.\n2. Enable it and look under the composer.';
  final String notes = zh ? '说明' : 'Notes';
  final String note = zh
      ? '详情文档只放一行图片；换自己的截图时放在 docs/ 下，保持 5 MiB 以内。'
      : 'A detail document carries exactly one image line; ship your own screenshot under docs/ and keep it under 5 MiB.';
  return <String>[
    '# $name',
    '',
    description,
    '',
    '## $solve',
    '',
    body,
    '',
    '![$alt](preview.svg)',
    '',
    '## $usage',
    '',
    steps,
    '',
    '## $notes',
    '',
    note,
    '',
  ].join('\n');
}

String _readme({
  required String name,
  required String description,
  required bool withTool,
}) {
  return <String>[
    '# $name',
    '',
    description,
    '',
    '## Package layout',
    '',
    '- package.json: name, version, exports and the packed files.',
    '- plugin.json: the clab manifest (id, entry, tools, slots, settings).',
    '- locale/<lang>.json: meta.title, meta.description, meta.detail.',
    '- icon.svg: 24x24 icon, under 256 KiB.',
    '- docs/DETAIL.md: the detail page, exactly one feature image.',
    if (withTool)
      '- index.js: the @clab/node-host entry (prompt fragments, slot rows, tools).',
    if (withTool) '- main.lua: the Lua entry clab runs for tool calls.',
    '',
    '## Usage',
    '',
    '1. Import the package in Settings - Plugins.',
    '2. Enable it, then check the entry under the composer.',
    if (withTool)
      '3. Install the workspace Node runtime (Workspace - Environment) and enable the @clab/node-host server under MCP, so index.js actually runs.',
    '',
  ].join('\n');
}

String _jsEntry({required String slug, required String name}) {
  return <String>[
    '/**',
    ' * @clab/node-host entry for $name.',
    ' *',
    ' * The host imports this module once, calls apply(ctx, config) and keeps',
    ' * everything it registers until shutdown.',
    ' */',
    "export const name = '$slug';",
    '',
    'export function apply(ctx, config = {}) {',
    '  // Always-on system prompt fragment.',
    "  ctx.prompt.append('$name is ready.');",
    '',
    '  // Per-request fragment: return null or [] to contribute nothing.',
    '  ctx.prompt.register((request) =>',
    "    request.userText.includes('hello') ? '$name greets back.' : null,",
    '  );',
    '',
    '  // A row under the composer input.',
    "  ctx.slot.register('conversation.composer.dock', {",
    "    text: '$name',",
    '    order: 10,',
    '  });',
    '',
    '  // Tools appear in the assistant tool list as plugin_<id>_echo.',
    '  ctx.tool(',
    "    'echo',",
    '    {',
    "      description: '$name echoes its argument.',",
    "      properties: { text: { type: 'string' } },",
    '    },',
    "    async (args) => ({ echo: (config.greeting || '') + ' ' + (args.text || '') }),",
    '  );',
    '',
    '  // Release whatever this plugin allocated.',
    '  ctx.effect(() => {});',
    '}',
    '',
    'export default apply;',
    '',
  ].join('\n');
}

String _luaEntry({required String name, required String tool}) {
  return <String>[
    '-- $name: the Lua entry clab runs.',
    '--',
    '-- clab calls the global function named by plugin.json tools[].handler with',
    '-- one argument: the JSON string of the tool arguments. The return value is',
    '-- JSON encoded and shown as the tool result.',
    '',
    'local function greeting()',
    '  local settings = clab.settings or {}',
    '  local value = settings.greeting',
    '  if type(value) ~= "string" or value == "" then',
    '    return "Hello"',
    '  end',
    '  return value',
    'end',
    '',
    'function $tool(arguments_json)',
    '  local ok, decoded = pcall(clab.json_decode, arguments_json)',
    '  local text = nil',
    '  if ok and type(decoded) == "table" then',
    '    text = decoded.text',
    '  end',
    '  if type(text) ~= "string" or text == "" then',
    '    return { ok = false, error = "pass a text field" }',
    '  end',
    '  return { ok = true, message = greeting() .. ", " .. text }',
    'end',
    '',
  ].join('\n');
}

const String _iconSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#1F2933" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
  <rect x="3.5" y="3.5" width="17" height="17" rx="4"/>
  <circle cx="12" cy="12" r="3.2"/>
  <path d="M12 3.5v2.2M12 18.3v2.2M3.5 12h2.2M18.3 12h2.2"/>
</svg>
''';

const String _previewSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" width="640" height="300" viewBox="0 0 640 300">
  <rect width="640" height="300" rx="18" fill="#F4F6F8"/>
  <rect x="40" y="40" width="560" height="220" rx="14" fill="#FFFFFF" stroke="#D8DEE4"/>
  <rect x="72" y="80" width="180" height="14" rx="7" fill="#C7D0D8"/>
  <rect x="72" y="112" width="300" height="10" rx="5" fill="#E2E8ED"/>
  <rect x="72" y="136" width="250" height="10" rx="5" fill="#E2E8ED"/>
  <circle cx="500" cy="150" r="48" fill="#E8EEF4"/>
  <circle cx="500" cy="150" r="22" fill="#C7D0D8"/>
  <rect x="72" y="196" width="128" height="34" rx="17" fill="#DCE6EF"/>
</svg>
''';

const String pluginPackageSpec = r'''
clab 插件包规范（DSH 包布局）
=============================

clab 加载的是「包」，不是脚本。一个包就是一个 npm 包目录：clab 读 package.json
的元信息、locale/<lang>.json 的文案、图标和详情文档；plugin.json 里的 tools /
slots / settings 决定它能做什么；声明了 Lua 入口时，工具函数由 clab 的 Lua 沙箱
执行。clab 不执行 JavaScript。

一、目录结构
  my-plugin/
    package.json          包清单：name / version / exports / files / icon
    plugin.json           clab 清单：id / entry / tools / slots / settings
    index.js              JavaScript 入口，只有 DSH Host 会执行
    main.lua              Lua 入口，clab 执行它（工具与槽位）
    locale/en.json        语言包：meta.title / meta.description / meta.detail
    locale/zh.json        其他语言同理，文件名就是语言标签
    icon.svg              24x24 视图框的方形图标，也可以是 png / jpeg / webp
    docs/DETAIL.md        详情文档，恰好一行图片
    docs/preview.svg      详情文档里的特性图，640x300，纯图形
    README.md             包说明，同时是 meta.detail 缺失时的详情回落

二、package.json
  必填
    name                 小写包名，可带 @scope/，例如 "@local/my-plugin"
    version              semver，例如 "1.0.0"
    exports              必须是对象；字符串简写 clab 读不到
    files                进包的路径数组，支持目录与 * 通配
  建议
    private: true
    type: "module"
    description          一句话说明
  读取方式（本规范与校验报错都用这种写法）
    exports["./locale/*.json"] 定位语言包目录
    exports["./icon"]          定位图标，可被顶层 icon 覆盖
    exports["."]               定位入口；键名都要带 "./" 前缀
  图标两种写法（选一个）
    exports: {"./icon": "./icon.svg"}
    "icon": "icon.svg"   顶层 icon 的优先级高于 exports["./icon"]
  语言包导出
    exports: {"./locale/*.json": "./locale/*.json"}
    clab 用这一项定位 locale 目录；没写时退回 locale
  入口导出
    exports: {".": "./index.js"}
    这是 DSH Host 的入口；clab 只检查文件在不在，不执行它
  files[] 方向性
    声明了但缺文件，import 时报 declared file is missing
    有文件但没声明，只提示不会被 npm pack 带走

三、plugin.json（clab 清单）
  id            插件 id，小写字母数字点横线下划线，例如 demo.plugin
  name          没有匹配语言包时的标题
  version       与 package.json 保持一致
  description   一句话：改了什么、什么时候有用
  entry         Lua 入口相对路径；不写等于 main.lua，纯展示插件可以没有
  tools         工具申报，数组，每项 {name, description, parameters, handler}
  slots         槽位申报，数组，每项 {id, text, icon}
  settings      设置项申报，数组，每项 {key, label, type, default, options, min, max, hint}
  permissions   需要用户授权的网络与文件能力
  allowedHosts  允许访问的主机，前导点表示后缀匹配

四、locale/<lang>.json
  {"meta": {"title": "...", "description": "...", "detail": "docs/DETAIL.md"}}
  meta.detail 可省略；省略时回落 README.md
  声明了 detail 但文件缺失、路径逃逸或超过 1 MiB：详情页直接报错，不回落
  语言链：精确标签 -> 下划线/横线变体 -> 基础语言 -> en

五、图标
  格式 SVG / PNG / JPEG / WebP
  上限 256 KiB（262144 字节），超限等于没有图标
  路径必须留在包内，不要 ../、不要绝对路径、不要 URL
  方形容器，viewBox 0 0 24 24，透明背景，深色描边

六、详情文档
  路径用 / 分隔、留在包内、以 .md 或 .markdown 结尾
  大小上限 1 MiB
  恰好一行图片：![alt](preview.svg)，没有图片也可以
  图片相对文档所在目录解析，上限 5 MiB，同样的四种格式
  特性图建议 640x300、viewBox 0 0 640 300
  预览 SVG 不要文字、foreignObject、脚本、事件属性和外部引用
  多语言各有自己的 DETAIL.<lang>.md，纯图形可以共用一张图

七、settings 字段
  key      唯一、非空，脚本里用 clab.settings.<key> 读
  label    设置页显示的名字
  type     text / textarea / toggle / select / number / slider
  default  默认值
  options  select 必须有，字符串数组
  min max  number 与 slider 的区间
  hint     一句话解释

八、tools 与 slots
  tools[].name    ^[a-z][a-z0-9_]*$，插件内唯一；暴露给模型时加上插件前缀
  tools[].handler Lua 全局函数名，不写就用 name；clab 调用它时传一个参数：
                  工具参数对象的 JSON 字符串；返回值 JSON 序列化后作为工具结果
  slots[].id      只能是 conversation.composer.dock / conversation.message.footer / home.banner
  slots[].text    纯文本，或一段在插件脚本里求值的 Lua 表达式
  slots[].icon    图标名，例如 puzzle

九、最小完整示例
  hello/
    package.json
      {
        "name": "@local/hello",
        "version": "1.0.0",
        "private": true,
        "type": "module",
        "exports": {"./locale/*.json": "./locale/*.json", "./icon": "./icon.svg"},
        "files": ["plugin.json", "locale/*.json", "docs", "icon.svg", "README.md"]
      }
    plugin.json
      {"id": "hello", "name": "Hello", "version": "1.0.0",
       "slots": [{"id": "conversation.composer.dock", "text": "Hello"}]}
    locale/en.json
      {"meta": {"title": "Hello", "description": "Says hello under the composer.", "detail": "docs/DETAIL.md"}}
    locale/zh.json
      {"meta": {"title": "问候", "description": "在输入区下方打个招呼。", "detail": "docs/DETAIL.zh.md"}}
    icon.svg           24x24 的 svg
    docs/DETAIL.md     说明加一行 ![Hello under the composer](preview.svg)
    docs/DETAIL.zh.md  中文说明，同样一行图片
    docs/preview.svg   640x300 的纯图形
    README.md
  需要工具时再加声明：plugin.json 的 entry 指向 main.lua，tools 里写 handler，
  两个文件都放进 files[]。

十、工作流
  1 plugin_spec 读规范
  2 plugin_scaffold 拿到整套文件的映射
  3 用文件工具把每个 key 写成一个文件，路径原样
  4 plugin_validate 直到 ok 为 true，problems 里带文件路径与字段路径
  5 plugin_try_load 看入口、tools、slots 能不能被静态加载
  6 在「设置 - 插件」里导入目录或 zip 包

十一、clab 不做的事
  不执行 index.js，不读 node_modules，不运行 cordis patch，不跑 DSH Host
  所以行为必须落在 Lua 入口里；纯展示插件可以完全没有脚本
''';
