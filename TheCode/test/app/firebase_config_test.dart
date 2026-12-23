import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';

void main() {
  const development = AppConfig(AppEnvironment.development);
  const production = AppConfig(AppEnvironment.production);
  final key = 'AIza${List.filled(35, 'a').join()}';

  test(
    'Android production reads validated local options without flags',
    () async {
      final settings = {
        'APP_ENV': 'production',
        'FIREBASE_MODE': 'live',
        'FIREBASE_PROJECT_ID': 'tarteeb-402-prod',
        'FIREBASE_APP_ID': '1:123:android:abc',
        'FIREBASE_MESSAGING_SENDER_ID': '123',
        'FIREBASE_API_KEY': key,
        'FIREBASE_ANDROID_PACKAGE_NAME': 'com.tarteeb.tarteeb',
      };
      for (final release in [false, true]) {
        Future<FirebaseConfig> read(String? json) => FirebaseConfig.forAndroid(
          production,
          release: release,
          readProductionOptions: () async => json,
        );
        final config = await read(jsonEncode(settings));
        expect(config.mode, FirebaseMode.live);
        expect(config.options!.projectId, 'tarteeb-402-prod');
        for (final invalid in [
          null,
          '{}',
          jsonEncode({...settings, 'FIREBASE_PROJECT_ID': 'tarteeb-402-dev'}),
          jsonEncode({...settings, 'FIREBASE_MODE': 'disabled'}),
          jsonEncode({...settings, 'FIREBASE_API_KEY': ''}),
        ]) {
          await expectLater(read(invalid), throwsFormatException);
        }
      }
    },
  );

  test('development never reads production options', () async {
    final config = await FirebaseConfig.forAndroid(
      development,
      release: false,
      readProductionOptions: () async => fail('Unexpected production lookup'),
    );
    expect(config.mode, FirebaseMode.disabled);
  });

  FirebaseConfig live({
    AppConfig app = development,
    String project = 'tarteeb-402-dev',
    String package = 'com.tarteeb.tarteeb.dev',
    String id = '1:123:android:abc',
    bool release = false,
  }) => FirebaseConfig.parse(
    app,
    mode: 'live',
    projectId: project,
    packageName: package,
    appId: id,
    apiKey: key,
    senderId: '123',
    release: release,
  );

  test('valid live settings resolve to the selected dedicated project', () {
    expect(live().options!.projectId, 'tarteeb-402-dev');
    expect(
      live(
        app: production,
        project: 'tarteeb-402-prod',
        package: 'com.tarteeb.tarteeb',
        release: true,
      ).options!.projectId,
      'tarteeb-402-prod',
    );
  });

  test(
    'cross-environment, wrong package and incomplete live config fail closed',
    () {
      expect(() => live(app: production), throwsFormatException);
      expect(() => live(package: 'com.tarteeb.tarteeb'), throwsFormatException);
      expect(() => live(project: 'unrelated-project'), throwsFormatException);
      expect(() => live(id: '1:456:android:abc'), throwsFormatException);
      expect(
        () => FirebaseConfig.parse(development, mode: 'live'),
        throwsFormatException,
      );
      expect(
        () => FirebaseConfig.parse(development, mode: 'typo'),
        throwsFormatException,
      );
    },
  );

  test('emulator requires development, local host and no live credentials', () {
    expect(FirebaseConfig.parse(development, mode: 'emulator').options, isNull);
    expect(
      () => FirebaseConfig.parse(production, mode: 'emulator'),
      throwsFormatException,
    );
    expect(
      () => FirebaseConfig.parse(
        development,
        mode: 'emulator',
        host: 'example.com',
      ),
      throwsFormatException,
    );
    expect(
      () => FirebaseConfig.parse(
        development,
        mode: 'emulator',
        projectId: 'tarteeb-402-dev',
      ),
      throwsFormatException,
    );
    expect(
      () => FirebaseConfig.parse(development, apiKey: key),
      throwsFormatException,
    );
  });

  test('Android release cannot silently use offline or emulator mode', () {
    expect(
      () => FirebaseConfig.parse(production, release: true),
      throwsFormatException,
    );
    expect(
      () => FirebaseConfig.parse(development, mode: 'emulator', release: true),
      throwsFormatException,
    );
    expect(live(release: true).mode, FirebaseMode.live);
  });
}
