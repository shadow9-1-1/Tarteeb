import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/task_mode.dart';

typedef TaskScheduleCheck = Future<bool> Function(
  BuildContext context,
  WidgetRef ref,
  String? taskId,
  String title,
  DateTime start,
  DateTime end,
);
final taskScheduleCheckProvider = Provider<TaskScheduleCheck?>((ref) => null);
final personalTaskScheduleCheckProvider = Provider<TaskScheduleCheck?>(
  (ref) => null,
);

TaskScheduleCheck? scheduleCheckFor(WidgetRef ref, TaskMode mode) => ref.read(
  mode == TaskMode.personal
      ? personalTaskScheduleCheckProvider
      : taskScheduleCheckProvider,
);
