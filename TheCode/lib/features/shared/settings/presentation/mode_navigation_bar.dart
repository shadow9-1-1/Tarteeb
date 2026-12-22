import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_motion.dart';
import '../../tasks/domain/task_mode.dart';

/// Shared mode selector. Selection follows the visible workspace and stays put
/// until the caller confirms persistence. Disabled destinations expose their
/// state to both touch and accessibility clients while a switch is pending.
class ModeNavigationBar extends StatelessWidget {
  const ModeNavigationBar({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final TaskMode selected;
  final ValueChanged<TaskMode>? onSelected;

  @override
  Widget build(BuildContext context) => NavigationBar(
    animationDuration: AppMotion.duration(context, AppMotion.navigation),
    selectedIndex: selected == TaskMode.campus ? 0 : 1,
    onDestinationSelected: onSelected == null
        ? null
        : (index) =>
              onSelected!(index == 0 ? TaskMode.campus : TaskMode.personal),
    destinations: [
      NavigationDestination(
        enabled: onSelected != null,
        icon: const Icon(Icons.school_outlined),
        label: context.tr("Campus"),
      ),
      NavigationDestination(
        enabled: onSelected != null,
        icon: const Icon(Icons.person_outline),
        label: context.tr("Personal"),
      ),
    ],
  );
}
