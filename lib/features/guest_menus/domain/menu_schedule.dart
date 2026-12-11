import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'menu_event.dart';
import 'menu_timing.dart';

enum MenuPhase {
  preparation('Vorbereiten'),
  cooking('Garen'),
  resting('Ruhen lassen'),
  serving('Servieren');

  const MenuPhase(this.label);
  final String label;
}

class MenuTask {
  const MenuTask({
    required this.course,
    required this.phase,
    required this.start,
    required this.minutes,
    this.previousDay = false,
    this.note = '',
    this.needsPerson = false,
    this.heatSource = MenuHeatSource.none,
  });
  final MenuCourse course;
  final MenuPhase phase;
  final DateTime start;
  final int minutes;
  final bool previousDay, needsPerson;
  final String note;
  final MenuHeatSource heatSource;
  String get key => '${course.key}:${phase.name}';
  String get label =>
      '${course.type.label}${course.variantId == null ? '' : ' (${course.recipe.name})'} · ${phase.label}';
  DateTime get end => start.add(Duration(minutes: minutes));
}

class MenuScheduleConflict {
  const MenuScheduleConflict(this.resource, this.start, this.end, this.tasks);
  final String resource;
  final DateTime start, end;
  final List<MenuTask> tasks;
}

class MenuSchedule {
  MenuSchedule(this.event) {
    for (final course in event.courses) {
      final timing = course.timing;
      if (timing == null || !timing.appliesTo(course.recipe, course.portions)) {
        missing.add(course);
        continue;
      }
      final serve = DateTime(
        event.date.year,
        event.date.month,
        event.date.day,
        event.hour,
        event.minute,
      ).add(Duration(minutes: timing.servingOffsetMinutes!));
      final rest = serve.subtract(Duration(minutes: timing.restingMinutes!));
      final cook = rest.subtract(Duration(minutes: timing.cookingMinutes!));
      if (timing.preparationMinutes! > 0) {
        tasks.add(
          MenuTask(
            course: course,
            phase: MenuPhase.preparation,
            start: timing.preparationPreviousDay
                ? DateTime(
                    event.date.year,
                    event.date.month,
                    event.date.day - 1,
                  )
                : cook.subtract(Duration(minutes: timing.preparationMinutes!)),
            minutes: timing.preparationMinutes!,
            previousDay: timing.preparationPreviousDay,
            note: timing.preparationNote,
            needsPerson: true,
          ),
        );
      }
      if (timing.cookingMinutes! > 0) {
        tasks.add(
          MenuTask(
            course: course,
            phase: MenuPhase.cooking,
            start: cook,
            minutes: timing.cookingMinutes!,
            needsPerson: timing.cookingNeedsAttention,
            heatSource: timing.heatSource,
          ),
        );
      }
      if (timing.restingMinutes! > 0) {
        tasks.add(
          MenuTask(
            course: course,
            phase: MenuPhase.resting,
            start: rest,
            minutes: timing.restingMinutes!,
          ),
        );
      }
      tasks.add(
        MenuTask(
          course: course,
          phase: MenuPhase.serving,
          start: serve,
          minutes: 0,
        ),
      );
    }
    tasks.sort((a, b) {
      final date = a.start.compareTo(b.start);
      if (date != 0) return date;
      final course = a.course.type.index.compareTo(b.course.type.index);
      return course != 0 ? course : a.phase.index.compareTo(b.phase.index);
    });
    _checkCapacity(
      'Helfende Personen',
      event.kitchen.people,
      (t) => t.needsPerson,
    );
    _checkCapacity(
      'Kochfelder',
      event.kitchen.hobs,
      (t) => t.heatSource == MenuHeatSource.hob,
    );
    _checkCapacity(
      'Ofenplätze',
      event.kitchen.ovenSlots,
      (t) => t.heatSource == MenuHeatSource.oven,
    );
    conflicts.sort((a, b) => a.start.compareTo(b.start));
  }
  final MenuEvent event;
  final tasks = <MenuTask>[];
  final missing = <MenuCourse>[];
  final conflicts = <MenuScheduleConflict>[];
  String get signature => sha256
      .convert(
        utf8.encode(
          jsonEncode({
            'date': '${event.date.year}-${event.date.month}-${event.date.day}',
            'hour': event.hour,
            'minute': event.minute,
            'courses': event.courses
                .map(
                  (c) => {
                    'type': c.type.name,
                    'recipe': c.toJson()['recipe'],
                    'portions': c.portions,
                    if (c.timing != null) 'timing': c.timing!.toJson(),
                    if (c.variantId != null) 'variant_id': c.variantId,
                  },
                )
                .toList(),
            'kitchen': event.kitchen.toJson(),
          }),
        ),
      )
      .toString();
  MenuTask? nextTask(Set<String> completed) {
    for (final task in tasks) {
      if (!completed.contains(task.key)) return task;
    }
    return null;
  }

  void _checkCapacity(
    String resource,
    int capacity,
    bool Function(MenuTask) needs,
  ) {
    final relevant = tasks
        .where((t) => !t.previousDay && t.minutes > 0 && needs(t))
        .toList();
    final boundaries = {
      for (final task in relevant) ...[task.start, task.end],
    }.toList()..sort();
    for (var index = 0; index + 1 < boundaries.length; index++) {
      final start = boundaries[index], end = boundaries[index + 1];
      final overlapping = relevant
          .where((t) => t.start.isBefore(end) && t.end.isAfter(start))
          .toList();
      if (overlapping.length > capacity) {
        conflicts.add(MenuScheduleConflict(resource, start, end, overlapping));
      }
    }
  }
}
