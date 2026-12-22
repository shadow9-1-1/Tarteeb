import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

/// The same artwork as the installed launcher and native splash.
class BrandMark extends StatelessWidget {
  const BrandMark({this.size = 72, super.key});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 24 / 108),
    child: Image.asset(
      'assets/branding/launcher.png',
      width: size,
      height: size,
      semanticLabel: context.tr("Tarteeb"),
    ),
  );
}
