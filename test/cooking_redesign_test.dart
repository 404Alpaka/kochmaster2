import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

const _recipe = Recipe(
  id: 'cooking-redesign',
  name: 'Tomatenreis mit frischen Kräutern',
  minutes: 20,
  servings: 2,
  ingredients: [
    IngredientAmount('rice', 'Reis', 150, 'g', stepKey: 'rice'),
    IngredientAmount('tomato', 'Tomaten', 200, 'g'),
  ],
  steps: [
    'Tomaten würfeln.',
    '{{ingredient:rice}} 10–12 Minuten garen.',
    'Mit den Tomaten mischen und servieren.',
  ],
);

Future<void> _open(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  bool dark = false,
  bool details = false,
  List<Map<String, dynamic>>? stock,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  writeSession(
    'mise-preferences-guest',
    jsonEncode({
      'pantry':
          stock ??
          [
            {
              'ingredientId': 'rice',
              'name': 'Reis',
              'amount': '1 kg',
              'location': 'Trocken',
            },
            {
              'ingredientId': 'tomato',
              'name': 'Tomaten',
              'amount': '1 kg',
              'location': 'Kühlschrank',
            },
          ],
    }),
  );
  final store = MemoryWeekStore();
  store.rows[dateKey(mondayOf(DateTime.now()))] = WeeklyPlan(
    meals: {DateTime.now().weekday - 1: PlannedMeal(_recipe, 4)},
  ).toJson();
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: RepaintBoundary(
          key: const ValueKey('cooking-preview'),
          child: child!,
        ),
      ),
      home: PlanningPage(recipes: const [_recipe], isDemo: true, store: store),
    ),
  );
  await tester.pumpAndSettle();
  if (details) {
    await tester.tap(find.text('Rezepte').last);
    await tester.pumpAndSettle();
    await reveal(tester, find.text(_recipe.name));
    await tester.tap(find.text(_recipe.name));
  } else {
    await tester.tap(find.byKey(const ValueKey('home-start-cooking')));
  }
  await tester.pumpAndSettle();
  addTearDown(() async => tester.pumpWidget(const SizedBox()));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _finish(WidgetTester tester, {bool startTimer = false}) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Kochen starten'));
  await tester.pumpAndSettle();
  if (startTimer) {
    await _tap(tester, find.byKey(const ValueKey('cooking-add-timer')));
    await _tap(tester, find.text('Starten'));
    expect(tester.takeException(), isNull);
  }
  for (var i = 0; i < _recipe.steps.length; i++) {
    await tester.tap(find.byKey(const ValueKey('cooking-next')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}

void main() {
  for (final width in [320.0, 390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Recipe, steps and review fit $width with large text; dark=$dark',
        (tester) async {
          await _open(
            tester,
            width: width,
            scale: 1.6,
            dark: dark,
            details: true,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Einplanen'), findsOneWidget);
          await _tap(tester, find.text('Notizen & weitere Aktionen'));
          expect(find.text('Einplanen'), findsOneWidget);
          expect(find.text('Favorit'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const ValueKey('recipe-start-cooking')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await _finish(tester, startTimer: true);
          await _tap(
            tester,
            find.byKey(const ValueKey('cooking-leftovers-increase')),
          );
          await _tap(tester, find.text('Vorräte aktualisieren'));
          await reveal(tester, find.text('Das wird gespeichert'));
          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(find.byKey(const ValueKey('cooking-next'))).bottom,
            lessThan(900),
          );
        },
      );
    }
  }

  testWidgets(
    'Step context, optional timers, back navigation and pause preserve progress',
    (tester) async {
      await _open(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Kochen starten'));
      await tester.pumpAndSettle();
      expect(find.textContaining('TIMER BEREIT'), findsNothing);
      expect(find.text('Tomaten'), findsOneWidget);
      expect(find.text('Reis'), findsNothing);
      await _tap(tester, find.byKey(const ValueKey('cooking-all-ingredients')));
      expect(find.text('Reis'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('cooking-add-timer')));
      await _tap(tester, find.text('Starten'));
      await tester.tap(find.byKey(const ValueKey('cooking-next')));
      await tester.pumpAndSettle();
      expect(find.text('SCHRITT 2 VON 3'), findsOneWidget);
      await reveal(tester, find.text('12:00'));
      expect(find.text('12:00'), findsOneWidget);
      await reveal(tester, find.textContaining('Schritt 1 ·'));
      expect(find.textContaining('Schritt 1 ·'), findsOneWidget);
      final pinnedTimer = find.byKey(const ValueKey('cooking-pinned-timer-0'));
      expect(tester.getRect(pinnedTimer).bottom, lessThan(900));
      await tester.tap(pinnedTimer);
      await tester.pumpAndSettle();
      expect(find.text('SCHRITT 1 VON 3'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cooking-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cooking-previous')));
      await tester.pumpAndSettle();
      await reveal(tester, find.textContaining('TIMER LÄUFT'));
      expect(find.textContaining('TIMER LÄUFT'), findsOneWidget);
      await _tap(tester, find.byTooltip('Kochoptionen'));
      await tester.tap(find.text('Später weiterkochen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start').last);
      await tester.pumpAndSettle();
      expect(find.text('Kochvorgang fortsetzen'), findsOneWidget);
      await tester.tap(find.text('Kochvorgang fortsetzen'));
      await tester.pumpAndSettle();
      expect(find.text('SCHRITT 1 VON 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cooking uses earliest lots across packs and can undo just the deduction',
    (tester) async {
      final now = DateTime.now();
      Map<String, dynamic> lot(String amount, int? days) => {
        'ingredientId': 'rice',
        'name': 'Reis',
        'amount': amount,
        'location': 'Trocken',
        if (days != null)
          'expires': dateKey(DateTime(now.year, now.month, now.day + days)),
      };
      final stock = [
        lot('1 kg', null),
        lot('200 g', 4),
        lot('1 kg', -1),
        lot('150 g', 0),
      ];
      await _open(tester, stock: stock);
      await _finish(tester);
      await reveal(tester, find.text('Vorher: 150 g · Danach: 0 g'));
      await reveal(tester, find.text('Vorher: 200 g · Danach: 50 g'));
      await tester.tap(find.widgetWithText(FilledButton, 'Gekocht speichern'));
      await tester.pumpAndSettle();
      Map saved() => jsonDecode(readSession('mise-preferences-guest')!) as Map;
      expect((saved()['pantry'] as List).map((e) => e['amount']), [
        '1 kg',
        '50 g',
        '1 kg',
      ]);
      await tester.tap(find.text('Verbrauch rückgängig'));
      await tester.pumpAndSettle();
      expect(saved()['pantry'], stock);
      expect(saved()['cookingHistory'], hasLength(1));
      expect((saved()['preparedMeals'] as List).single['portions'], 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Review confirms exact stock and leftovers and prevents duplicate booking',
    (tester) async {
      await _open(tester);
      await _finish(tester);
      expect(find.text('2 gegessen · 2 aufgehoben'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('cooking-leftovers-increase')),
      );
      expect(find.text('1 gegessen · 3 aufgehoben'), findsOneWidget);
      await reveal(tester, find.text('Vorher: 1 kg · Danach: 700 g'));
      await reveal(tester, find.text('Vorher: 1 kg · Danach: 600 g'));
      await tester.tap(find.widgetWithText(FilledButton, 'Gekocht speichern'));
      await tester.pumpAndSettle();
      Map saved() => jsonDecode(readSession('mise-preferences-guest')!) as Map;
      expect((saved()['pantry'] as List).map((item) => item['amount']), [
        '700 g',
        '600 g',
      ]);
      expect((saved()['preparedMeals'] as List).single['portions'], 3);
      expect((saved()['cookingHistory'] as List).single['savedLeftovers'], 3);
      await _tap(tester, find.byKey(const ValueKey('week-primary-action')));
      await tester.tap(find.byKey(const ValueKey('recipe-start-cooking')));
      await tester.pumpAndSettle();
      expect(find.text('Bereits gekocht ✓'), findsOneWidget);
      expect((saved()['preparedMeals'] as List), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Stock deduction can be disabled while saving no leftovers', (
    tester,
  ) async {
    await _open(tester);
    await _finish(tester);
    await _tap(
      tester,
      find.byKey(const ValueKey('cooking-leftovers-decrease')),
    );
    await _tap(
      tester,
      find.byKey(const ValueKey('cooking-leftovers-decrease')),
    );
    expect(find.text('4 gegessen · 0 aufgehoben'), findsOneWidget);
    expect(find.text('Aufbewahrung'), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('cooking-deduct-stock')));
    await tester.tap(find.widgetWithText(FilledButton, 'Gekocht speichern'));
    await tester.pumpAndSettle();
    final saved = jsonDecode(readSession('mise-preferences-guest')!) as Map;
    expect((saved['pantry'] as List).map((item) => item['amount']), [
      '1 kg',
      '1 kg',
    ]);
    expect(saved['preparedMeals'], isEmpty);
    expect(find.text('Verbrauch rückgängig'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Capture recipe details, cooking and review with real fonts', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await ui.loadFontFromList(
        await File('C:/Windows/Fonts/segoeui.ttf').readAsBytes(),
        fontFamily: 'Ahem',
      );
      for (final font in ['segoeui.ttf', 'seguisb.ttf', 'segoeuib.ttf']) {
        await ui.loadFontFromList(
          await File('C:/Windows/Fonts/$font').readAsBytes(),
          fontFamily: 'Roboto',
        );
      }
      await ui.loadFontFromList(
        await File(
          'C:/Users/klaeh/develop/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes(),
        fontFamily: 'MaterialIcons',
      );
    });
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final bitmap = await tester
            .renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey('cooking-preview')),
            )
            .toImage(pixelRatio: 2);
        final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
        await Directory('build/ux-review').create(recursive: true);
        await File('build/ux-review/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        bitmap.dispose();
      });
    }

    await _open(tester, details: true);
    await capture('09a-recipe-details');
    await tester.tap(find.byKey(const ValueKey('recipe-start-cooking')));
    await tester.pumpAndSettle();
    await capture('09b-cooking-overview');
    await tester.tap(find.widgetWithText(FilledButton, 'Kochen starten'));
    await tester.pumpAndSettle();
    await capture('09c-cooking-step');
    await tester.tap(find.byKey(const ValueKey('cooking-next')));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Starten'));
    await capture('09d-cooking-timer');
    await tester.tap(find.byKey(const ValueKey('cooking-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cooking-next')));
    await tester.pumpAndSettle();
    await capture('09e-cooking-review');
    await reveal(tester, find.text('Vorräte aktualisieren'));
    await capture('09f-cooking-stock');
  }, skip: !const bool.fromEnvironment('CAPTURE_COOKING'));
}
