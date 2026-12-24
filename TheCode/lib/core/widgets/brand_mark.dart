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

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ExcludeSemantics(child: BrandMark(size: 30)),
        const SizedBox(width: 9),
        Text(context.tr("Tarteeb")),
      ],
    ),
  );
}
