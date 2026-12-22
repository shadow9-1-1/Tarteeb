import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/tasks/application/task_order_provider.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/eisenhower_matrix.dart';

/// Shares the dashboard snapshot or the task-only query, including refresh,
/// account changes, local midnight, and the current repeat occurrence.
final eisenhowerProvider = Provider.autoDispose
    .family<AsyncValue<EisenhowerMatrix>, bool>((ref, dashboard) {
      return ref
          .watch(
            taskOrderProvider((mode: TaskMode.personal, dashboard: dashboard)),
          )
          .whenData(EisenhowerMatrix.fromOrder);
    });
