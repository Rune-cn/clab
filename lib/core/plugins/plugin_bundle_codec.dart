import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../models/plugin.dart';

/// Reads and writes plugin packages laid out like DeepSeek Harness bundles:
/// package.json (dsh.bundle) or plugin.json, `locale/<lang>.json`, an icon,
/// docs/DETAIL*.md with one preview image, README.md and an entry script.
/// A package may also be a legacy single-file JSON bundle.
class PluginBundleCodec {
  static const String manifestFileName = 'plugin.json';
  static const String packageFileName = 'package.json';
  static const List<String> manifestNames = <String>[
    manifestFileName,
    'manifest.json',
    packageFileName,
  ];

  /// DeepSeek Harness limits: icon 256 KiB, detail document 1 MiB,
  /// detail image 5 MiB.
  static const int iconMaxBytes = 256 * 1024;
  static const int detailMaxBytes = 1024 * 1024;
  static const int detailImageMaxBytes = 5 * 1024 * 1024;

  static final RegExp _localeFilePattern = RegExp(
    r'^([A-Za-z][A-Za-z0-9_-]*)\.json$',
  );
  static final RegExp _detailDocPattern = RegExp(
    r'^detail\.([a-z][a-z0-9_-]*)\.(md|markdown)$',
  );
  static final RegExp _drivePattern = RegExp(r'^[A-Za-z]:[\\/]');
  static final RegExp _urlPattern = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://');

  static bool looksLikeZip(Uint8List bytes) =>
      bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;

