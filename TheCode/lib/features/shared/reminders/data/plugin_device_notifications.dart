import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../settings/domain/profile_preferences.dart';
import '../domain/reminder.dart';

class PluginDeviceNotifications implements DeviceNotifications {
  PluginDeviceNotifications({FlutterLocalNotificationsPlugin? plugin})
    : plugin = plugin ?? FlutterLocalNotificationsPlugin();
  final FlutterLocalNotificationsPlugin plugin;
  bool _initialized = false;
  @override
  bool get supported =>
      !kIsWeb &&
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform);
  Future<void> _initialize() async {
    if (_initialized || !supported) return;
    ProfilePreferences.validTimeZone('UTC');
    final result = await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    if (result != true) throw StateError('Device notifications unavailable.');
    _initialized = true;
  }

  @override
  Future<bool> permission({bool request = false}) async {
    if (!supported) return false;
    await _initialize();
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return (request
              ? await android.requestNotificationsPermission()
              : await android.areNotificationsEnabled()) ??
          false;
    }
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()!;
    return request
        ? (await ios.requestPermissions(
                alert: true,
                sound: true,
                badge: false,
              ) ??
              false)
        : (await ios.checkPermissions())?.isEnabled ?? false;
  }

  @override
  Future<Map<int, String>> pending() async {
    if (!supported) return {};
    await _initialize();
    return {
      for (final n in await plugin.pendingNotificationRequests())
        n.id: n.payload ?? '',
    };
  }

  @override
  Future<void> schedule(int id, DateTime at, String fingerprint) async {
    if (!supported) {
      throw UnsupportedError('Local reminders require Android or iOS.');
    }
    await _initialize();
    await plugin.zonedSchedule(
      id: id,
      title: 'Tarteeb reminder',
      body: 'You have an upcoming task or event. Open Tarteeb to view it.',
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'planning_reminders_v1',
          'Planning reminders',
          channelDescription: 'Reminders you schedule for tasks and events',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          visibility: NotificationVisibility.private,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: fingerprint,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (!supported) return;
    await _initialize();
    await plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    if (!supported) return;
    await _initialize();
    await plugin.cancelAll();
  }
}
