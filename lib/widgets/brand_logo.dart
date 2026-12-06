import 'package:flutter/material.dart';

/// Logo de la marca (assets/images/logo.png).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 40});

  final double height;

  /// La imagen del logo, para precargarla antes de mostrarla.
  static const image = AssetImage('assets/images/logo.png');

  @override
  Widget build(BuildContext context) {
    return Image(
      image: image,
      height: height,
      fit: BoxFit.contain,
      semanticLabel: 'Logo',
      filterQuality: FilterQuality.medium,
    );
  }
}
