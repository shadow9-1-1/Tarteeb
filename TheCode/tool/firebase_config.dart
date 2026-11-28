import 'dart:convert';
import 'dart:io';

/// Convert Firebase's public Android SDK config into validated local defines.
void main(List<String> args) {
  if (args.length != 2 || !['development', 'production'].contains(args[0])) {
    stderr.writeln(
      'Usage: dart run tool/firebase_config.dart <development|production> <google-services.json>',
    );
    exitCode = 64;
    return;
  }
  try {
    final environment = args[0];
    final source =
        jsonDecode(File(args[1]).readAsStringSync()) as Map<String, dynamic>;
    if (source.containsKey('private_key') ||
        source['type'] == 'service_account') {
      throw const FormatException(
        'Service account files must never be used by the app.',
      );
    }
    final package = environment == 'development'
        ? 'com.tarteeb.tarteeb.dev'
        : 'com.tarteeb.tarteeb';
    final client = (source['client'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere(
          (c) =>
              c['client_info']['android_client_info']['package_name'] ==
              package,
        );
    final values = <String, String>{
      'APP_ENV': environment,
      'FIREBASE_MODE': 'live',
      'FIREBASE_PROJECT_ID': source['project_info']['project_id'] as String,
      'FIREBASE_APP_ID': client['client_info']['mobilesdk_app_id'] as String,
      'FIREBASE_API_KEY': client['api_key'][0]['current_key'] as String,
      'FIREBASE_MESSAGING_SENDER_ID':
          source['project_info']['project_number'] as String,
      'FIREBASE_ANDROID_PACKAGE_NAME': package,
    };
    final expectedProject = environment == 'development'
        ? 'tarteeb-402-dev'
        : 'tarteeb-402-prod';
    if (values['FIREBASE_PROJECT_ID'] != expectedProject ||
        values.values.any((value) => value.isEmpty)) {
      throw const FormatException('Wrong project or incomplete SDK config.');
    }
    final output = File('config/$environment.firebase.local.json');
    output.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(values)}\n',
    );
    stdout.writeln('Wrote validated public settings to ${output.path}');
  } on Object {
    stderr.writeln(
      'Invalid Android SDK config: check environment, project and package. No file written.',
    );
    exitCode = 65;
  }
}
