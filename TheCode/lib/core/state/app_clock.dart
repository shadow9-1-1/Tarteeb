import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Shared clock for derived labels and totals. Ticks never write to storage.
final appNowProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final clock = ref.watch(appClockProvider);
  final controller = StreamController<DateTime>()..add(clock());
  final timer = Timer.periodic(
    const Duration(minutes: 1),
    (_) => controller.add(clock()),
  );
  final lifecycle = AppLifecycleListener(
    onResume: () => controller.add(clock()),
  );
  ref.onDispose(() {
    lifecycle.dispose();
    timer.cancel();
    unawaited(controller.close());
  });
  return controller.stream;
});