  /// Decodes a zip package, a legacy JSON bundle, or a bare manifest JSON.
  static PluginBundle? decodeAny(Uint8List bytes) {
    if (looksLikeZip(bytes)) return decodeZip(bytes);
    final text = utf8.decode(bytes, allowMalformed: true);
    final legacy = PluginBundle.decode(text);
    if (legacy != null) {
      return PluginBundle(
        manifest: migrateManifest(legacy.manifest),
        script: legacy.script,
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }
    final manifest = _manifestFromJson(_asMap(decoded) ?? const {});
    if (manifest == null) return null;
    return PluginBundle(manifest: migrateManifest(manifest), script: '');
  }

  static PluginBundle? decodeZip(Uint8List bytes) {
    final package = _readZipPackage(bytes);
    if (package.files.isEmpty) return null;
    final prefix = _packagePrefix(package.files.keys);
    final warnings = <String>[...package.warnings];
    final files = <String, Uint8List>{};
    package.files.forEach((name, data) {
      if (prefix.isNotEmpty && !name.startsWith(prefix)) return;
      files[name.substring(prefix.length)] = data;
    });
    if (files.isEmpty) return null;

    Uint8List? readRaw(String path) {
      final clean = _cleanRelative(path);
      if (clean == null) return null;
      return files[clean];
    }

    Map<String, dynamic>? ourJson;
    final ourRaw = readRaw(manifestFileName) ?? readRaw('manifest.json');
    if (ourRaw != null) {
      final decoded = _decodeJson(ourRaw);
      if (decoded == null) {
        warnings.add('unreadable plugin manifest: $manifestFileName');
      }
      ourJson = decoded;
    }
    Map<String, dynamic>? packageJson;
    final packageRaw = readRaw(packageFileName);
    if (packageRaw != null) {
      final decoded = _decodeJson(packageRaw);
      if (decoded == null) {
        warnings.add('unreadable package manifest: $packageFileName');
      }
      packageJson = decoded;
    }
    if (ourJson == null && packageJson == null) return null;

    final manifestJson = <String, dynamic>{...?ourJson};
    final packageName = _string(packageJson?['name']);
    if (_string(manifestJson['id']) == null) {
      manifestJson['id'] =
          packageName ?? _string(manifestJson['name']) ?? 'bundle';
    }
    if (_string(manifestJson['name']) == null) {
      manifestJson['name'] = packageName ?? manifestJson['id'];
    }
    if (_string(manifestJson['version']) == null) {
      final version = _string(packageJson?['version']);
      if (version != null) manifestJson['version'] = version;
    }
    if (_string(manifestJson['description']) == null) {
      final description = _string(packageJson?['description']);
      if (description != null) manifestJson['description'] = description;
    }
    if (_string(manifestJson['author']) == null) {
      final author = _authorOf(packageJson?['author']);
      if (author != null) manifestJson['author'] = author;
    }
    if (_string(manifestJson['entry']) == null) {
      final entry = _packageEntry(packageJson);
      if (entry != null) {
        manifestJson['entry'] = entry;
      } else if (ourJson == null) {
        manifestJson['entry'] = 'index.js';
      }
    }
    final manifest = _manifestFromJson(manifestJson);
    if (manifest == null) return null;

    final fileLocales = <String, PluginLocale>{};
    final localeDir = _localeDirectory(packageJson);
    files.forEach((name, raw) {
      if (p.posix.dirname(name) != localeDir) return;
      final match = _localeFilePattern.firstMatch(p.posix.basename(name));
      if (match == null) return;
      final decoded = _decodeJson(raw);
      final meta = _asMap(decoded?['meta']) ?? decoded;
      if (meta == null) {
        warnings.add('unreadable locale file: $name');
        return;
      }
      final locale = PluginLocale.fromJson(meta);
      if (!locale.isEmpty) {
        fileLocales[match.group(1)!.toLowerCase()] = locale;
      }
    });
    final locales = <String, PluginLocale>{...manifest.locales, ...fileLocales};

    var iconData = manifest.iconData;
    var iconSvg = manifest.iconSvg;
    final packageIcon = _string(packageJson?['icon']);
    final exportIcon = _exportTarget(packageJson?['exports'], './icon');
    String? iconPath;
    if (packageIcon != null) {
      iconPath = packageIcon;
    } else if (exportIcon != null) {
      iconPath = exportIcon;
    } else if (iconData.isEmpty) {
      final legacy = manifest.icon.trim();
      if (legacy.isNotEmpty && _iconKind(legacy) != null) {
        iconPath = legacy;
      } else if (readRaw('icon.svg') != null) {
        iconPath = 'icon.svg';
      }
    }
    if (iconPath != null) {
      final loaded = _loadIcon(iconPath, readRaw, warnings);
      if (loaded != null) {
        iconData = loaded;
        iconSvg = loaded.kind == PluginIconKind.svg ? loaded.payload : '';
      }
    }

    final details = <String, PluginDetail>{};
    final docs = <String, String>{};
    final previews = <String, String>{};
    void recordDetail(String lang, PluginDetail detail) {
      details[lang] = detail;
      if (detail.body.trim().isEmpty) return;
      docs[lang] = detail.body;
      if (detail.image.kind == PluginIconKind.svg &&
          detail.image.payload.trim().isNotEmpty) {
        previews[lang] = detail.image.payload;
      }
    }

    locales.forEach((lang, locale) {
      if (locale.detail.isEmpty) return;
      recordDetail(lang, _readDetail(locale.detail, readRaw, warnings));
    });
    files.forEach((name, raw) {
      if (!_isDetailDocName(name)) return;
      final lang = _docLanguage(name);
      if (lang == null || details.containsKey(lang)) return;
      recordDetail(lang, _readDetail(name, readRaw, warnings));
    });

    final readme = _findReadme(files) ?? manifest.readme;

    final declared = <String>[];
    for (final source in <Object?>[manifest.files, packageJson?['files']]) {
      if (source is! List) continue;
      for (final entry in source) {
        final value = entry?.toString().trim() ?? '';
        if (value.isNotEmpty && !declared.contains(value)) declared.add(value);
      }
    }
    for (final entry in declared) {
      final problem = _declaredFileProblem(entry, files.keys);
      if (problem != null) warnings.add(problem);
    }
    final patch = _bundlePatch(packageJson);
    if (patch != null && readRaw(patch) == null) {
      warnings.add('bundle patch is missing: $patch');
    }

    final entryPath = manifest.entry.trim();
    final scriptBytes = entryPath.isEmpty ? null : readRaw(entryPath);
    final script = scriptBytes == null
        ? ''
        : utf8.decode(scriptBytes, allowMalformed: true);

    return PluginBundle(
      manifest: manifest.copyWith(
        locales: locales,
        docs: docs,
        previews: previews,
        iconData: iconData,
        iconSvg: iconSvg,
        readme: readme,
        files: declared,
        warnings: _unique(<String>[...manifest.warnings, ...warnings]),
        details: details,
      ),
      script: script,
      files: _textFiles(files),
    );
  }

  /// Text files worth keeping so a runtime can load them from disk later.
  static Map<String, String> _textFiles(Map<String, Uint8List> files) {
    const allowed = <String>{
      '.js',
      '.mjs',
      '.cjs',
      '.json',
      '.md',
      '.markdown',
      '.svg',
      '.txt',
      '.yaml',
      '.yml',
    };
    const maxBytes = 512 * 1024;
    final out = <String, String>{};
    for (final entry in files.entries) {
      if (out.length >= 64) break;
      if (!allowed.contains(p.posix.extension(entry.key).toLowerCase())) {
        continue;
      }
      if (entry.value.length > maxBytes) continue;
      out[entry.key] = utf8.decode(entry.value, allowMalformed: true);
    }
    return out;
  }

  /// Zip used for export and for the plugin development tools.
  static Uint8List encodeZip(PluginBundle bundle) {
    final manifest = bundle.manifest;
    final archive = Archive();
    final written = <String>{};
    void addText(String path, String body) {
      final clean = _cleanRelative(path);
      if (clean == null || !written.add(clean)) return;
      archive.add(ArchiveFile.string(clean, body));
    }

    void addBytes(String path, List<int> bytes) {
      final clean = _cleanRelative(path);
      if (clean == null || !written.add(clean)) return;
      archive.add(ArchiveFile.bytes(clean, bytes));
    }

    addText(
      manifestFileName,
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
    );
    manifest.locales.forEach((lang, locale) {
      addText('locale/$lang.json', jsonEncode({'meta': locale.toJson()}));
    });

    final icon = manifest.resolvedIcon;
    if (!icon.isEmpty) {
      final path = 'icon.${_iconExtension(icon.kind)}';
      if (icon.kind == PluginIconKind.svg) {
        addText(path, icon.payload);
      } else {
        final bytes = _tryBase64(icon.payload);
        if (bytes != null) addBytes(path, bytes);
      }
    }

    final detailEntries = <String, PluginDetail>{...manifest.details};
    manifest.docs.forEach((lang, body) {
      detailEntries.putIfAbsent(lang, () {
        final image = PluginManifest.firstDetailImage(body);
        final preview = manifest.previews[lang] ?? '';
        final hasPreview = image != null && preview.trim().isNotEmpty;
        return PluginDetail(
          path: detailPath(lang),
          body: body,
          imageAlt: image?.alt ?? '',
          image: hasPreview
              ? PluginIconData(PluginIconKind.svg, preview)
              : PluginIconData.empty,
        );
      });
    });
    detailEntries.forEach((lang, detail) {
      if (detail.body.trim().isEmpty) return;
      var path = _exportDetailPath(lang, detail.path);
      if (written.contains(path)) path = detailPath(lang);
      if (written.contains(path)) return;
      var body = detail.body;
      final image = PluginManifest.firstDetailImage(body);
      String? imagePath;
      if (!detail.image.isEmpty) {
        final source = image?.source.trim() ?? '';
        final joined = source.isEmpty
            ? null
            : _cleanRelative(p.posix.join(p.posix.dirname(path), source));
        if (joined != null) {
          imagePath = joined;
        } else {
          imagePath = _defaultPreviewPath(lang, detail.image.kind);
          body =
              '${body.trimRight()}\n\n![${detail.imageAlt}](${p.posix.basename(imagePath)})\n';
        }
      }
      addText(path, body);
      if (imagePath != null && !detail.image.isEmpty) {
        if (detail.image.kind == PluginIconKind.svg) {
          addText(imagePath, detail.image.payload);
        } else {
          final bytes = _tryBase64(detail.image.payload);
          if (bytes != null) addBytes(imagePath, bytes);
        }
      }
    });

    if (manifest.readme.trim().isNotEmpty) addText('README.md', manifest.readme);
    // Files kept from the original package; an already written path wins so the
    // manifest and the entry script stay authoritative.
    bundle.files.forEach(addText);
    if (bundle.script.trim().isNotEmpty) {
      final entry = manifest.entry.trim().isEmpty
          ? 'main.lua'
          : manifest.entry.trim();
      addText(entry, bundle.script);
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Parses a manifest that may carry the packaged icon as a map under "icon".
  /// [PluginManifest.fromJson] only accepts the icon name string, so the map is
  /// lifted out and applied as [PluginManifest.iconData].
  static PluginManifest? _manifestFromJson(Map<String, dynamic> json) {
    final rawIcon = json['icon'];
    final iconData = PluginIconData.fromJson(rawIcon);
    if (rawIcon is! Map) {
      final direct = PluginManifest.fromJson(json);
      if (direct == null) return null;
      return iconData.isEmpty ? direct : direct.copyWith(iconData: iconData);
    }
    final name = (json['iconName'] as String?)?.trim() ?? '';
    final sanitized = <String, dynamic>{...json}..remove('icon');
    if (name.isNotEmpty) sanitized['icon'] = name;
    final manifest = PluginManifest.fromJson(sanitized);
    if (manifest == null) return null;
    return iconData.isEmpty ? manifest : manifest.copyWith(iconData: iconData);
  }

  /// Maps a stored schemaVersion 1/2 manifest onto the detail map: old records
  /// only carried iconSvg/docs/previews, and iconSvg keeps working through
  /// [PluginManifest.resolvedIcon].
  static PluginManifest migrateManifest(PluginManifest manifest) {
    if (manifest.details.isNotEmpty || manifest.docs.isEmpty) return manifest;
    final details = <String, PluginDetail>{};
    manifest.docs.forEach((lang, body) {
      if (body.trim().isEmpty) return;
      final image = PluginManifest.firstDetailImage(body);
      final preview = manifest.previews[lang] ?? '';
      final hasPreview = preview.trim().isNotEmpty;
      details[lang] = PluginDetail(
        path: detailPath(lang),
        body: body,
        imageAlt: image?.alt ?? '',
        image: hasPreview
            ? PluginIconData(PluginIconKind.svg, preview)
            : PluginIconData.empty,
      );
    });
    if (details.isEmpty) return manifest;
    return manifest.copyWith(details: details);
  }

  static String detailPath(String lang) =>
      lang == 'en' ? 'docs/DETAIL.md' : 'docs/DETAIL.$lang.md';

  static String previewPath(String lang) =>
      _defaultPreviewPath(lang, PluginIconKind.svg);

  static Map<String, Uint8List> readZipEntries(Uint8List bytes) =>
      _readZipPackage(bytes).files;

  static _ZipPackage _readZipPackage(Uint8List bytes) {
    final files = <String, Uint8List>{};
    final warnings = <String>[];
    final links = <String, String>{};
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final name = _entryName(file.name);
        if (name.isEmpty) continue;
        if (_cleanRelative(name) == null) {
          warnings.add('ignored unsafe package path: ${file.name}');
          continue;
        }
        if (file.isSymbolicLink) {
          links[name] = file.symbolicLink ?? '';
          continue;
        }
        final data = file.readBytes();
        if (data == null) continue;
        files[name] = data;
      }
    } catch (_) {
      return const _ZipPackage(<String, Uint8List>{}, <String>[]);
    }
    links.forEach((name, target) {
      final resolved = _resolveLink(name, target);
      if (resolved == null) {
        warnings.add('ignored symlink escaping the package: $name -> $target');
        return;
      }
      final data = files[resolved];
      if (data == null) {
        warnings.add('symlink target is missing: $name -> $target');
        return;
      }
      files[name] = data;
    });
    return _ZipPackage(files, warnings);
  }

  static String _entryName(String name) {
    var value = name.replaceAll('\\', '/');
    while (value.startsWith('./')) {
      value = value.substring(2);
    }
    return value;
  }

  static String? _resolveLink(String linkName, String target) {
    final value = target.trim();
    if (value.isEmpty) return null;
    if (value.startsWith('/') || _drivePattern.hasMatch(value)) return null;
    final joined = p.posix.normalize(
      p.posix.join(p.posix.dirname(linkName), value),
    );
    if (joined == '..' || joined.startsWith('../')) return null;
    if (joined.startsWith('/')) return null;
    return joined;
  }

  static String _packagePrefix(Iterable<String> names) {
    final own = <String>[];
    final packages = <String>[];
    for (final name in names) {
      final base = p.posix.basename(name);
      final dir = p.posix.dirname(name) == '.' ? '' : p.posix.dirname(name);
      if (dir.split('/').contains('node_modules')) continue;
      if (base == manifestFileName || base == 'manifest.json') {
        own.add(dir);
      } else if (base == packageFileName) {
        packages.add(dir);
      }
    }
    String choose(List<String> dirs) {
      if (dirs.isEmpty) return '';
      dirs.sort((a, b) => _depth(a).compareTo(_depth(b)));
      final dir = dirs.first;
      return dir.isEmpty ? '' : '$dir/';
    }

    if (own.isNotEmpty) return choose(own);
    return choose(packages);
  }

  static int _depth(String dir) =>
      dir.isEmpty ? 0 : dir.split('/').where((e) => e.isNotEmpty).length;

  static String? _cleanRelative(String raw) {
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

  static PluginIconData? _loadIcon(
    String path,
    Uint8List? Function(String path) read,
    List<String> warnings,
  ) {
    final clean = _cleanRelative(path);
    if (clean == null) {
      warnings.add('ignored unsafe icon path: $path');
      return null;
    }
    final bytes = read(clean);
    if (bytes == null) {
      warnings.add('icon file is missing: $clean');
      return null;
    }
    if (bytes.length > iconMaxBytes) {
      warnings.add('icon exceeds 256 KiB: $clean');
      return null;
    }
    final kind = _iconKind(clean);
    if (kind == null) {
      warnings.add('unsupported icon format: $clean');
      return null;
    }
    final payload = kind == PluginIconKind.svg
        ? utf8.decode(bytes, allowMalformed: true)
        : base64Encode(bytes);
    return PluginIconData(kind, payload);
  }

  static PluginDetail _readDetail(
    String declared,
    Uint8List? Function(String path) read,
    List<String> warnings,
  ) {
    final path = declared.trim();
    if (path.isEmpty) return const PluginDetail(error: 'detail path is empty');
    if (path.contains('\\')) {
      return PluginDetail(
        path: path,
        error: 'detail path must use / separators',
      );
    }
    if (path.startsWith('/') ||
        _drivePattern.hasMatch(path) ||
        _urlPattern.hasMatch(path)) {
      return PluginDetail(
        path: path,
        error: 'detail path must stay inside the package',
      );
    }
    final clean = _cleanRelative(path);
    if (clean == null) {
      return PluginDetail(
        path: path,
        error: 'detail path escapes the package root',
      );
    }
    final extension = p.posix.extension(clean).toLowerCase();
    if (extension != '.md' && extension != '.markdown') {
      return PluginDetail(
        path: clean,
        error: 'detail document must end in .md or .markdown',
      );
    }
    final bytes = read(clean);
    if (bytes == null) {
      warnings.add('declared detail document is missing: $clean');
      return PluginDetail(
        path: clean,
        error: 'declared detail document is missing: $clean',
      );
    }
    if (bytes.length > detailMaxBytes) {
      warnings.add('detail document exceeds 1 MiB: $clean');
      return PluginDetail(
        path: clean,
        error: 'detail document exceeds 1 MiB: $clean',
      );
    }
    final body = utf8.decode(bytes, allowMalformed: true);
    final image = PluginManifest.firstDetailImage(body);
    if (image == null) return PluginDetail(path: clean, body: body);
    final source = image.source.trim();
    if (_urlPattern.hasMatch(source)) {
      warnings.add('detail image is not packaged: $source');
      return PluginDetail(path: clean, body: body, imageAlt: image.alt);
    }
    final imagePath = _cleanRelative(
      p.posix.join(p.posix.dirname(clean), source),
    );
    if (imagePath == null) {
      warnings.add('detail image escapes the package: $source');
      return PluginDetail(path: clean, body: body, imageAlt: image.alt);
    }
    final imageBytes = read(imagePath);
    if (imageBytes == null) {
      warnings.add('detail image is missing: $imagePath');
      return PluginDetail(path: clean, body: body, imageAlt: image.alt);
    }
    if (imageBytes.length > detailImageMaxBytes) {
      warnings.add('detail image exceeds 5 MiB: $imagePath');
      return PluginDetail(path: clean, body: body, imageAlt: image.alt);
    }
    final kind = _iconKind(imagePath);
    if (kind == null) {
      warnings.add('unsupported detail image format: $imagePath');
      return PluginDetail(path: clean, body: body, imageAlt: image.alt);
    }
    final payload = kind == PluginIconKind.svg
        ? utf8.decode(imageBytes, allowMalformed: true)
        : base64Encode(imageBytes);
    return PluginDetail(
      path: clean,
      body: body,
      imageAlt: image.alt,
      image: PluginIconData(kind, payload),
    );
  }

  static String? _findReadme(Map<String, Uint8List> files) {
    for (final wanted in const <String>['readme.md', 'readme.markdown']) {
      for (final entry in files.entries) {
        if (p.posix.dirname(entry.key) != '.') continue;
        if (p.posix.basename(entry.key).toLowerCase() != wanted) continue;
        return utf8.decode(entry.value, allowMalformed: true);
      }
    }
    return null;
  }

  static bool _isDetailDocName(String path) {
    final base = p.posix.basename(path).toLowerCase();
    if (base == 'detail.md' || base == 'detail.markdown') return true;
    return _detailDocPattern.hasMatch(base);
  }

  static String? _docLanguage(String relativePath) {
    final base = p.posix.basename(relativePath).toLowerCase();
    if (base == 'detail.md' || base == 'detail.markdown') return 'en';
    final match = RegExp(
      r'^detail\.([a-z][a-z0-9_-]*)\.(md|markdown)$',
    ).firstMatch(base);
    return match?.group(1);
  }

  static String _exportDetailPath(String lang, String declared) {
    final clean = _cleanRelative(declared);
    if (clean != null && _isDetailDocName(clean)) return clean;
    return detailPath(lang);
  }

  static String _defaultPreviewPath(String lang, PluginIconKind kind) {
    final extension = _iconExtension(kind);
    return lang == 'en'
        ? 'docs/preview.$extension'
        : 'docs/preview.$lang.$extension';
  }

  static String? _declaredFileProblem(String entry, Iterable<String> files) {
    var value = entry.trim().replaceAll('\\', '/');
    if (value.isEmpty) return null;
    if (value.startsWith('/') ||
        _drivePattern.hasMatch(value) ||
        _urlPattern.hasMatch(value)) {
      return 'files entry is not a package path: $entry';
    }
    if (value.split('/').contains('..')) {
      return 'files entry escapes the package: $entry';
    }
    while (value.startsWith('./')) {
      value = value.substring(2);
    }
    if (value.endsWith('/')) {
      final prefix = p.posix.normalize(value);
      if (files.any((name) => name.startsWith('$prefix/'))) return null;
      return 'declared file is missing: $entry';
    }
    value = p.posix.normalize(value);
    if (value.contains('*') || value.contains('?')) {
      final pattern = _globPattern(value);
      if (files.any(pattern.hasMatch)) return null;
      return 'declared file is missing: $entry';
    }
    if (files.contains(value) ||
        files.any((name) => name.startsWith('$value/'))) {
      return null;
    }
    return 'declared file is missing: $entry';
  }

  static RegExp _globPattern(String glob) {
    final buffer = StringBuffer('^');
    for (var i = 0; i < glob.length; i++) {
      final char = glob[i];
      if (char == '*') {
        if (i + 1 < glob.length && glob[i + 1] == '*') {
          buffer.write('.*');
          i++;
        } else {
          buffer.write('[^/]*');
        }
      } else if (char == '?') {
        buffer.write('[^/]');
      } else {
        buffer.write(RegExp.escape(char));
      }
    }
    buffer.write(r'$');
    return RegExp(buffer.toString());
  }

  static String? _packageEntry(Map<String, dynamic>? packageJson) {
    if (packageJson == null) return null;
    final exports = _asMap(packageJson['exports']);
    final resolved = _exportPath(exports?['.']);
    if (resolved != null) return _cleanRelative(resolved) ?? resolved;
    for (final key in const <String>['main', 'module']) {
      final value = _string(packageJson[key]);
      if (value != null) return value;
    }
    return null;
  }

  static String? _exportTarget(Object? exports, String key) {
    final map = _asMap(exports);
    if (map == null) return null;
    return _exportPath(map[key]);
  }

  static String? _exportPath(Object? value) {
    if (value is String) return value.trim().isEmpty ? null : value.trim();
    if (value is List) {
      for (final entry in value) {
        final resolved = _exportPath(entry);
        if (resolved != null) return resolved;
      }
      return null;
    }
    if (value is Map) {
      for (final key in const <String>[
        'default',
        'import',
        'require',
        'node',
      ]) {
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

  static String _localeDirectory(Map<String, dynamic>? packageJson) {
    final target = _exportTarget(packageJson?['exports'], './locale/*.json');
    if (target == null) return 'locale';
    var value = target.replaceAll('\\', '/');
    while (value.startsWith('./')) {
      value = value.substring(2);
    }
    final star = value.indexOf('*');
    if (star >= 0) value = value.substring(0, star);
    value = value.trim();
    if (value.isEmpty) return 'locale';
    value = value.endsWith('/')
        ? value.substring(0, value.length - 1)
        : p.posix.dirname(value);
    final clean = _cleanRelative(value);
    return clean == null || clean == '.' ? 'locale' : clean;
  }

  static String? _bundlePatch(Map<String, dynamic>? packageJson) {
    if (packageJson == null) return null;
    for (final key in const <String>['dsh', 'clab']) {
      final section = _asMap(packageJson[key]);
      final bundle = _asMap(section?['bundle']);
      final patch = _string(bundle?['patch']);
      if (patch != null) return patch;
    }
    return null;
  }

  static PluginIconKind? _iconKind(String path) => switch (p.posix
      .extension(path)
      .toLowerCase()) {
    '.svg' => PluginIconKind.svg,
    '.png' => PluginIconKind.png,
    '.jpg' || '.jpeg' => PluginIconKind.jpeg,
    '.webp' => PluginIconKind.webp,
    _ => null,
  };

  static String _iconExtension(PluginIconKind kind) => switch (kind) {
    PluginIconKind.svg => 'svg',
    PluginIconKind.png => 'png',
    PluginIconKind.jpeg => 'jpeg',
    PluginIconKind.webp => 'webp',
    PluginIconKind.none => 'svg',
  };

  static Uint8List? _tryBase64(String payload) {
    try {
      return base64Decode(payload.trim());
    } on FormatException {
      return null;
    }
  }

  static Map<String, dynamic>? _decodeJson(Uint8List bytes) {
    try {
      return _asMap(jsonDecode(utf8.decode(bytes, allowMalformed: true)));
    } on FormatException {
      return null;
    }
  }

  static String? _string(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  static String? _authorOf(Object? value) {
    final direct = _string(value);
    if (direct != null) return direct;
    return _string(_asMap(value)?['name']);
  }

  static List<String> _unique(List<String> values) {
    final seen = <String>{};
    return <String>[
      for (final value in values)
        if (value.trim().isNotEmpty && seen.add(value)) value,
    ];
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is! Map) return null;
    return value.map((key, entry) => MapEntry(key.toString(), entry));
  }
}

class _ZipPackage {
  const _ZipPackage(this.files, this.warnings);

  final Map<String, Uint8List> files;
  final List<String> warnings;
}
