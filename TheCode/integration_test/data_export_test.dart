import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/reminders/data/preferences_reminder_repository.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'FR-S23 saves both modes and archives for only the active account',
    (tester) async {
      final app = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(app);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError('Export tests require disposable Firebase emulators.');
      }
      final clients = (await initializeFirebase(config))!;
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Export-only-123!';
      final reminders = PreferencesReminderRepository(
        namespace: app.environment.name,
      );
      final output = File('${Directory.systemTemp.path}/export-$suffix.json');
      const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final messenger = tester.binding.defaultBinaryMessenger;
      // Substitute only the system dialog. Exercise the real file-picker adapter.
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'save');
        expect(call.arguments['fileName'], matches(r'^tarteeb-\d+\.json$'));
        expect(call.arguments['fileType'], 'application/json');
        await output.writeAsBytes(
          call.arguments['bytes'] as Uint8List,
          flush: true,
        );
        return output.uri.toString();
      });
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await clients.auth.signOut();
        if (await output.exists()) await output.delete();
      });

      Future<OwnerDocumentStore> account(String name, TaskMode mode) async {
        await clients.auth.signOut();
        await clients.auth.createUserWithEmailAndPassword(
          email: 'export-$name-$suffix@example.test',
          password: password,
        );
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
            defaultMode: mode,
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<Map<String, dynamic>> export() async {
        await tester.pumpWidget(createApp(app, firebase: clients));
        await tester.pumpAndSettle();
        await tap(find.byTooltip('Preferences'));
        await tap(find.text('Export my data'));
        await tap(find.text('Save JSON file'));
        expect(find.text('JSON file saved.'), findsOneWidget);
        await tap(find.byTooltip('Back'));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final encoded = await output.readAsString();
        expect(encoded, isNot(contains(password)));
        return jsonDecode(encoded) as Map<String, dynamic>;
      }

      final store = await account('alice', TaskMode.campus);
      final owner = store.ownerId;
      for (final mode in TaskMode.values) {
        await store.create(
          DocumentCodecs.tasks,
          TaskDocument(
            metadata: DocumentMetadata(id: mode.name, ownerId: owner),
            mode: mode,
            title: 'مراجعة 📚',
            archived: mode == TaskMode.personal,
            dueDate: '2026-12-01',
          ),
        );
      }
      await store.create(
        DocumentCodecs.habits,
        HabitDocument(
          metadata: DocumentMetadata(id: 'reading', ownerId: owner),
          title: 'Read',
          weekdays: [2],
          timeZone: 'UTC',
          startDate: '2024-01-02',
        ),
      );
      await clients.firestore
          .doc('users/$owner/habits/reading/completions/2024-01-02')
          .set({
            'ownerId': owner,
            'habitId': 'reading',
            'mode': 'personal',
            'date': '2024-01-02',
            'timeZone': 'UTC',
            'completed': true,
            'schemaVersion': 1,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
      const source = ReminderSource(
        mode: TaskMode.campus,
        kind: CalendarEntryKind.task,
        id: 'campus',
      );
      await reminders.save(
        Reminder(
          owner: owner,
          source: source,
          alarmId: await reminders.allocateId(),
        ),
      );
      addTearDown(() => reminders.delete(owner, source.key));
      final data = await export();
      expect(data['formatVersion'], 1);
      expect(DateTime.parse(data['exportedAt'] as String).isUtc, isTrue);
      expect(data['profile']['id'], owner);
      expect(data['email'], clients.auth.currentUser!.email);
      for (final kind in DocumentKind.values.where(
        (kind) => kind != DocumentKind.user,
      )) {
        expect(data[kind.collection], isList);
      }
      expect(data['tasks'], hasLength(2));
      for (final row in data['tasks'] as List) {
        final id = row.remove('id') as String;
        final task = DocumentCodecs.tasks.fromJson(id, owner, row);
        expect(task.title, 'مراجعة 📚');
        expect(task.mode!.name, id);
        expect(task.archived, id == 'personal');
      }
      expect(data['habits'].single['completions'].single['completed'], true);
      expect(data['deviceReminders'].single['source'], source.toJson());
      await output.delete();

      final bob = await account('bob', TaskMode.personal);
      final empty = await export();
      expect(empty['profile']['id'], bob.ownerId);
      expect(empty['tasks'], isEmpty);
      expect(empty['habits'], isEmpty);
      expect(empty['deviceReminders'], isEmpty);
      expect(jsonEncode(empty), isNot(contains(owner)));
    },
  );
}
