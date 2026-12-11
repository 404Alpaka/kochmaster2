import 'package:flutter/foundation.dart';

import 'local_store.dart';
import 'pantry_reminder_model.dart';
import 'pantry_reminder_native.dart'
    if (dart.library.js_interop) 'pantry_reminder_web.dart'
    as platform;

List<PantryReminderNotice> pantryReminderSchedule(
  List<Map<String, dynamic>> pantry,
  DateTime now,
) {
  final result = <PantryReminderNotice>[];
  for (var day = 0; day < 30; day++) {
    final at = DateTime(now.year, now.month, now.day + day, 9);
    if (!at.isAfter(now)) continue;
    final date = DateTime.utc(at.year, at.month, at.day);
    final names = <String>{};
    for (final item in pantry) {
      final expires = DateTime.tryParse(item['expires'] as String? ?? '');
      if (expires == null) continue;
      final delta = DateTime.utc(
        expires.year,
        expires.month,
        expires.day,
      ).difference(date).inDays;
      if (delta >= 0 && delta <= 2 && item['name'] is String) {
        names.add(item['name'] as String);
      }
    }
    if (names.isNotEmpty) {
      result.add(
        PantryReminderNotice(
          200000 + day,
          at,
          '${names.take(4).join(', ')}${names.length > 4 ? ' und weitere Lebensmittel' : ''}: eingetragene Haltbarkeit bald erreicht. Bestand prüfen und ein passendes Rezept auswählen.',
        ),
      );
    }
  }
  return result;
}

class PantryReminders {
  static Future<void> _tail = Future.value();
  static Future<bool> requestPermission() =>
      platform.requestPantryReminderPermission();
  static Future<void> sync(
    String scope,
    List<Map<String, dynamic>> pantry,
    bool enabled,
  ) {
    if (!enabled && LocalStore.instance.read('mise-pantry-scheduled') != '1') {
      return Future.value();
    }
    final snapshot = pantry.map((e) => Map<String, dynamic>.from(e)).toList();
    return _tail = _tail.catchError((_) {}).then((_) async {
      final now = DateTime.now();
      final hadScheduled =
          LocalStore.instance.read('mise-pantry-scheduled') == '1';
      if (!enabled && !hadScheduled) return;
      await platform.schedulePantryReminders(
        enabled ? pantryReminderSchedule(snapshot, now) : [],
      );
      LocalStore.instance.writeLater(
        'mise-pantry-scheduled',
        enabled ? '1' : null,
      );
      if (!enabled || !kIsWeb) return;
      final today = DateTime(now.year, now.month, now.day);
      final notices = pantryReminderSchedule(snapshot, today);
      if (notices.isEmpty || notices.first.date.day != today.day) return;
      final marker = 'mise-pantry-notice:$scope';
      final date = '${today.year}-${today.month}-${today.day}';
      if (LocalStore.instance.read(marker) == date) return;
      await platform.showOpenAppPantryReminder(notices.first.body);
      LocalStore.instance.writeLater(marker, date);
    });
  }
}
