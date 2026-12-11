import 'pantry_reminders.dart';
import 'pantry_reminder_native.dart'
    if (dart.library.js_interop) 'pantry_reminder_web.dart'
    as platform;

class HouseholdDeviceNotices {
  static Future<bool> requestPermission() =>
      PantryReminders.requestPermission();
  static Future<void> show(String id, String title, String body) =>
      platform.showOpenAppHouseholdNotice(id, title, body);
}
