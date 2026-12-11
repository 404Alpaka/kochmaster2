import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'pantry_reminder_model.dart';

final _plugin = FlutterLocalNotificationsPlugin();
bool _ready = false;
bool get _supported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
Future<bool> _initialize() async {
  if (!_supported) return false;
  if (!_ready) {
    _ready =
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher'),
            iOS: DarwinInitializationSettings(
              requestAlertPermission: false,
              requestBadgePermission: false,
              requestSoundPermission: false,
            ),
          ),
        ) ==
        true;
  }
  return _ready;
}

Future<bool> requestPantryReminderPermission() async {
  try {
    if (!await _initialize()) return false;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: false, sound: true) ??
        false;
  } catch (_) {
    return false;
  }
}

Future<void> schedulePantryReminders(List<PantryReminderNotice> notices) async {
  if (!_supported) return;
  try {
    if (!await _initialize()) return;
    final pending = await _plugin.pendingNotificationRequests();
    for (final item in pending.where((e) => e.id >= 200000 && e.id < 200030)) {
      await _plugin.cancel(id: item.id);
    }
    for (final notice in notices) {
      await _plugin.zonedSchedule(
        id: notice.id,
        title: 'Vorrat rechtzeitig verwenden',
        body: notice.body,
        scheduledDate: tz.TZDateTime.from(notice.date, tz.UTC),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'mise_pantry_expiry',
            'Vorrat & Haltbarkeit',
            channelDescription:
                'Erinnerungen an eingetragene Haltbarkeitsdaten',
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    }
  } catch (_) {
    /* The in-app reminder remains available when the OS rejects scheduling. */
  }
}

Future<void> showOpenAppPantryReminder(String body) async {}

Future<void> showOpenAppHouseholdNotice(
  String id,
  String title,
  String body,
) async {
  try {
    if (!await _initialize()) return;
    await _plugin.show(
      id: 1000000 + (id.hashCode & 0x7ffffff),
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'mise_household_changes',
          'Änderungen im Haushalt',
          channelDescription:
              'Meldungen über gemeinsame Wochenpläne und Rezepte',
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  } catch (_) {
    /* The durable in-app inbox remains available. */
  }
}
