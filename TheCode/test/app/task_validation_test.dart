import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/navigation.dart';
import 'task_flow_test.dart' as flow;

Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is AppTextField && widget.label == label,
  ),
  matching: find.byType(TextFormField),
);

void main() {
  for (final mode in TaskMode.values) {
    testWidgets(
      '${mode.name}: invalid required/date/time fields prevent writes and announce inline errors',
      (tester) async {
        flow.viewport(tester, const Size(900, 1800));
        final repository = flow.FailingWrites()..fail = false;
        await flow.mount(tester, repository, path: '/${mode.name}/tasks/new');
        expect(find.text('Enter a task title.'), findsNothing);
        await tester.enterText(field('Task title'), ' \n ');
        await tester.enterText(field('Due date (optional)'), '2026-02-30');
        await tester.enterText(field('Start date'), '2026-12-01');
        await tester.enterText(field('Start time'), '10:00');
        await tester.enterText(field('End date'), '2026-12-01');
        await tester.enterText(field('End time'), '09:00');
        await tapVisible(tester, flow.action('Create task'));
        expect(repository.creates, 0);
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: field('Task title'),
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode
              .hasFocus,
          isTrue,
        );
        expect(find.text('Enter a task title.'), findsOneWidget);
        expect(find.text('Enter a valid date as YYYY-MM-DD.'), findsOneWidget);
        expect(find.text('End must be later than start.'), findsOneWidget);
        await tester.ensureVisible(field('End time'));
        await tester.pumpAndSettle();
        final message = tester
            .getSemantics(
              find.bySemanticsLabel('End time: End must be later than start.'),
            )
            .getSemanticsData();
        expect(message.flagsCollection.isLiveRegion, isTrue);
        await tester.enterText(field('Task title'), 'Study');
        await tester.enterText(field('Due date (optional)'), '');
        await tester.enterText(field('End time'), '24:00');
        await tapVisible(tester, flow.action('Create task'));
        expect(repository.creates, 0);
        expect(
          find.text('Enter a valid time as HH:mm (00:00–23:59).'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: field('End time'),
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode
              .hasFocus,
          isTrue,
        );
        await tester.enterText(field('End time'), '10:00');
        await tester.pumpAndSettle();
        expect(find.text('End must be later than start.'), findsOneWidget);
        // Changing start clears the dependent end error without a second submit.
        await tester.enterText(field('Start time'), '08:00');
        await tester.pumpAndSettle();
        expect(find.text('End must be later than start.'), findsNothing);
        await tapVisible(tester, flow.action('Create task'));
        final task = (await repository.fetchTasks(mode)).single;
        expect(task.startsAt, DateTime(2026, 12, 1, 8).toUtc());
        expect(task.endsAt, DateTime(2026, 12, 1, 10).toUtc());
        expect(repository.creates, 1);
        flow.router(tester).go('/${mode.name}/tasks/${task.id}/edit');
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(field('Start time')).controller!.text,
          '08:00',
        );
        for (final label in [
          'Start date',
          'Start time',
          'End date',
          'End time',
        ]) {
          await tester.enterText(field(label), '');
        }
        await tapVisible(tester, flow.action('Save changes'));
        expect((await repository.fetchTasks(mode)).single.startsAt, isNull);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
