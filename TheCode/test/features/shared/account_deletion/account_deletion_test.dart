import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/onboarding/application/default_mode_view_model.dart';
import 'package:tarteeb/features/shared/account_deletion/application/account_deletion_view_model.dart';
import 'package:tarteeb/features/shared/account_deletion/domain/account_deletion_repository.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/domain/focus_timer.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_account_settings_cache.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/account_settings_repository.dart';
import '../../../support/default_mode_repository.dart';
import '../../../support/focus.dart';
import '../../../support/navigation.dart';
import '../../../support/registration_backend.dart';
import '../../../support/reminders.dart';

class _Requests implements AccountDeletionRepository {
  int calls = 0;
  Completer<void>? gate;
  @override
  Future<void> enqueue({required String password}) async {
    calls++;
    await gate?.future;
    if (password != 'correct') {
      throw const DeletionFailure('Incorrect password.');
    }
  }
}

class _QueuedBackend extends MemoryRegistrationBackend {
  @override
  Future<bool> profileExists(String ownerId) async =>
      throw const DeletionPending();

  @override
  Future<void> ensureProfile(String ownerId) async =>
      throw const DeletionPending();
}

void main() {
  late ProviderContainer container;
  late AccountRegistrationRepository accounts;
  late MemoryRegistrationBackend backend;
  late _Requests requests;
  late PreferencesAccountSettingsCache cache;
  late MemoryFocusTimers timers;
  late MemoryReminders reminders;
  late FakeNotifications alarms;
  late String owner;
  AccountDeletionViewModel model() =>
      container.read(accountDeletionViewModelProvider.notifier);
  AccountDeletionState state() =>
      container.read(accountDeletionViewModelProvider);

  Future<void> prepare() async {
    mockNavigationPreferences();
    backend = MemoryRegistrationBackend();
    accounts = AccountRegistrationRepository(backend);
    await accounts.register(email: 'a@example.test', password: 'correct');
    owner = accounts.readyOwnerId!;
    requests = _Requests();
    cache = PreferencesAccountSettingsCache(namespace: 'test');
    timers = MemoryFocusTimers();
    reminders = MemoryReminders();
    alarms = FakeNotifications();
    final focus = FocusTimerViewModel(timers);
    final controller = ReminderController(reminders, alarms);
    container = ProviderContainer(
      overrides: [
        registrationRepositoryProvider.overrideWithValue(accounts),
        accountDeletionRepositoryProvider.overrideWithValue(requests),
        accountSettingsCacheProvider.overrideWithValue(cache),
        reminderControllerProvider.overrideWithValue(controller),
        focusTimerViewModelProvider.overrideWithValue(focus),
      ],
    );
    addTearDown(() async {
      container.dispose();
      focus.dispose();
      controller.dispose();
      accounts.dispose();
      await backend.changes.close();
    });
  }

  test(
    'queued accounts cannot restore or recreate a profile through sign-in',
    () async {
      final locked = _QueuedBackend()
        ..owner = 'alice'
        ..accounts['a@example.test'] = ('alice', 'correct');
      final session = AccountRegistrationRepository(locked);
      addTearDown(() async {
        session.dispose();
        await locked.changes.close();
      });
      await session.restoreSession();
      expect(session.readyOwnerId, isNull);
      expect(session.needsProfile, isFalse);
      expect(locked.owner, isNull);
      await expectLater(
        session.signIn(email: 'a@example.test', password: 'correct'),
        throwsA(
          isA<RegistrationFailure>().having(
            (error) => error.message,
            'message',
            DeletionPending.message,
          ),
        ),
      );
      expect(session.readyOwnerId, isNull);
      expect(locked.owner, isNull);
      expect(locked.profiles, isEmpty);
    },
  );

  group('view model', () {
    setUp(prepare);
    test(
      'requires a ready account, explicit consent and a bounded password',
      () async {
        await model().submit(password: 'correct', confirmed: false);
        expect(state().message, contains('Confirm'));
        await model().submit(password: '', confirmed: true);
        expect(state().message, contains('password'));
        await model().submit(password: 'x' * 4097, confirmed: true);
        await accounts.signOut();
        await model().submit(password: 'correct', confirmed: true);
        expect(state().queued, isFalse);
        expect(requests.calls, 0);
      },
    );

    test(
      'failure and duplicate taps cannot sign out or remove local data',
      () async {
        await cache.write(owner, const AppSettings());
        requests.gate = Completer<void>();
        final first = model().submit(password: 'wrong', confirmed: true);
        expect(state().busy, isTrue);
        await model().submit(password: 'correct', confirmed: true);
        requests.gate!.complete();
        await first;
        expect(requests.calls, 1);
        expect(state().status, DeletionStatus.failed);
        expect(await cache.read(owner), isNotNull);
        expect(accounts.readyOwnerId, owner);
      },
    );

    test(
      'server receipt locks the session and cleans only the submitting owner',
      () async {
        for (final uid in [owner, 'other']) {
          await cache.write(uid, const AppSettings());
          await timers.save(
            FocusTimer.start(
              owner: uid,
              mode: TaskMode.personal,
              phase: FocusPhase.focus,
              settings: FocusSettings.defaults,
              now: reminderNow,
            ),
          );
          final id = await reminders.allocateId();
          await reminders.save(
            Reminder(owner: uid, source: reminderSource, alarmId: id),
          );
          await alarms.schedule(id, reminderNow, 'alarm');
        }
        await model().submit(password: 'correct', confirmed: true);
        expect(state().queued, isTrue);
        expect(accounts.readyOwnerId, isNull);
        expect(backend.signOuts, 1);
        expect(await cache.read(owner), isNull);
        expect(await cache.read('other'), isNotNull);
        expect(timers.records.keys, ['other']);
        expect((await reminders.read(owner)), isEmpty);
        expect((await reminders.read('other')), hasLength(1));
        expect(alarms.alarms.keys, [2]);
        await accounts.register(email: 'b@example.test', password: 'another');
        expect(state().status, DeletionStatus.idle);
      },
    );

    test(
      'cleanup and sign-out failures preserve the receipt and never resubmit',
      () async {
        backend.signOutError = StateError('private');
        timers.failWrite = true;
        await model().submit(password: 'correct', confirmed: true);
        expect(accounts.logoutRequired, isTrue);
        expect(accounts.readyOwnerId, isNull);
        expect(state().queued, isTrue);
        expect(state().message, contains('Retry'));
        timers.failWrite = false;
        await model().retryCleanup();
        expect(state().message, isNull);
        await model().submit(password: 'correct', confirmed: true);
        expect(requests.calls, 1);
      },
    );

    test('an old response cannot sign out a new session', () async {
      requests.gate = Completer<void>();
      final pending = model().submit(password: 'correct', confirmed: true);
      await accounts.signOut();
      await accounts.register(email: 'b@example.test', password: 'another');
      requests.gate!.complete();
      await pending;
      expect(accounts.readyOwnerId, isNotNull);
      expect(accounts.readyOwnerId, isNot(owner));
      expect(state().queued, isFalse);
      expect(backend.signOuts, 1);
    });
  });

  testWidgets(
    'Preferences cancel, validation, retry and queued receipt after sign-out',
    (tester) async {
      await prepare();
      final modes = MemoryDefaultModeRepository(accounts: accounts)
        ..modes[owner] = TaskMode.campus;
      final settings = MemoryAccountSettingsRepository(accounts: accounts);
      final preferences = AccountSettingsViewModel(settings);
      final navigation = NavigationController(
        auth: RegisteredAuthSession(accounts),
        store: MemoryNavigationStore(),
        defaultMode: DefaultModeViewModel(modes),
        preferences: preferences,
      );
      addTearDown(() async {
        navigation.dispose();
        navigation.auth.dispose();
        preferences.dispose();
        await modes.sessions.close();
        await settings.sessions.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TarteebApp(
            navigation: navigation,
            initialLocation: '/preferences',
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String text) => tapVisible(tester, find.text(text));
      await tap('Delete account');
      expect(find.text('Delete your account?'), findsOneWidget);
      await tap('Permanently delete account');
      expect(requests.calls, 0);
      await tap('Cancel');
      expect(requests.calls, 0);
      await tap('Delete account');
      await tap('I understand this cannot be undone.');
      await tap('Permanently delete account');
      expect(find.text('Enter your password.'), findsOneWidget);
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(field, 'wrong');
      await tap('Permanently delete account');
      expect(find.text('Incorrect password.'), findsOneWidget);
      expect(tester.widget<TextFormField>(field).controller!.text, isEmpty);
      await tester.enterText(field, 'correct');
      await tap('Permanently delete account');
      expect(find.text('Account deletion queued'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(accounts.readyOwnerId, isNull);
      expect(requests.calls, 2);
      expect(state().message, isNull);
      expect(state().cleaning, isFalse);
      await tap('Dismiss');
      expect(find.text('Account deletion queued'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
