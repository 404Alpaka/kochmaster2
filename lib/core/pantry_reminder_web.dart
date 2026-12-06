import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'pantry_reminder_model.dart';

Future<bool> requestPantryReminderPermission() async {
  try {
    return (await web.Notification.requestPermission().toDart).toDart ==
        'granted';
  } catch (_) {
    return false;
  }
}

Future<void> schedulePantryReminders(
  List<PantryReminderNotice> notices,
) async {}
Future<void> showOpenAppPantryReminder(String body) async {
  try {
    if (web.Notification.permission != 'granted') return;
    final registration = await web.window.navigator.serviceWorker
        .getRegistration()
        .toDart;
    final options = web.NotificationOptions(
      body: body,
      tag: 'mise-pantry-expiry',
    );
    if (registration != null) {
      await registration
          .showNotification('Vorrat rechtzeitig verwenden', options)
          .toDart;
    } else {
      web.Notification('Vorrat rechtzeitig verwenden', options);
    }
  } catch (_) {
    /* Reminder card also works without browser notifications. */
  }
}

Future<void> showOpenAppHouseholdNotice(
  String id,
  String title,
  String body,
) async {
  try {
    if (web.Notification.permission != 'granted') return;
    final registration = await web.window.navigator.serviceWorker
        .getRegistration()
        .toDart;
    final options = web.NotificationOptions(
      body: body,
      tag: 'mise-household-$id',
    );
    if (registration != null) {
      await registration.showNotification(title, options).toDart;
    } else {
      web.Notification(title, options);
    }
  } catch (_) {
    /* The durable in-app inbox remains available. */
  }
}
