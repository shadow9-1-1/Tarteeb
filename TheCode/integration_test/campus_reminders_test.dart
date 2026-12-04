import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/app/home_screen.dart';
import 'package:tarteeb/features/campus/application/campus_reminder_providers.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/data/plugin_device_notifications.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-C10 persists Campus reminder intents and native alarms follow acknowledged source edits/deletions',
    (tester) async {
      final config = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final firebase = FirebaseConfig.fromEnvironment(config);
      if (firebase.mode != FirebaseMode.emulator ||
          appFlavor != 'development') {
        throw StateError(
          'Campus reminder integration requires development Firebase emulators.',
        );
      }
      final clients = (await initializeFirebase(firebase))!;
      final now = DateTime.now().toUtc();
      final day = DateTime.utc(now.year, now.month, now.day + 1);
      String date(DateTime value) => value.toIso8601String().substring(0, 10);
      final email =
          'campus-reminders-${now.microsecondsSinceEpoch}@example.test';
      const password = 'Campus-reminder-test-123!';
      await clients.auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final store = OwnerDocumentStore(
        auth: clients.auth,
        firestore: clients.firestore,
      );
      final device = PluginDeviceNotifications();
      ReminderController? currentController;
      addTearDown(() async {
        final repository = currentController?.repository;
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await device.cancelAll();
        if (repository != null) {
          for (final reminder in await repository.read(store.ownerId)) {
            await repository.delete(store.ownerId, reminder.source.key);
          }
        }
        await clients.auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        await clients.auth.currentUser!.delete();
        await clients.auth.signOut();
      });
      debugPrint('FR-C10: waiting for emulator POST_NOTIFICATIONS permission');
      for (
        var attempt = 0;
        attempt < 90 && !await device.permission();
        attempt++
      ) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      expect(
        await device.permission(),
        isTrue,
        reason: 'Grant POST_NOTIFICATIONS to the development emulator app.',
      );
      DocumentMetadata meta(String id) =>
          DocumentMetadata(id: id, ownerId: store.ownerId);
      await store.create(
        DocumentCodecs.users,
        UserDocument(
          metadata: store.newMetadata(profile: true),
          displayName: 'Campus reminders',
          timeZone: 'UTC',
          defaultModeSelected: true,
          notificationsEnabled: true,
        ),
      );
      await store.create(
        DocumentCodecs.courses,
        CourseDocument(
          metadata: meta('course'),
          code: 'CS101',
          title: 'Computing',
          term: 'Fall',
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('assignment'),
          mode: TaskMode.campus,
          title: 'Course report',
          courseId: 'course',
          dueDate: date(day),
        ),
      );
      await store.create(
        DocumentCodecs.calendar,
        CalendarDocument(
          metadata: meta('exam'),
          mode: TaskMode.campus,
          title: 'Computing exam',
          sourceType: CalendarSource.course,
          sourceId: 'course',
          startsAt: day.add(const Duration(days: 1, hours: 12)),
          endsAt: day.add(const Duration(days: 1, hours: 14)),
          timeZone: 'UTC',
        ),
      );
      await store.create(
        DocumentCodecs.meetings,
        MeetingDocument(
          metadata: meta('class'),
          courseId: 'course',
          title: 'Computing lecture',
          meetingKind: MeetingKind.lecture,
          weekday: day.weekday,
          startMinute: 14 * 60,
          endMinute: 15 * 60,
          timeZone: 'UTC',
          validFrom: date(day),
          validUntil: date(day.add(const Duration(days: 14))),
        ),
      );

      Future<void> until(FutureOr<bool> Function() ready) async {
        final limit = DateTime.now().add(const Duration(seconds: 30));
        while (!await ready() && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          await ready(),
          isTrue,
          reason: 'Campus reminder UI/native alarm did not reach its expected state.',
        );
      }

      ProviderContainer container() =>
          ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(config, firebase: clients));
        await tester.pumpAndSettle();
        await until(() => find.byType(HomeScreen).evaluate().isNotEmpty);
        currentController = container().read(reminderControllerProvider)!;
        await until(
          () =>
              currentController!.state.owner == store.ownerId &&
              !currentController!.state.busy,
        );
        GoRouter.of(tester.element(find.byType(HomeScreen)))
            .go('/campus/reminders');
        await tester.pumpAndSettle();
        container().read(campusReminderWeekProvider.notifier).select(day);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await until(() => finder.evaluate().isNotEmpty);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder row(String source) =>
          find.byKey(ValueKey('campus-reminder-$source'));
      Future<void> save(String source) => tap(
        find.descendant(of: row(source), matching: find.text('Save reminder')),
      );
      Future<void> update<T extends PlanningDocument>(
        ModeRepositoryProviders<T> providers,
        T value,
      ) async {
        final c = container();
        final subscription = c.listen(
          providers.mutations(TaskMode.campus),
          (_, _) {},
        );
        try {
          expect(
            await c
                .read(providers.mutations(TaskMode.campus).notifier)
                .update(value),
            isNotNull,
          );
        } finally {
          subscription.close();
        }
        await tester.pumpAndSettle();
      }

      T patch<T extends PlanningDocument>(
        T value,
        Map<String, Object?> fields,
      ) => PlanningDocument.fromFields(value.metadata, value.kind, {
        ...value.fields,
        ...fields,
      }) as T;
      const assignmentKey = 'campus/task/assignment/';
      const examKey = 'campus/calendar/exam/';
      final classKey = 'campus/meeting/class/${date(day)}';
      await mount();
      for (final key in [assignmentKey, examKey, classKey]) {
        await save(key);
        await until(
          () =>
              currentController!.state.reminders.containsKey(key) &&
              !currentController!.state.busy,
        );
      }
      final ids = {
        for (final entry in currentController!.state.reminders.entries)
          entry.key: entry.value.alarmId,
      };
      expect(ids, hasLength(3));
      expect((await device.pending()).keys.toSet(), ids.values.toSet());
      expect(
        (await device.pending())[ids[assignmentKey]],
        endsWith(
          '|${day.add(const Duration(hours: 8, minutes: 45)).microsecondsSinceEpoch}',
        ),
      );

      final assignment = (await store.read(
        DocumentCodecs.tasks,
        'assignment',
      ))!;
      await update(
        planningTasks,
        patch(assignment, {'dueDate': date(day.add(const Duration(days: 3)))}),
      );
      await until(
        () async =>
            (await device.pending())[ids[assignmentKey]]?.endsWith(
              '|${day.add(const Duration(days: 3, hours: 8, minutes: 45)).microsecondsSinceEpoch}',
            ) ??
            false,
      );
      final exam = (await store.read(DocumentCodecs.calendar, 'exam'))!;
      await update(
        calendarEvents,
        patch(exam, {
          'startsAt': day.add(const Duration(days: 2, hours: 12)),
          'endsAt': day.add(const Duration(days: 2, hours: 14)),
        }),
      );
      await until(
        () async =>
            (await device.pending())[ids[examKey]]?.endsWith(
              '|${day.add(const Duration(days: 2, hours: 11, minutes: 45)).microsecondsSinceEpoch}',
            ) ??
            false,
      );
      final meeting = (await store.read(DocumentCodecs.meetings, 'class'))!;
      await update(
        meetings,
        patch(meeting, {'startMinute': 16 * 60, 'endMinute': 17 * 60}),
      );
      await until(
        () async =>
            (await device.pending())[ids[classKey]]?.endsWith(
              '|${day.add(const Duration(hours: 15, minutes: 45)).microsecondsSinceEpoch}',
            ) ??
            false,
      );
      expect((await device.pending()).keys.toSet(), ids.values.toSet());

      await mount();
      await until(
        () async =>
            (await device.pending()).length == 3 &&
            !currentController!.state.busy,
      );
      expect((await device.pending()).keys.toSet(), ids.values.toSet());
      await update(
        planningTasks,
        patch((await store.read(DocumentCodecs.tasks, 'assignment'))!, {
          'archived': true,
        }),
      );
      await until(
        () async => !(await device.pending()).containsKey(ids[assignmentKey]),
      );
      await update(
        calendarEvents,
        patch((await store.read(DocumentCodecs.calendar, 'exam'))!, {
          'archived': true,
        }),
      );
      await until(
        () async => !(await device.pending()).containsKey(ids[examKey]),
      );
      await update(
        meetings,
        patch((await store.read(DocumentCodecs.meetings, 'class'))!, {
          'archived': true,
        }),
      );
      await until(
        () async =>
            (await device.pending()).isEmpty && !currentController!.state.busy,
      );
      expect(await currentController!.repository.read(store.ownerId), isEmpty);

      // Re-enable one source, then prove sign-out clears its native alarm.
      await update(
        calendarEvents,
        patch((await store.read(DocumentCodecs.calendar, 'exam'))!, {
          'archived': false,
        }),
      );
      await save(examKey);
      await until(() async => (await device.pending()).length == 1);
      await clients.auth.signOut();
      await tester.pumpAndSettle();
      await until(() async => (await device.pending()).isEmpty);
    },
  );
}
