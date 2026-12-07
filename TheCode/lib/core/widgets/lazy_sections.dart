import 'package:flutter/material.dart';

/// Lazy sliver rows with the same bounded width as dashboard headers.
class LazySectionRows extends StatelessWidget {
  const LazySectionRows({
    required this.count,
    required this.builder,
    super.key,
  });
  final int count;
  final Widget Function(BuildContext, int) builder;

  @override
  Widget build(BuildContext context) => SliverList.builder(
    itemCount: count,
    itemBuilder: (context, index) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SizedBox(
            width: double.infinity,
            child: builder(context, index),
          ),
        ),
      ),
    ),
  );
}

Widget sectionBox(Widget child) => SliverToBoxAdapter(
  child: Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1200),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: SizedBox(width: double.infinity, child: child),
      ),
    ),
  ),
);
