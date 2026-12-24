import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' show action, mount, router, viewport;
import '../../support/navigation.dart';
import 'habit_widget_test.dart' as habits;

void main() {
  testWidgets(
    'FR-P12 a Personal repeat requires a first date and survives editing and removal',
    (t) async {
      viewport(t, const Size(650, 1350));
      final repo = InMemoryTaskRepository([]);
      await mount(t, repo, path: '/personal/tasks/new');
      Future<void> option(String label) =>
          tapVisible(t, find.widgetWithText(ChoiceChip, label));
      await t.enterText(find.byType(TextFormField).first, 'Laundry');
      await option('Weekly');
      await tapVisible(t, action('Create task'));
      expect(find.text('Enter a due date.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).at(1), '2096-02-29');
      await tapVisible(t, action('Create task'));
      await tapVisible(t, find.text('All dates'));
      await tapVisible(t, find.text('Laundry'));
      expect(find.text('Due 2096-02-29 · Weekly'), findsOneWidget);
      final task = (await repo.fetchTasks(TaskMode.personal)).single;
      expect(task.repeat!.frequency, RepeatFrequency.weekly);
      Future<void> edit(String choice) async {
        router(t).go('/personal/tasks/${task.id}/edit');
        await t.pumpAndSettle();
        await option(choice);
        await tapVisible(t, action('Save changes'));
      }

      await edit('Daily');
      expect(find.text('Due 2096-02-29 · Daily'), findsOneWidget);
      await edit('Does not repeat');
      expect((await repo.fetchTasks(TaskMode.personal)).single.repeat, isNull);
      expect(find.text('Due 2096-02-29'), findsOneWidget);
      router(t).go('/campus/tasks/new');
      await t.pumpAndSettle();
      expect(find.text('Repeat'), findsNothing);
    },
  );

  testWidgets(
    'Weekly habit selects exactly one weekday and can return to daily',
    (t) async {
      final repo = InMemoryHabitRepository('alice');
      await habits.mount(t, repo);
      Future<void> tap(String label) => habits.tap(t, label);
      await tap('Add habit');
      await t.enterText(
        find.widgetWithText(TextFormField, 'Habit title'),
        'Walk',
      );
      await tapVisible(t, find.byType(DropdownButtonFormField<String>));
      await tap('Weekly');
      await tapVisible(t, find.widgetWithText(FilterChip, 'Fri'));
      await tapVisible(t, find.widgetWithText(FilterChip, 'Sun'));
      await tap('Create habit');
      expect((await repo.list(TaskMode.personal)).single.weekdays, [7]);
      expect(find.text('Weekly · Sun'), findsOneWidget);
      await tap('Edit habit');
      await tapVisible(t, find.byType(DropdownButtonFormField<String>));
      await tap('Daily');
      await tap('Save habit');
      expect(
        (await repo.list(TaskMode.personal)).single.weekdays,
        LocalRepeat.daily,
      );
    },
  );
}
