import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The app mark. A single SVG master keeps every in-app surfac
/// pixel-identical at any size; launcher/installer icons stay raster
/// because every platform still asks for PNG or ICO.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, this.size = 48, this.radius = 12});

  static const String asset = 'assets/app_icon.svg';

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SvgPicture.asset(asset, width: size, height: size),
      );
}
