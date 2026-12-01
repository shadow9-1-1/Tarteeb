import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../tasks/domain/task_mode.dart';

final planningRevisionProvider =
    NotifierProvider.family<PlanningRevision, int, TaskMode>(
      (mode) => PlanningRevision(),
    );

class PlanningRevision extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}
