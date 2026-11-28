import 'package:firebase_core/firebase_core.dart';

import 'app_config.dart';

enum FirebaseMode { disabled, emulator, live }

/// Public client settings, never Admin SDK credentials or service account keys.
class FirebaseConfig {
  const FirebaseConfig._(this.mode, this.environment, this.options, this.host);

  static const emulatorProjectId = 'demo-tarteeb';
  static const projects = {
    AppEnvironment.development: 'tarteeb-402-dev',
    AppEnvironment.production: 'tarteeb-402-prod',
  };

  final FirebaseMode mode;
  final AppEnvironment environment;
  final FirebaseOptions? options;
  final String host;

  factory FirebaseConfig.fromEnvironment(
    AppConfig app, {
    bool release = false,
  }) => FirebaseConfig.parse(
    app,
    mode: const String.fromEnvironment(
      'FIREBASE_MODE',
      defaultValue: 'disabled',
    ),
    projectId: const String.fromEnvironment('FIREBASE_PROJECT_ID'),
    appId: const String.fromEnvironment('FIREBASE_APP_ID'),
    apiKey: const String.fromEnvironment('FIREBASE_API_KEY'),
    senderId: const String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    packageName: const String.fromEnvironment('FIREBASE_ANDROID_PACKAGE_NAME'),
    host: const String.fromEnvironment(
      'FIREBASE_EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    ),
    release: release,
  );

  factory FirebaseConfig.parse(
    AppConfig app, {
    String mode = 'disabled',
    String projectId = '',
    String appId = '',
    String apiKey = '',
    String senderId = '',
    String packageName = '',
    String host = '10.0.2.2',
    bool release = false,
  }) {
    final selected = switch (mode) {
      'disabled' => FirebaseMode.disabled,
      'emulator' => FirebaseMode.emulator,
      'live' => FirebaseMode.live,
      _ => throw const FormatException('Unknown FIREBASE_MODE.'),
    };
    if (release && selected != FirebaseMode.live) {
      throw const FormatException(
        'Android release builds require live Firebase.',
      );
    }
    if (selected != FirebaseMode.live &&
        [
          projectId,
          appId,
          apiKey,
          senderId,
          packageName,
        ].any((v) => v.isNotEmpty)) {
      throw const FormatException(
        'Only live mode accepts Firebase credentials.',
      );
    }
    if (selected == FirebaseMode.emulator) {
      if (app.environment != AppEnvironment.development ||
          !['10.0.2.2', '127.0.0.1', 'localhost'].contains(host)) {
        throw const FormatException(
          'Emulators require development and a local host.',
        );
      }
    }
    FirebaseOptions? options;
    if (selected == FirebaseMode.live) {
      final expectedPackage = app.environment == AppEnvironment.development
          ? 'com.tarteeb.tarteeb.dev'
          : 'com.tarteeb.tarteeb';
      if (projectId != projects[app.environment] ||
          packageName != expectedPackage ||
          !RegExp(r'^\d+$').hasMatch(senderId) ||
          !RegExp('^1:$senderId:android:[a-fA-F0-9]+\$').hasMatch(appId) ||
          !RegExp(r'^AIza[\w-]{35}$').hasMatch(apiKey)) {
        throw const FormatException(
          'Firebase options do not match this environment.',
        );
      }
      options = FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: senderId,
        projectId: projectId,
      );
    }
    return FirebaseConfig._(selected, app.environment, options, host);
  }
}
