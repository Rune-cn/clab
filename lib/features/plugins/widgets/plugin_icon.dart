import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/models/plugin.dart';
import '../../../icons/lucide_adapter.dart';

/// Renders the package icon: the bundled SVG when the manifest carries one,
/// otherwise the generic plugin glyph.
class PluginIcon extends StatelessWidget {
  const PluginIcon({
    super.key,
    required this.manifest,
    this.size = 20,
    this.color,
  });

  final PluginManifest manifest;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    final svg = manifest.iconSvg.trim();
    if (svg.isEmpty) {
      return Icon(Lucide.Package, size: size, color: tint);
    }
    return ColorFiltered(
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      child: SvgPicture.string(
        svg,
        width: size,
        height: size,
        placeholderBuilder: (_) => Icon(Lucide.Package, size: size, color: tint),
      ),
    );
  }
}
