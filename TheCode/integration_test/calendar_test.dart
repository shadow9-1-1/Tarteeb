import 'package:cloud_firestore/cloud_firestore.dart';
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
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/domain/task_suggestion.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_screen.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_views.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/domain/profile_preferences.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S12/FR-I02/FR-I04 calendar views, confirmed suggestions and owner isolation',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Calendar tests require emulators; live projects are forbidden.',
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 3, 12);
      const password = 'Emulator-calendar-123!';
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final emails = <String>[];
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        for (final email in emails) {
          await clients.auth.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
          await clients.auth.currentUser!.delete();
        }
        await clients.auth.signOut();
      });
      await clients.auth.signOut();
      Future<OwnerDocumentStore> account(String name) async {
        final email = 'calendar-$name-$suffix@example.test';
        await clients.auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        emails.add(email);
        final store = OwnerDocumentStore(
          auth: clients.auth,
          firestore: clients.firestore,
        );
        expect(await store.read(DocumentCodecs.users, store.ownerId), isNull);
        await store.create(
          DocumentCodecs.users,
          UserDocument(
            metadata: store.newMetadata(profile: true),
            displayName: name,
            timeZone: 'UTC',
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      Future<void> waitFor(Finder finder) async {
        final limit = DateTime.now().add(const Duration(seconds: 45));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(finder, findsOneWidget);
      }

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await waitFor(find.byType(HomeScreen));
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(HomeScreen))).go(path);
        await waitFor(find.text('Find free time'));
      }

      Future<void> tap(Finder finder) async {
        await waitFor(finder);
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> hours(String start, String end) async {
        for (final field in {'Start time': start, 'End time': end}.entries) {
          final input = find.widgetWithText(TextFormField, field.key);
          await tester.ensureVisible(input);
          await tester.enterText(input, field.value);
          await tester.pumpAndSettle();
        }
        await tap(find.text('Check availability'));
      }

      ProviderContainer container() => ProviderScope.containerOf(
        tester.element(find.byType(CalendarScreen)),
      );
      List<String> visible() => tester
          .widgetList<CalendarEntryCard>(find.byType(CalendarEntryCard))
          .map((w) => w.entry.title)
          .toList();
      final store = await account('alice');
      final owner = store.ownerId;
      DocumentMetadata meta(String id) =>
          DocumentMetadata(id: id, ownerId: owner);
      await store.create(
        DocumentCodecs.courses,
        CourseDocument(
          metadata: meta('course'),
          code: 'CS',
          title: 'Calendar course',
          term: 'Fall',
        ),
      );
      await store.create(
        DocumentCodecs.meetings,
        MeetingDocument(
          metadata: meta('meeting'),
          courseId: 'course',
          title: 'Thursday class',
          meetingKind: MeetingKind.lecture,
          weekday: 4,
          startMinute: 540,
          endMinute: 600,
          timeZone: 'UTC',
          validFrom: '2026-12-01',
          validUntil: '2026-12-31',
        ),
      );
      for (final (id, mode, status, archived) in [
        ('Date deadline', TaskMode.campus, TaskStatus.toDo, false),
        ('Personal deadline', TaskMode.personal, TaskStatus.toDo, false),
        ('Completed deadline', TaskMode.campus, TaskStatus.completed, false),
        ('Archived deadline', TaskMode.campus, TaskStatus.toDo, true),
      ]) {
        await store.create(
          DocumentCodecs.tasks,
          TaskDocument(
            metadata: meta(id.replaceAll(' ', '-')),
            mode: mode,
            title: id,
            status: status,
            archived: archived,
            dueDate: '2026-12-03',
          ),
        );
      }
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: meta('timed'),
          mode: TaskMode.campus,
          title: 'Timed deadline',
          dueAt: DateTime.utc(2026, 12, 3, 0, 30),
        ),
      );
      await store.create(
        DocumentCodecs.calendar,
        CalendarDocument(
          metadata: meta('overnight'),
          mode: TaskMode.campus,
          title: 'Overnight block',
          startsAt: DateTime.utc(2026, 12, 2, 23),
          endsAt: DateTime.utc(2026, 12, 3, 1),
          timeZone: 'UTC',
        ),
      );
      await store.create(
        DocumentCodecs.habits,
        HabitDocument(
          metadata: meta('habit'),
          title: 'Personal reminder',
          weekdays: [4],
          reminderMinute: 600,
          timeZone: 'UTC',
          startDate: '2026-12-01',
        ),
      );
      await store.create(
        DocumentCodecs.calendar,
        CalendarDocument(
          metadata: meta('personal-block'),
          mode: TaskMode.personal,
          title: 'Personal block',
          startsAt: DateTime.utc(2026, 12, 3, 12),
          endsAt: DateTime.utc(2026, 12, 3, 13),
          timeZone: 'UTC',
        ),
      );
      await mount();
      await tap(find.byTooltip('Calendar'));
      expect(find.text('Campus calendar'), findsOneWidget);
      for (final view in ['Day', 'Week', 'Month']) {
        await tap(find.widgetWithText(ChoiceChip, view));
        final page = container()
            .read(calendarPageProvider(TaskMode.campus))
            .requireValue;
        expect(
          page.days
              .singleWhere((d) => d.key == '2026-12-03')
              .entries
              .map((e) => e.title),
          [
            'Date deadline',
            'Overnight block',
            'Timed deadline',
            'Thursday class',
          ],
        );
        expect(
          visible(),
          containsAll([
            'Date deadline',
            'Timed deadline',
            'Thursday class',
            'Overnight block',
          ]),
        );
        expect(visible(), isNot(contains('Personal deadline')));
        expect(visible(), isNot(contains('Completed deadline')));
        expect(visible(), isNot(contains('Archived deadline')));
      }
      await tap(find.widgetWithText(ChoiceChip, 'Day'));
      await tap(find.text('Find free time'));
      await hours('00:00', '14:00');
      // The overnight block and weekly class reserve time. The deadline
      // and the other mode's 12:00 block do not.
      await waitFor(find.text('01:00 – 09:00'));
      expect(find.text('10:00 – 14:00'), findsOneWidget);
      await hours('09:00', '10:00');
      await waitFor(find.textContaining('No free time'));
      await tap(find.byTooltip('Close'));
      expect(
        await container()
            .read(accountSettingsViewModelProvider)!
            .save(const PreferencesPatch(timeZone: 'Pacific/Honolulu')),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(visible(), ['Date deadline']);
      expect(
        container()
            .read(calendarPageProvider(TaskMode.campus))
            .requireValue
            .selection
            .date,
        DateTime.utc(2026, 12, 3),
      );
      final saved = await clients.firestore
          .doc('users/$owner/tasks/Date-deadline')
          .get(const GetOptions(source: Source.server));
      expect(saved.data()!['dueDate'], '2026-12-03');
      await tap(find.byTooltip('Previous day'));
      expect(visible(), contains('Timed deadline'));
      await mount();
      await go('/campus/calendar');
      expect(find.text('Time zone: Pacific/Honolulu'), findsOneWidget);
      await tap(find.widgetWithText(ChoiceChip, 'Day'));
      expect(visible(), ['Date deadline']);
      await go('/personal/calendar');
      await tap(find.widgetWithText(ChoiceChip, 'Day'));
      expect(
        visible(),
        containsAll([
          'Personal deadline',
          'Personal reminder',
          'Personal block',
        ]),
      );
      expect(visible(), isNot(contains('Date deadline')));
      await tap(find.text('Find free time'));
      await hours('01:00', '04:00');
      await waitFor(find.text('01:00 – 02:00'));
      expect(find.text('03:00 – 04:00'), findsOneWidget);
      await tap(find.byTooltip('Close'));
      final oldRepository = container().read(calendarRepositoryProvider);
      await clients.auth.signOut();
      final second = await account('bob');
      await mount();
      await go('/campus/calendar');
      expect(find.text('No events in this period'), findsOneWidget);
      expect(visible(), isEmpty);
      await tap(find.text('Find free time'));
      await hours('09:00', '10:00');
      await waitFor(find.text('09:00 – 10:00'));
      await tap(find.byTooltip('Close'));

      // A free interval is only a proposal. Move a task in this account
      // without changing either its deadline or another commitment.
      DateTime at(int hour, [int minute = 0]) =>
          DateTime.utc(2026, 12, 3, hour, minute);
      final original = TaskDocument(
        metadata: second.newMetadata(),
        mode: TaskMode.campus,
        title: 'Prepare slides',
        startsAt: at(14),
        endsAt: at(14, 30),
        dueDate: '2026-12-04',
        estimatedMinutes: 15,
      );
      await second.create(DocumentCodecs.tasks, original);
      Future<TaskDocument> readTask() async =>
          (await second.read(DocumentCodecs.tasks, original.metadata.id))!;
      final before = await readTask();
      final stale = TaskSuggestion.forGap(
        await container()
            .read(calendarRepositoryProvider)
            .read(TaskMode.campus),
        TaskMode.campus,
        (start: at(15), end: at(16)),
        now,
      ).single;
      await tap(find.text('Find free time'));
      await hours('13:00', '14:00');
      await tap(find.text('Preview tasks'));
      await waitFor(find.text('Proposed time'));
      expect(find.textContaining('14:30 UTC+00:00'), findsOneWidget);
      expect(find.textContaining('13:30 UTC+00:00'), findsOneWidget);
      await tap(find.text('Cancel'));
      expect((await readTask()).metadata.updatedAt, before.metadata.updatedAt);
      await tap(find.text('Preview tasks'));
      final blocker = CalendarDocument(
        metadata: second.newMetadata(),
        mode: TaskMode.campus,
        title: 'Office hours',
        startsAt: at(13),
        endsAt: at(13, 15),
        timeZone: 'UTC',
      );
      await second.create(DocumentCodecs.calendar, blocker);
      await tap(find.text('Confirm move'));
      await waitFor(find.textContaining('task or schedule changed'));
      expect((await readTask()).metadata.updatedAt, before.metadata.updatedAt);
      await tap(find.widgetWithText(TextButton, 'Close'));
      await waitFor(find.text('13:15 – 14:00'));
      await tap(find.text('Preview tasks'));
      await waitFor(find.textContaining('13:45 UTC+00:00'));
      await tap(find.text('Confirm move'));
      await waitFor(find.text('Find free time'));
      expect(find.text('Review suggestion'), findsNothing);
      await mount();
      await go('/campus/calendar');
      final moved = await readTask();
      expect(moved.startsAt, at(13, 15));
      expect(moved.endsAt, at(13, 45));
      expect(moved.dueDate, original.dueDate);
      expect(moved.estimatedMinutes, original.estimatedMinutes);
      // Simulate a client that completed its availability check before
      // the confirmed move. The transaction must still reject its old task.
      await expectLater(
        container().read(taskRepositoryProvider).applySuggestion(stale),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
      expect((await readTask()).metadata.updatedAt, moved.metadata.updatedAt);
      final unchanged = (await second.read(
        DocumentCodecs.calendar,
        blocker.metadata.id,
      ))!;
      expect(unchanged.startsAt, blocker.startsAt);
      expect(unchanged.endsAt, blocker.endsAt);
      await expectLater(
        oldRepository.read(TaskMode.campus),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.unauthenticated,
          ),
        ),
      );
      await expectLater(
        clients.firestore
            .doc('users/$owner/calendarEvents/overnight')
            .get(const GetOptions(source: Source.server)),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
    },
  );
}
