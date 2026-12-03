import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/focus_timer_view_model.dart';

/// Lives above navigation so changing screens never stops a timer.
class FocusLifecycle extends ConsumerStatefulWidget {
  const FocusLifecycle({required this.owner, required this.child, super.key});
  final String? owner;
  final Widget child;
  @override
  ConsumerState<FocusLifecycle> createState() => _FocusLifecycleState();
}

class _FocusLifecycleState extends ConsumerState<FocusLifecycle>
    with WidgetsBindingObserver {
  Timer? _ticker;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => ref.read(focusTimerViewModelProvider)?.refresh(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _ticker?.cancel();
    if (state == AppLifecycleState.resumed) {
      ref.read(focusTimerViewModelProvider)?.refresh();
      _startTicker();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = ref.watch(focusTimerViewModelProvider);
    if (model != null && model.state.owner != widget.owner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(model.configure(widget.owner));
        setState(() {});
      });
      // Never paint the previous account's timer during an auth transition.
      return const SizedBox.shrink();
    }
    return widget.child;
  }
}
