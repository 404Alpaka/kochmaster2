import 'package:kochmaster/features/meal_planning/presentation/app_navigation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  final recipes = DemoRecipeRepository().getAll();
  final day = DateTime.now().weekday - 1;
  final week = mondayOf(DateTime.now());
  Future<MemoryWeekStore> open(
    WidgetTester tester, {
    double width = 390,
    double scale = 1,
    bool dark = false,
    bool empty = false,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryWeekStore();
    if (!empty) {
      store.rows[dateKey(week)] = WeeklyPlan(
        meals: {
          day: PlannedMeal(recipes.first, 2),
          (day + 1) % 7: PlannedMeal(recipes.last, 2),
        },
      ).toJson();
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: PlanningPage(recipes: recipes, isDemo: true, store: store),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan').last);
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('opening a planned recipe returns to the same week position', (
    tester,
  ) async {
    await open(tester);
    final list = tester.widget<ListView>(find.byType(ListView).first);
    final controller = list.controller!;
    expect(controller.position.maxScrollExtent, greaterThan(120));
    controller.jumpTo(120);
    await tester.pumpAndSettle();

    final mealCard = find.byKey(const ValueKey('week-meal-card'));
    await tester.ensureVisible(mealCard);
    await tester.pumpAndSettle();
    final beforeDetails = controller.offset;
    await tester.tap(
      find.descendant(of: mealCard, matching: find.byType(InkWell)).first,
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Plan'), findsOneWidget);
    expect(find.text('Deine Woche'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'Plan'));
    await tester.pumpAndSettle();
    final dynamic state = tester.state(find.byType(PlanningPage));
    expect(state.tab, AppSection.plan);
    expect(state.openedRecipe, isNull);
    expect(controller.offset, closeTo(beforeDetails, 1));
    await tester.ensureVisible(mealCard);
    await tester.pumpAndSettle();
    expect(mealCard, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'One week card and usable meal sheet at $width, dark=$dark, enlarged text',
        (tester) async {
          await open(tester, width: width, scale: 1.6, dark: dark);
          await reveal(tester, find.byKey(const ValueKey('week-meal-card')));
          expect(find.byKey(const ValueKey('week-meal-card')), findsOneWidget);
          expect(find.text(recipes.first.name), findsOneWidget);
          expect(find.text('Einkaufsliste öffnen'), findsNothing);
          expect(find.text('Wochenübersicht'), findsNothing);
          await openMealAdjustments(tester, day);
          expect(find.text('Gericht anpassen'), findsOneWidget);
          expect(find.byKey(ValueKey('increase-$day')), findsOneWidget);
          expect(
            find.byKey(ValueKey('replace-meal-ingredient-$day')),
            findsOneWidget,
          );
          final done = find.widgetWithText(FilledButton, 'Fertig');
          expect(tester.getRect(done).bottom, lessThanOrEqualTo(900));
          expect(tester.takeException(), isNull);
          await tester.tap(done);
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Einkauf'));
          await tester.pumpAndSettle();
          expect(find.text('Dein Einkauf'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'Empty week has one start action and no duplicate onboarding cards',
    (tester) async {
      await open(tester, empty: true);
      expect(find.text('Was kommt diese Woche auf den Tisch?'), findsOneWidget);
      expect(find.text('Wochenplan erstellen'), findsOneWidget);
      expect(find.text('Von der Idee auf deinen Teller'), findsNothing);
      expect(find.text('Einkaufsliste öffnen'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('week-primary-action')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('onboarding-page-0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Failed portion save remains visible without changing the saved meal',
    (tester) async {
      final store = await open(tester);
      store.fail = true;
      await openMealAdjustments(tester, day);
      await tester.tap(find.byKey(ValueKey('increase-$day')));
      await tester.pumpAndSettle();
      expect(
        WeeklyPlan.fromJson(
          store.rows[dateKey(week)]!,
          recipes,
        ).meals[day]!.servings,
        2,
      );
      expect(find.textContaining('nicht gespeichert'), findsWidgets);
      await tester.tap(find.text('Fertig'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 Portionen'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Cook-for-tomorrow and removal use the existing persistence flow',
    (tester) async {
      final store = await open(tester);
      await openMealAdjustments(tester, day);
      await tester.tap(find.byKey(ValueKey('leftovers-plan-$day')));
      await tester.pumpAndSettle();
      final changed = WeeklyPlan.fromJson(
        store.rows[dateKey(week)]!,
        recipes,
      ).meals[day]!;
      expect(changed.servings, 4);
      expect(changed.eatLeftoversNextDay, isTrue);
      final remove = find.byKey(ValueKey('remove-$day'));
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Behalten'));
      await tester.pumpAndSettle();
      expect(
        WeeklyPlan.fromJson(store.rows[dateKey(week)]!, recipes).meals[day],
        isNotNull,
      );
      await openMealAdjustments(tester, day);
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      await tester.tap(remove);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entfernen'));
      await tester.pumpAndSettle();
      expect(
        WeeklyPlan.fromJson(
          store.rows[dateKey(week)]!,
          recipes,
        ).meals.containsKey(day),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
