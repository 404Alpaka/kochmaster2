import '../../meal_planning/domain/cooking_timer.dart';

class MenuNamedTimer {
  MenuNamedTimer(this.label, this.timer);
  final String label;
  final CookingTimer timer;
  Map<String, dynamic> toJson() => {
    'label': label,
    ...timer.toJson(),
    'deadline': timer.deadline?.toUtc().toIso8601String(),
  };
  factory MenuNamedTimer.fromJson(Map<String, dynamic> data) {
    final label = data['label'] as String;
    final timer = CookingTimer.fromJson(data);
    if (label.trim().isEmpty ||
        label.length > 120 ||
        timer.seconds > 86400 ||
        timer.pausedSeconds > 86400) {
      throw const FormatException('Ungültiger Menütimer');
    }
    return MenuNamedTimer(label, timer);
  }
}

class MenuCookingProgress {
  MenuCookingProgress(this.signature);
  final String signature;
  final completed = <String>{};
  final timers = <String, MenuNamedTimer>{};
  Map<String, dynamic> toJson() => {
    'version': 1,
    'signature': signature,
    'completed': completed.toList(),
    'timers': {for (final e in timers.entries) e.key: e.value.toJson()},
  };
  factory MenuCookingProgress.fromJson(Map<String, dynamic> data) {
    if (data['version'] != 1) {
      throw const FormatException('Unbekannter Kochfortschritt');
    }
    final result = MenuCookingProgress(data['signature'] as String);
    result.completed.addAll((data['completed'] as List).cast<String>());
    for (final entry in (data['timers'] as Map).entries) {
      result.timers[entry.key as String] = MenuNamedTimer.fromJson(
        Map<String, dynamic>.from(entry.value as Map),
      );
    }
    if (result.timers.length > 24 || result.completed.length > 12) {
      throw const FormatException('Ungültiger Kochfortschritt');
    }
    return result;
  }

  /// Mark an elapsed timer once. Completion of a recipe step stays explicit.
  List<String> announceElapsed() {
    final ended = <String>[];
    for (final value in timers.values) {
      if (value.timer.started &&
          value.timer.remaining == 0 &&
          !value.timer.announced) {
        value.timer.announced = true;
        ended.add(value.label);
      }
    }
    return ended;
  }
}
