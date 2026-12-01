import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/data/firebase_registration_backend.dart';
import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('FR-S01 real Auth registration persists isolated profiles', (
    tester,
  ) async {
    final config = FirebaseConfig.fromEnvironment(
      AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      ),
    );
    if (config.mode != FirebaseMode.emulator) {
      throw StateError(
        'Registration tests require config/emulator.json; live projects are forbidden.',
      );
    }
    final clients = (await initializeFirebase(config))!;
    final repository = AccountRegistrationRepository(
      FirebaseRegistrationBackend(
        auth: clients.auth,
        firestore: clients.firestore,
      ),
    );
    final emails = <String>[];
    const password = 'Emulator-registration-only-123!';
    addTearDown(() async {
      repository.dispose();
      for (final email in emails) {
        await clients.auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        await clients.auth.currentUser!.delete();
      }
      await clients.auth.signOut();
      // Profiles intentionally remain in this disposable emulator: rules forbid hard deletion.
    });
    await clients.auth.signOut();
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final aliceEmail = 'registration-a-$suffix@example.test';
    await expectLater(
      repository.register(email: 'invalid', password: 'short'),
      throwsA(isA<RegistrationFailure>()),
    );
    expect(clients.auth.currentUser, isNull);
    await repository.register(email: ' $aliceEmail ', password: password);
    emails.add(aliceEmail);
    final alice = repository.readyOwnerId!;
    final aliceRef = clients.firestore.doc('users/$alice');
    final first = (await aliceRef.get(const GetOptions(source: Source.server)))
        .data()!;
    expect(first['ownerId'], alice);
    expect(first['createdAt'], isA<Timestamp>());
    expect(first.containsKey('password'), isFalse);
    expect(first.containsKey('email'), isFalse);
    await repository.completeProfile();
    expect(
      (await aliceRef.get(const GetOptions(source: Source.server))).data(),
      first,
    );
    await repository.signOut();
    await expectLater(
      repository.register(email: aliceEmail, password: password),
      throwsA(isA<RegistrationFailure>()),
    );
    expect(repository.readyOwnerId, isNull);
    final bobEmail = 'registration-b-$suffix@example.test';
    await repository.register(email: bobEmail, password: password);
    emails.add(bobEmail);
    final bob = repository.readyOwnerId!;
    expect(bob, isNot(alice));
    expect(
      (await clients.firestore.doc('users/$bob').get()).data()!['ownerId'],
      bob,
    );
    final denied = throwsA(
      isA<FirebaseException>().having(
        (e) => e.code,
        'code',
        'permission-denied',
      ),
    );
    await expectLater(
      aliceRef.get(const GetOptions(source: Source.server)),
      denied,
    );
    final validUpdate = {
      'displayName': 'Updated name',
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await clients.firestore.doc('users/$bob').update(validUpdate);
    await expectLater(aliceRef.update(validUpdate), denied);
    await expectLater(clients.firestore.collection('users').get(), denied);
    await repository.signOut();
    await expectLater(
      clients.firestore
          .doc('users/$bob')
          .get(const GetOptions(source: Source.server)),
      denied,
    );
    await clients.auth.signInWithEmailAndPassword(
      email: aliceEmail,
      password: password,
    );
    await repository.restoreSession();
    expect(repository.readyOwnerId, alice);
    expect(
      (await aliceRef.get(const GetOptions(source: Source.server))).data(),
      first,
    );
  });
}
