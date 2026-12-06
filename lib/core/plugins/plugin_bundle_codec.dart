import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../models/plugin.dart';

/// Reads and writes plugin packages laid out like DeepSeek Harness bundles:
/// plugin.json + locale/en.json + icon.svg + docs/DETAIL.md + entry script.
/// A package may also be a legacy single-file JSON bundle.
class PluginBundleCodec {
  static const String manifestFileName = 'plugin.json';
  static const List<String> manifestNames = <String>['plugin.json', 'manifest.json'];

  static final RegExp _localePattern = RegExp(
    r'^locale/([A-Za-z][A-Za-z0-9_-]*)\.json$',
  );
  static final RegExp _docPattern = RegExp(r'^docs/[^/]*\.md$');

  static bool looksLikeZip(Uint8List bytes) =>
      bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;

  /// Decodes a zip package, a legacy JSON bundle, or a bare manifest JSON.
  static PluginBundle? decodeAny(Uint8List bytes) {
    if (looksLikeZip(bytes)) return decodeZip(bytes);
    final text = utf8.decode(bytes, allowMalformed: true);
    final legacy = PluginBundle.decode(text);
    if (legacy != null) return legacy;
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return null;
    }
    final manifest = PluginManifest.fromJson(_asMap(decoded) ?? const {});
    if (manifest == null) return null;
    return PluginBundle(manifest: manifest, script: '');
  }

  static PluginBundle? decodeZip(Uint8List bytes) {
    final files = readZipEntries(bytes);
    if (files.isEmpty) return null;
    final prefix = _packagePrefix(files.keys);
    String keyOf(String path) => p.posix.normalize(prefix + path);
    String? text(String path) {
      final raw = files[keyOf(path)];
      return raw == null ? null : utf8.decode(raw, allowMalformed: true);
    }

    final manifestText = text(manifestFileName) ?? text('manifest.json');
    if (manifestText == null) return null;
    final manifestJson = _asMap(jsonDecode(manifestText));
    if (manifestJson == null) return null;
    final manifest = PluginManifest.fromJson(manifestJson);
    if (manifest == null) return null;

    final locales = <String, PluginLocale>{};
    String relativeOf(String name) =>
        prefix.isEmpty || !name.startsWith(prefix) ? name : name.substring(prefix.length);
    for (final name in files.keys) {
      final match = _localePattern.firstMatch(relativeOf(name));
      if (match == null) continue;
      final raw = files[name];
      if (raw == null) continue;
      final localeJson = _asMap(jsonDecode(utf8.decode(raw, allowMalformed: true)));
      final meta = _asMap(localeJson?['meta']) ?? localeJson;
      if (meta == null) continue;
      final locale = PluginLocale.fromJson(meta);
      if (!locale.isEmpty) locales[match.group(1)!.toLowerCase()] = locale;
    }

    final iconFile = manifest.icon.trim();
    final iconSvg = iconFile.isNotEmpty && p.posix.extension(iconFile) == '.svg'
        ? (text(iconFile) ?? text('icon.svg') ?? '')
        : (text('icon.svg') ?? '');

    final docs = <String, String>{};
    final previews = <String, String>{};
    void addDoc(String lang, String path) {
      final body = text(path);
      if (body == null || body.isEmpty) return;
      docs[lang] = body;
      final image = PluginManifest.firstDetailImage(body);
      if (image == null) return;
      final imagePath = p.posix.normalize(p.posix.join(p.posix.dirname(path), image.source));
      final raw = files[keyOf(imagePath)];
      if (raw == null) return;
      previews[lang] = utf8.decode(raw, allowMalformed: true);
    }

    locales.forEach((lang, locale) {
      if (locale.detail.isNotEmpty) addDoc(lang, p.posix.normalize(locale.detail));
    });
    files.forEach((name, raw) {
      if (prefix.isNotEmpty && !name.startsWith(prefix)) return;
      final relative = relativeOf(name);
      if (!_docPattern.hasMatch(relative)) return;
      final lang = _docLanguage(relative);
      if (lang == null || docs.containsKey(lang)) return;
      addDoc(lang, relative);
    });

    final entry = manifest.entry.trim().isEmpty ? '' : manifest.entry.trim();
    final script = entry.isEmpty ? '' : (text(entry) ?? '');
    return PluginBundle(
      manifest: manifest.copyWith(
        locales: locales.isEmpty ? manifest.locales : {...manifest.locales, ...locales},
        docs: docs,
        previews: previews,
        iconSvg: iconSvg.isEmpty ? manifest.iconSvg : iconSvg,
      ),
      script: script,
    );
  }

  /// Zip used for export and for the plugin development tools.
  static Uint8List encodeZip(PluginBundle bundle) {
    final manifest = bundle.manifest;
    final archive = Archive();
    void addText(String path, String body) {
      archive.add(ArchiveFile.string(path, body));
    }

    addText(
      manifestFileName,
      const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
    );
    manifest.locales.forEach((lang, locale) {
      addText('locale/$lang.json', jsonEncode({'meta': locale.toJson()}));
    });
    if (manifest.iconSvg.trim().isNotEmpty) addText('icon.svg', manifest.iconSvg);
    manifest.docs.forEach((lang, body) {
      final path = detailPath(lang);
      addText(path, body);
      final image = PluginManifest.firstDetailImage(body);
      final preview = manifest.previews[lang];
      if (image == null || preview == null || preview.trim().isEmpty) return;
      final imagePath = p.posix.normalize(
        p.posix.join(p.posix.dirname(path), image.source),
      );
      addText(imagePath, preview);
    });
    if (bundle.script.trim().isNotEmpty) {
      addText(manifest.entry.trim().isEmpty ? 'main.lua' : manifest.entry.trim(), bundle.script);
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String detailPath(String lang) =>
      lang == 'en' ? 'docs/DETAIL.md' : 'docs/DETAIL.$lang.md';

  static String previewPath(String lang) =>
      lang == 'en' ? 'docs/preview.svg' : 'docs/preview.$lang.svg';

  static Map<String, Uint8List> readZipEntries(Uint8List bytes) {
    final out = <String, Uint8List>{};
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final data = file.readBytes();
        if (data == null) continue;
        out[file.name.replaceAll('\\', '/')] = data;
      }
    } catch (_) {
      return const <String, Uint8List>{};
    }
    return out;
  }

  static String _packagePrefix(Iterable<String> names) {
    if (names.any((name) => manifestNames.contains(name))) return '';
    for (final name in names) {
      final slash = name.indexOf('/');
      if (slash <= 0) continue;
      final candidate = name.substring(0, slash + 1);
      if (manifestNames.any((m) => names.contains(candidate + m))) return candidate;
    }
    return '';
  }

  static String? _docLanguage(String relativePath) {
    final base = p.posix.basename(relativePath);
    if (base == 'DETAIL.md') return 'en';
    final match = RegExp(r'^DETAIL\.([A-Za-z][A-Za-z0-9_-]*)\.md$').firstMatch(base);
    return match?.group(1)?.toLowerCase();
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is! Map) return null;
    return value.map((key, entry) => MapEntry(key.toString(), entry));
  }
}
