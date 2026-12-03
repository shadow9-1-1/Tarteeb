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
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_screen.dart';
import 'package:tarteeb/features/shared/calendar/presentation/calendar_views.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/domain/profile_preferences.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S12 persisted calendar views, timezone dates and owner isolation',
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

      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await tester.pumpAndSettle();
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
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
      final oldRepository = container().read(calendarRepositoryProvider);
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/campus/calendar');
      expect(find.text('No events in this period'), findsOneWidget);
      expect(visible(), isEmpty);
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
