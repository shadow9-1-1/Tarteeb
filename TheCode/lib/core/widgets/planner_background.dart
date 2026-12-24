import 'package:flutter/material.dart';

class PlannerBackground extends StatelessWidget {
  const PlannerBackground({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? const Color(0xff171521) : Colors.white,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final (center, color) in const [
            (Alignment(-.92, -.84), Color(0xffd6fae8)),
            (Alignment(.94, -.52), Color(0xffe0e3ff)),
            (Alignment(-.42, -.28), Color(0xffebe2ff)),
            (Alignment(.94, .12), Color(0xfffff5c8)),
            (Alignment(-.94, .53), Color(0xffd7f3ff)),
            (Alignment(.52, .96), Color(0xffffeee1)),
          ])
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: center,
                    radius: .61,
                    colors: [
                      color.withValues(alpha: dark ? .065 : .54),
                      color.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }
}
