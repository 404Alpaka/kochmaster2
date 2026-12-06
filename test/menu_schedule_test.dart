import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_cooking_progress.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_event.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_schedule.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_timing.dart';
import 'package:kochmaster/features/guest_menus/presentation/menu_events_page.dart';
import 'package:kochmaster/features/guest_menus/presentation/menu_schedule_page.dart';
import 'package:kochmaster/features/meal_planning/domain/cooking_timer.dart';

import 'guest_menus_test.dart'
    show menu, starter, mainDish, dessert, catalog, tapVisible;
import 'scroll_helpers.dart';

MenuCourse timed(
  MenuCourseType type, {
  int? prep = 10,
  int? cook = 20,
  int? rest = 5,
  int? offset = 0,
  bool confirmed = true,
  bool attention = false,
  bool previousDay = false,
  MenuHeatSource heat = MenuHeatSource.hob,
  double portions = 6,
}) {
  final recipe = type == MenuCourseType.starter
      ? starter
      : type == MenuCourseType.main
      ? mainDish
      : dessert;
  return MenuCourse(
    type: type,
    recipe: recipe,
    portions: portions,
    timing: MenuCourseTiming(
      recipeSignature: menuRecipeSignature(recipe),
      portions: portions,
      preparationMinutes: prep,
      cookingMinutes: cook,
      restingMinutes: rest,
      servingOffsetMinutes: offset,
      confirmed: confirmed,
      heatSource: heat,
      cookingNeedsAttention: attention,
      preparationPreviousDay: previousDay,
      preparationNote: previousDay
          ? 'Vorbereitung laut Rezept am Vortag erledigen.'
          : '',
    ),
  );
}

