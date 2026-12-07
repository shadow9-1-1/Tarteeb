import 'package:flutter/material.dart';

abstract final class AppMotion {
  static const navigation = Duration(milliseconds: 200);
  static const feedback = Duration(milliseconds: 160);
  static Duration duration(BuildContext context, Duration normal) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
}

/// Fades pixels only: no resizing, translation, duplicate children or overshoot.
class AppFadeIn extends StatefulWidget {
  const AppFadeIn({
    required this.child,
    this.trigger,
    this.duration = AppMotion.feedback,
    this.animateOnMount = true,
    super.key,
  });
  final Widget child;
  final Object? trigger;
  final Duration duration;
  final bool animateOnMount;

  @override
  State<AppFadeIn> createState() => _AppFadeInState();
}

class _AppFadeInState extends State<AppFadeIn>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final _opacity = _controller.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_initialized) {
      if (widget.animateOnMount) {
        _controller.forward();
      } else {
        _controller.value = 1;
      }
    }
    _initialized = true;
  }

  @override
  void didUpdateWidget(AppFadeIn oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    if (widget.trigger != oldWidget.trigger) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    alwaysIncludeSemantics: true,
    child: widget.child,
  );
}

class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.navigation;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
      child: child,
    );
  }
}
