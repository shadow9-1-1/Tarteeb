import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/firebase/firebase_clients.dart';
import 'package:tarteeb/main.dart' as entry;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android bootstrap initializes and injects Firebase, Auth and Firestore',
    (tester) async {
      final environment = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(environment);
      expect(
        config.mode,
        isNot(FirebaseMode.disabled),
        reason: 'Use a Firebase define file.',
      );
      await entry.main().timeout(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.byType(TarteebApp), findsOneWidget);
      final clients = ProviderScope.containerOf(
        tester.element(find.byType(TarteebApp)),
      ).read(firebaseClientsProvider);
      expect(
        clients.app.options.projectId,
        config.mode == FirebaseMode.emulator
            ? FirebaseConfig.emulatorProjectId
            : FirebaseConfig.projects[environment.environment],
      );
      expect(clients.auth.app.name, clients.app.name);
      expect(clients.firestore.app.name, clients.app.name);
      await clients.auth.authStateChanges().first.timeout(
        const Duration(seconds: 15),
      );

      // A server-sourced denial proves connectivity and the deny-all baseline.
      await expectLater(
        clients.firestore
            .doc('_bootstrap/probe')
            .get(const GetOptions(source: Source.server))
            .timeout(const Duration(seconds: 30)),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );

      if (config.mode == FirebaseMode.emulator) {
        // Synthetic emulator-only account; never create a real user for a smoke test.
        final result = await clients.auth.signInAnonymously().timeout(
          const Duration(seconds: 15),
        );
        expect(result.user, isNotNull);
        await result.user!.delete();
        await clients.auth.signOut();
      }
      await clients.firestore.terminate();
      await clients.app.delete();
    },
  );
}