MenuEvent scheduled({
  List<MenuCourse>? courses,
  MenuKitchen kitchen = const MenuKitchen(),
}) => menu().withSchedule(
  courses: courses ?? [timed(MenuCourseType.starter)],
  kitchen: kitchen,
);
Widget page(
  MenuEvent event, {
  String key = 'menu-cooking:test:event',
  bool readOnly = false,
  Future<String?> Function(MenuEvent)? onSave,
}) => MaterialApp(
  theme: AppTheme.light,
  home: MenuSchedulePage(
    initial: event,
    storageKey: key,
    readOnly: readOnly,
    onSave: onSave ?? (_) async => null,
  ),
);
Future<void> fillTiming(
  WidgetTester tester, {
  String prep = '10',
  String cook = '20',
  String rest = '5',
}) async {
  await tester.enterText(find.byKey(const ValueKey('time-preparation')), prep);
  await tester.enterText(find.byKey(const ValueKey('time-cooking')), cook);
  await tester.enterText(find.byKey(const ValueKey('time-resting')), rest);
  await tester.ensureVisible(find.byKey(const ValueKey('time-confirmed')));
  await tester.tap(find.byKey(const ValueKey('time-confirmed')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('save-menu-timing')));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Phases count backwards from serving with independent explicit durations',
    () {
      final plan = MenuSchedule(scheduled());
      expect(plan.tasks.map((t) => t.phase), [
        MenuPhase.preparation,
        MenuPhase.cooking,
        MenuPhase.resting,
        MenuPhase.serving,
      ]);
      expect(plan.tasks.map((t) => '${t.start.hour}:${t.start.minute}'), [
        '18:25',
        '18:35',
        '18:55',
        '19:0',
      ]);
      expect(plan.tasks.map((t) => t.minutes), [10, 20, 5, 0]);
      expect(plan.missing, isEmpty);
    },
  );
  test('Missing or unconfirmed times never derive a schedule from total recipe minutes', () {
    expect(MenuSchedule(menu()).tasks, isEmpty);
    expect(
      MenuSchedule(
        scheduled(
          courses: [timed(MenuCourseType.main, rest: null, confirmed: false)],
        ),
      ).tasks,
      isEmpty,
    );
    expect(
      MenuSchedule(
        scheduled(courses: [timed(MenuCourseType.main, confirmed: false)]),
      ).missing.length,
      1,
    );
    final original = timed(MenuCourseType.main);
    final changed = MenuCourse(
      type: original.type,
      recipe: original.recipe,
      portions: 8,
      timing: original.timing,
    );
    expect(MenuSchedule(scheduled(courses: [changed])).tasks, isEmpty);
    expect(timed(MenuCourseType.main, portions: 8).timing!.cookingMinutes, 20);
  });
  test('Old menu snapshots load with unknown times and timing data round-trips privately', () {
    final old = menu().toJson()..remove('kitchen');
    final restored = MenuEvent.fromJson(old);
    expect(MenuSchedule(restored).missing.length, 3);
    final current = scheduled();
    final copy = MenuEvent.fromJson(
      jsonDecode(jsonEncode(current.toJson())) as Map<String, dynamic>,
    );
    expect(copy.toJson(), current.toJson());
    expect(MenuSchedule(copy).signature, MenuSchedule(current).signature);
  });
  test('Previous-day preparation has a date without an invented clock time and shifts only explicit work', () {
    final plan = MenuSchedule(
      scheduled(
        courses: [timed(MenuCourseType.main, previousDay: true, offset: 30)],
      ),
    );
    final preparation = plan.tasks.first;
    expect(preparation.previousDay, isTrue);
    expect(preparation.start, DateTime(2026, 12, 4));
    expect(preparation.note, isNotEmpty);
    expect(plan.tasks.last.start, DateTime(2026, 12, 5, 19, 30));
    expect(
      plan.tasks.singleWhere((t) => t.phase == MenuPhase.cooking).start,
      DateTime(2026, 12, 5, 19, 5),
    );
  });
  test(
    'Zero phases stay absent and start times cross calendar days correctly',
    () {
      final instant = MenuSchedule(
        scheduled(
          courses: [
            timed(MenuCourseType.dessert, prep: 0, cook: 0, rest: 0, offset: 0),
          ],
        ),
      );
      expect(instant.tasks.single.phase, MenuPhase.serving);
      final midnight = MenuEvent(
        id: 'midnight',
        title: 'Nachtmenü',
        date: DateTime(2027, 1, 1),
        hour: 0,
        minute: 10,
        guests: menu().guests,
        courses: [timed(MenuCourseType.main, prep: 10, cook: 20, rest: 0)],
      );
      expect(
        MenuSchedule(midnight).tasks.first.start,
        DateTime(2026, 12, 31, 23, 40),
      );
    },
  );
  test('Attention and heat resources detect overlaps without moving tasks, including zero equipment', () {
    final one = timed(MenuCourseType.starter, attention: true);
    final two = timed(MenuCourseType.main, attention: true);
    final plan = MenuSchedule(scheduled(courses: [one, two]));
    expect(
      plan.conflicts.map((c) => c.resource),
      containsAll(['Helfende Personen', 'Kochfelder']),
    );
    final twoCooks = MenuSchedule(
      scheduled(
        courses: [one, two],
        kitchen: const MenuKitchen(people: 2, hobs: 2),
      ),
    );
    expect(twoCooks.conflicts, isEmpty);
    expect(plan.tasks.map((t) => t.start), twoCooks.tasks.map((t) => t.start));
    final noOven = MenuSchedule(
      scheduled(
        courses: [timed(MenuCourseType.main, heat: MenuHeatSource.oven)],
        kitchen: const MenuKitchen(ovenSlots: 0),
      ),
    );
    expect(noOven.conflicts.single.resource, 'Ofenplätze');
  });
  test(
    'Passive cooking frees attention and adjacent intervals do not overlap',
    () {
      final plan = MenuSchedule(
        scheduled(
          courses: [
            timed(MenuCourseType.starter),
            timed(MenuCourseType.main, offset: 35),
          ],
        ),
      );
      expect(plan.conflicts, isEmpty);
      final prepareWhileCooking = MenuSchedule(
        scheduled(
          courses: [
            timed(MenuCourseType.starter),
            timed(MenuCourseType.main, offset: 20),
          ],
          kitchen: const MenuKitchen(hobs: 2),
        ),
      );
      expect(prepareWhileCooking.conflicts, isEmpty);
    },
  );
  test('The next action skips only explicitly completed tasks and signatures bind recipe/portions/kitchen', () {
    final event = scheduled();
    final plan = MenuSchedule(event);
    expect(plan.nextTask({})!.phase, MenuPhase.preparation);
    expect(plan.nextTask({plan.tasks.first.key})!.phase, MenuPhase.cooking);
    expect(plan.nextTask(plan.tasks.map((t) => t.key).toSet()), isNull);
    expect(
      MenuSchedule(event.withSchedule(kitchen: const MenuKitchen(people: 2)))
          .signature,
      isNot(plan.signature),
    );
    final otherRecipe = MenuCourse(
      type: MenuCourseType.starter,
      recipe: mainDish,
      portions: 6,
      timing: event.courses.first.timing,
    );
    expect(
      MenuSchedule(event.withSchedule(courses: [otherRecipe])).missing.length,
      1,
    );
  });
  test('Invalid declarations reject negative durations, missing confirmation fields and unsupported capacities', () {
    final original = timed(MenuCourseType.main).timing!.toJson();
    expect(
      () => MenuCourseTiming.fromJson({...original, 'cooking_minutes': -1}),
      throwsFormatException,
    );
    expect(
      () => MenuCourseTiming.fromJson({...original, 'resting_minutes': null}),
      throwsFormatException,
    );
    expect(
      () => MenuCourseTiming.fromJson({
        ...original,
        'preparation_previous_day': true,
        'preparation_note': '',
      }),
      throwsFormatException,
    );
    expect(
      () => MenuKitchen.fromJson({'people': 0, 'hobs': 1, 'oven_slots': 1}),
      throwsFormatException,
    );
  });
  test('Multiple timers preserve UTC deadlines and announce once without marking work done', () {
    final progress = MenuCookingProgress('test');
    progress.timers['one'] = MenuNamedTimer(
      'Suppe',
      CookingTimer(60)
        ..started = true
        ..deadline = DateTime.now().subtract(const Duration(seconds: 1)),
    );
    progress.timers['two'] = MenuNamedTimer(
      'Ofen',
      CookingTimer(120)..toggle(),
    );
    final copy = MenuCookingProgress.fromJson(
      jsonDecode(jsonEncode(progress.toJson())) as Map<String, dynamic>,
    );
    expect(copy.timers['two']!.timer.deadline!.isUtc, isTrue);
    expect(copy.timers['two']!.timer.remaining, inInclusiveRange(119, 120));
    expect(copy.announceElapsed(), ['Suppe']);
    expect(copy.announceElapsed(), isEmpty);
    expect(copy.completed, isEmpty);
  });
  testWidgets(
    'Timing dialog saves explicit phase times and a visible next step',
    (tester) async {
      MenuEvent? saved;
      await tester.pumpWidget(
        page(
          menu().withSchedule(courses: [menu().courses.first]),
          onSave: (e) async {
            saved = e;
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-timing-starter')),
      );
      await fillTiming(tester);
      expect(saved!.courses.first.timing!.appliesTo(starter, 6), isTrue);
      expect(find.text('Als Nächstes'), findsOneWidget);
      expect(find.textContaining('18:25 Uhr'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Failed time saves preserve a retryable draft through reopening',
    (tester) async {
      final event = menu().withSchedule(courses: [menu().courses.first]);
      await tester.pumpWidget(
        page(event, onSave: (_) async => 'Speichern fehlgeschlagen'),
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-timing-starter')),
      );
      await fillTiming(tester);
      expect(find.text('Speichern fehlgeschlagen'), findsOneWidget);
      expect(find.text('Zeitangaben erneut speichern'), findsOneWidget);
      expect(find.text('Als Nächstes'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      await tester.pumpWidget(page(event));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Zeitangaben erneut speichern'));
      expect(find.text('Als Nächstes'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Separate timers and explicit completion survive closing and are isolated by user',
    (tester) async {
      final event = scheduled();
      await tester.pumpWidget(page(event));
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-task-next-starter:preparation')),
      );
      for (final name in ['Suppe', 'Ofen']) {
        await tapVisible(tester, find.byKey(const ValueKey('add-menu-timer')));
        await tester.enterText(
          find.byKey(const ValueKey('menu-timer-name')),
          name,
        );
        await tester.enterText(
          find.byKey(const ValueKey('menu-timer-minutes')),
          '2',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Timer starten'));
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      var data = jsonDecode(
        LocalStore.instance.read('menu-cooking:test:event')!,
      ) as Map<String, dynamic>;
      expect((data['timers'] as Map).length, 2);
      expect(data['completed'], ['starter:preparation']);
      await tester.pumpWidget(page(event));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Suppe'));
      expect(find.text('Suppe'), findsOneWidget);
      await reveal(tester, find.text('Ofen'));
      expect(find.text('Ofen'), findsOneWidget);
      data = jsonDecode(
        LocalStore.instance.read('menu-cooking:test:event')!,
      ) as Map<String, dynamic>;
      expect(
        (data['timers'] as Map).values.every((v) => v['deadline'] != null),
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        page(event, key: 'menu-cooking:other-user:event'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Suppe'), findsNothing);
      expect(
        find.byKey(const ValueKey('menu-task-next-starter:preparation')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'An expired restored timer shows an in-app notice without checking its step',
    (tester) async {
      final event = scheduled();
      final progress = MenuCookingProgress(MenuSchedule(event).signature);
      progress.timers['starter:preparation'] = MenuNamedTimer(
        'Vorspeise · Vorbereiten',
        CookingTimer(60)
          ..started = true
          ..deadline = DateTime.now().subtract(const Duration(seconds: 2)),
      );
      await LocalStore.instance.write(
        'menu-cooking:test:event',
        jsonEncode(progress.toJson()),
      );
      await tester.pumpWidget(page(event));
      await tester.pumpAndSettle();
      expect(find.textContaining('Timer beendet:'), findsWidgets);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('menu-task-next-starter:preparation')),
            )
            .value,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Changed schedule ignores obsolete timers and completed tasks', (
    tester,
  ) async {
    final original = scheduled();
    final progress = MenuCookingProgress(MenuSchedule(original).signature)
      ..completed.add('starter:preparation');
    progress.timers['old'] = MenuNamedTimer(
      'Alter Timer',
      CookingTimer(60)..toggle(),
    );
    await LocalStore.instance.write(
      'menu-cooking:test:event',
      jsonEncode(progress.toJson()),
    );
    await tester.pumpWidget(
      page(scheduled(courses: [timed(MenuCourseType.starter, portions: 8)])),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Frühere Timer'), findsOneWidget);
    expect(find.text('Alter Timer'), findsNothing);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('menu-task-next-starter:preparation')),
          )
          .value,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Menu overview opens the schedule and keeps saved times for later editing',
    (tester) async {
      MenuEvent? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MenuEventsPage(
            initial: [menu()],
            initialDate: menu().date,
            catalog: catalog,
            storagePrefix: 'test-draft:',
            cookingStoragePrefix: 'test-cooking:',
            host: menu().guests.first,
            allowRecipe: (_) => true,
            pantry: const [],
            onDelete: (_) async => null,
            onSave: (e) async {
              saved = e;
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Kochzeitplan'));
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-timing-starter')),
      );
      await fillTiming(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Menü bearbeiten'));
      await tapVisible(tester, find.byKey(const ValueKey('menu-save-draft')));
      expect(saved!.courses.first.timing, isNotNull);
      expect(saved!.kitchen.valid, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Timing fields remain editable on a narrow screen with the keyboard open',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        page(menu().withSchedule(courses: [menu().courses.first])),
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-timing-starter')),
      );
      await fillTiming(tester, prep: '5', cook: '15', rest: '0');
      expect(tester.takeException(), isNull);
      expect(find.text('Als Nächstes'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Schedule, conflicts and timer controls fit $width pixels', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        page(
          scheduled(
            courses: [
              timed(MenuCourseType.starter, attention: true),
              timed(MenuCourseType.main, attention: true),
            ],
          ),
          readOnly: true,
        ),
      );
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Überschneidungen prüfen'));
      await reveal(tester, find.byKey(const ValueKey('add-menu-timer')));
      expect(tester.takeException(), isNull);
      await reveal(tester, find.byKey(const ValueKey('menu-timing-starter')));
      expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('menu-timing-starter')))
            .onTap,
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    });
  }
}
