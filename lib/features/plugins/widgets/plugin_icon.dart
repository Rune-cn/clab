import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/models/plugin.dart';
import '../../../icons/lucide_adapter.dart';

/// Renders a package icon: the artwork a bundle exports (SVG markup or base64
/// raster bytes), an inline SVG for older bundles, or the generic glyph.
class PluginIcon extends StatelessWidget {
  const PluginIcon({
    super.key,
    required this.manifest,
    this.size = 20,
    this.color,
    this.data,
  });

  final PluginManifest manifest;
  final double size;

  /// Tint for the generic glyph and for legacy solid-color inline SVG.
  final Color? color;

  /// Overrides the manifest icon, for example a detail document image.
  final PluginIconData? data;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    final fallback = Icon(Lucide.Package, size: size, color: tint);
    final override = data;
    if (override != null) return _artwork(override, fallback);
    // A package icon is finished artwork, so it is never recolored.
    if (!manifest.iconData.isEmpty) return _artwork(manifest.iconData, fallback);
    // Inline SVG is a solid-color glyph; tinting is the only way it stays
    // legible in both themes.
    final svg = manifest.iconSvg.trim();
    if (svg.isEmpty) return fallback;
    return ColorFiltered(
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      child: SvgPicture.string(
        svg,
        width: size,
        height: size,
        placeholderBuilder: (_) => fallback,
      ),
    );
  }

  Widget _artwork(PluginIconData icon, Widget fallback) {
    return SizedBox(
      width: size,
      height: size,
      child: PluginImage(
        data: icon,
        fit: BoxFit.contain,
        fallback: Center(child: fallback),
      ),
    );
  }
}

/// Paints any [PluginIconData] payload: SVG markup through the vector
/// renderer, raster formats through [Image.memory] after base64 decoding.
///
/// Raster bytes are shown as delivered; a color filter would destroy them.
class PluginImage extends StatelessWidget {
  const PluginImage({
    super.key,
    required this.data,
    required this.fallback,
    this.fit = BoxFit.contain,
    this.semanticLabel,
  });

  final PluginIconData data;
  final Widget fallback;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    switch (data.kind) {
      case PluginIconKind.none:
        break;
      case PluginIconKind.svg:
        final svg = data.payload.trim();
        if (svg.isEmpty) break;
        return SvgPicture.string(
          svg,
          fit: fit,
          placeholderBuilder: (_) => fallback,
          semanticsLabel: semanticLabel,
        );
      case PluginIconKind.png:
      case PluginIconKind.jpeg:
      case PluginIconKind.webp:
        final bytes = _decodeBase64Payload(data.payload);
        if (bytes == null) break;
        return Image.memory(
          bytes,
          fit: fit,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          semanticLabel: semanticLabel,
          errorBuilder: (_, _, _) => fallback,
        );
    }
    return fallback;
  }

  static Uint8List? _decodeBase64Payload(String payload) {
    var text = payload.trim();
    if (text.isEmpty) return null;
    if (text.startsWith('data:')) {
      final comma = text.indexOf(',');
      if (comma < 0) return null;
      text = text.substring(comma + 1);
    }
    text = text.replaceAll(RegExp(r'\s'), '');
    if (text.isEmpty) return null;
    try {
      final bytes = base64Decode(text);
      return bytes.isEmpty ? null : bytes;
    } on FormatException {
      return null;
    }
  }
}
