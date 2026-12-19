import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/presentation/purchase_review_page.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  const extra = Recipe(
    id: 'long-shopping',
    name: 'Schnelles Gemüse',
    minutes: 20,
    servings: 2,
    ingredients: [
      IngredientAmount(
        'plantmilk',
        'Ungesüßter Haferdrink mit Calcium und Vitaminen',
        750,
        'ml',
      ),
    ],
    steps: ['Garen.'],
  );
  final recipes = [...DemoRecipeRepository().getAll(), extra];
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
    addTearDown(tester.view.resetViewInsets);
    final store = MemoryWeekStore();
    if (!empty) {
      store.rows[dateKey(week)] = WeeklyPlan(
        meals: {0: PlannedMeal(recipes.first, 2), 1: PlannedMeal(extra, 2)},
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
    await tester.tap(find.text('Einkauf').last);
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('Forecast explains missing prices on a narrow shopping list', (
    tester,
  ) async {
    await open(tester, width: 320, scale: 1.6);
    final forecast = find.byKey(const ValueKey('shopping-forecast'));
    await reveal(tester, forecast);
    await tester.tap(find.text('Einkaufsprognose'));
    await tester.pumpAndSettle();
    expect(find.text('Preis offen'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Shopping actions stay reachable at $width, enlarged text, dark=$dark',
        (tester) async {
          final store = await open(
            tester,
            width: width,
            scale: 1.6,
            dark: dark,
          );
          final item = find.byKey(const ValueKey('shopping-plantmilk-ml'));
          await reveal(tester, item);
          expect(find.text('750 ml'), findsOneWidget);
          final add = find.byKey(const ValueKey('shopping-add-item'));
          expect(add.hitTestable(), findsOneWidget);
          expect(
            tester
                .getRect(find.byKey(const ValueKey('shopping-list-dock')))
                .bottom,
            lessThan(
              tester
                  .getRect(
                    find.byKey(const ValueKey('bottom-navigation-surface')),
                  )
                  .top,
            ),
          );
          await tester.tap(item);
          await tester.pumpAndSettle();
          expect(
            WeeklyPlan.fromJson(store.rows[dateKey(week)]!, recipes).checked,
            contains(('plantmilk', 'ml')),
          );
          final finish = find.byKey(const ValueKey('shopping-finish'));
          expect(finish.hitTestable(), findsOneWidget);
          await tester.tap(finish);
          await tester.pumpAndSettle();
          expect(find.byType(PurchaseReviewPage), findsOneWidget);
          expect(find.text('Was hast du tatsächlich gekauft?'), findsOneWidget);
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await tester.pumpAndSettle();
          expect(
            tester
                .getRect(
                  find.byKey(const ValueKey('confirm-shopping-transfer')),
                )
                .bottom,
            lessThanOrEqualTo(620),
          );
          expect(tester.takeException(), isNull);
          tester.view.viewInsets = FakeViewPadding.zero;
          await tester.pumpAndSettle();
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('shopping-finish')), findsOneWidget);
          expect(store.saveCalls, 1);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'Empty shopping list can add a normalized ingredient through the fixed action',
    (tester) async {
      final store = await open(tester, empty: true);
      expect(find.text('Deine Einkaufsliste ist noch leer'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('shopping-add-item')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Artikel'),
        'Tomaten',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Menge'),
        '250',
      );
      await tester.tap(find.text('Stück').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Deine Einkaufsliste ist noch leer'), findsNothing);
      final item = find.byKey(const ValueKey('shopping-tomato-g'));
      await reveal(tester, item);
      expect(find.text('250 g'), findsOneWidget);
      expect(store.saveCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
