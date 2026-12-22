import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/data_export/application/data_export_view_model.dart';
import 'package:tarteeb/features/shared/data_export/data/firebase_data_export_repository.dart';
import 'package:tarteeb/features/shared/data_export/domain/data_export_repository.dart';
import 'package:tarteeb/features/shared/data_export/presentation/data_export_section.dart';

class _Repository implements DataExportRepository {
  @override
  bool isCurrent = true;
  int calls = 0;
  late bool Function() wasCancelled;
  Future<Uint8List> Function() read = () async =>
      Uint8List.fromList([123, 125]);

  @override
  Future<Uint8List> prepare({required bool Function() cancelled}) {
    calls++;
    wasCancelled = cancelled;
    return read();
  }
}

void main() {
  test('nested history preserves undo and UTC times and rejects unexpected fields or paths', () {
    final stamp = Timestamp.fromDate(DateTime.utc(2025));
    final data = {
      'ownerId': 'a',
      'habitId': 'walk',
      'mode': 'personal',
      'date': '2025-01-01',
      'timeZone': 'UTC',
      'completed': false,
      'schemaVersion': 1,
      'createdAt': stamp,
      'updatedAt': stamp,
    };
    Map<String, dynamic> encode(Map<String, dynamic> changes) =>
        completionJson('a', 'walk', '2025-01-01', {...data, ...changes});
    expect(encode({})['completed'], false);
    expect(encode({})['updatedAt'], '2025-01-01T00:00:00.000Z');
    for (final change in [
      {'ownerId': 'b'},
      {'habitId': 'run'},
      {'date': '2025-02-30'},
      {'mode': 'campus'},
      {'secret': 'private'},
      {'updatedAt': null},
      {'completed': 1},
      {'timeZone': 'bad-zone'},
    ]) {
      expect(() => encode(change), throwsFormatException);
    }
  });

  late _Repository repository;
  late ProviderContainer container;
  late DataExportViewModel model;
  late ProviderSubscription<DataExportState> subscription;
  final provider = dataExportViewModelProvider;
  int saves = 0;
  late SaveExport destination;

  setUp(() {
    repository = _Repository();
    saves = 0;
    destination = (bytes) async => ExportResult.saved;
    container = ProviderContainer.test(
      overrides: [
        dataExportRepositoryProvider.overrideWithValue(repository),
        saveExportProvider.overrideWithValue((bytes) {
          saves++;
          expect(bytes, [123, 125]);
          return destination(bytes);
        }),
      ],
    );
    subscription = container.listen(provider, (_, _) {});
    model = container.read(provider.notifier);
  });

  test(
    'cancellation invalidates a pending read even after another prepare',
    () async {
      final pending = Completer<Uint8List>();
      repository.read = () => pending.future;
      final first = model.prepare();
      await model.prepare();
      await model.save();
      expect(saves, 0);
      expect(repository.calls, 1);
      model.cancel();
      expect(repository.wasCancelled(), isTrue);
      repository.read = () async => Uint8List.fromList([123, 125]);
      await model.prepare();
      pending.complete(Uint8List(0));
      await first;
      expect(container.read(provider).status, ExportStatus.ready);
      await model.save();
      expect(saves, 1);
    },
  );

  test('revoked login cannot hand a prepared file to the picker', () async {
    await model.prepare();
    repository.isCurrent = false;
    await model.save();
    expect(saves, 0);
    expect(container.read(provider).failure?.kind, FailureKind.unauthenticated);
  });

  test(
    'a revoked session prevents preparation and invalidates an in-flight read',
    () async {
      repository.isCurrent = false;
      await model.prepare();
      expect(repository.calls, 0);
      repository.isCurrent = true;
      final pending = Completer<Uint8List>();
      repository.read = () => pending.future;
      final preparing = model.prepare();
      repository.isCurrent = false;
      pending.complete(Uint8List.fromList([123, 125]));
      await preparing;
      expect(
        container.read(provider).failure?.kind,
        FailureKind.unauthenticated,
      );
      await model.save();
      expect(saves, 0);
    },
  );

  test(
    'leaving Preferences drops the prepared file before returning',
    () async {
      await model.prepare();
      expect(container.read(provider).status, ExportStatus.ready);
      subscription.close();
      await container.pump();
      expect(repository.wasCancelled(), isTrue);
      final reopened = container.listen(provider, (_, _) {});
      expect(reopened.read().status, ExportStatus.idle);
      await container.read(provider.notifier).save();
      expect(saves, 0);
    },
  );

  test(
    'a late save cannot publish success after session replacement',
    () async {
      final picker = Completer<ExportResult>();
      destination = (_) => picker.future;
      await model.prepare();
      final saving = model.save();
      await model.save();
      expect(saves, 1);
      expect(container.read(provider).status, ExportStatus.saving);
      container.invalidate(provider);
      expect(container.read(provider).status, ExportStatus.idle);
      picker.complete(ExportResult.saved);
      await saving;
      expect(container.read(provider).status, ExportStatus.idle);
    },
  );

  test('an invalid payload is never offered for saving', () async {
    repository.read = () async => Uint8List(0);
    await model.prepare();
    await model.save();
    expect(container.read(provider).failure?.kind, FailureKind.invalidData);
    expect(saves, 0);
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: DataExportSection()),
          ),
        ),
      ),
    );
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'explains privacy and distinguishes cancellation, download and confirmed save',
    (tester) async {
      await mount(tester);
      expect(find.textContaining('unencrypted'), findsOneWidget);
      await press(tester, 'Export my data');
      expect(saves, 0);
      await press(tester, 'Cancel export');
      expect(saves, 0);
      for (final entry in {
        ExportResult.cancelled: 'Export cancelled.',
        ExportResult.downloadRequested:
            'Download requested. Check your browser’s downloads.',
        ExportResult.saved: 'JSON file saved.',
      }.entries) {
        destination = (_) async => entry.key;
        await press(tester, 'Export my data');
        await press(tester, 'Save JSON file');
        expect(find.text(entry.value), findsOneWidget);
      }
      expect(saves, 3);
    },
  );

  testWidgets(
    'shows pending reads, safe failures and retries with fresh data',
    (tester) async {
      final pending = Completer<Uint8List>();
      repository.read = () => pending.future;
      await mount(tester);
      await tester.tap(find.text('Export my data'));
      await tester.pump();
      expect(find.text('Preparing export'), findsOneWidget);
      pending.completeError(const RepositoryFailure(FailureKind.network));
      await tester.pumpAndSettle();
      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(saves, 0);
      repository.read = () async => Uint8List.fromList([123, 125]);
      await press(tester, 'Retry');
      destination = (_) async => throw StateError('sensitive-path');
      await press(tester, 'Save JSON file');
      expect(find.textContaining('sensitive-path'), findsNothing);
      expect(find.textContaining('Could not confirm'), findsOneWidget);
      await press(tester, 'Retry');
      expect(repository.calls, 3);
      expect(saves, 1);
    },
  );

  testWidgets('unconfigured previews have no export control', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: DataExportSection()));
    expect(find.text('Export my data'), findsNothing);
  });
}
