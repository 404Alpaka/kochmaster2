import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_alternatives.dart';
import 'package:kochmaster/features/meal_planning/presentation/meal_swap_page.dart';
import 'package:kochmaster/features/recipes/presentation/ingredient_replacement_page.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/build_shopping_list.dart';

import 'meal_adaptation_test.dart'
    show dish, broccoli, cauliflower, rice, ingredientTextForTest;
import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  final week = mondayOf(DateTime.now());
  final day = DateTime.now().weekday - 1;
  final original = dish('Reispfanne', const [broccoli, rice]);
  final soup = dish('Brokkolisuppe', const [
    IngredientAmount('broccoli', 'Brokkoli', 300, 'g'),
  ]);
  final unavailable = dish('Zu große Suppe', const [
    IngredientAmount('broccoli', 'Brokkoli', 600, 'g'),
  ]);
  final cauliSoup = dish('Blumenkohlsuppe', const [cauliflower]);
  final recipes = [original, soup, unavailable, cauliSoup];

  MemoryWeekStore store({bool reserve = false}) {
    final result = MemoryWeekStore();
    result.rows[dateKey(week)] = WeeklyPlan(
      meals: {
        day: PlannedMeal(original, 2),
        if (reserve) (day + 1) % 7: PlannedMeal(cauliSoup, 2),
      },
      checked: {
        ('broccoli', 'g'),
        ('rice', 'g'),
        if (reserve) ('cauliflower', 'g'),
      },
    ).toJson();
    return result;
  }

  Future<void> mount(WidgetTester tester, MemoryWeekStore store) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PlanningPage(recipes: recipes, isDemo: true, store: store),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan').last);
    await tester.pumpAndSettle();
  }

  Future<void> openSwap(WidgetTester tester) async {
    final button = find.byKey(const ValueKey('swap-from-shopping'));
    await reveal(tester, button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> selectSoup(WidgetTester tester) async {
    final option = find.byKey(const ValueKey('meal-alternative-Brokkolisuppe'));
    await reveal(tester, option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-meal-swap')));
    await tester.pumpAndSettle();
  }

  testWidgets('replacement pages fit a narrow screen with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Widget app(Widget child) => MaterialApp(
      theme: AppTheme.light,
      builder: (context, body) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: body!,
      ),
      home: child,
    );
    await tester.pumpWidget(
      app(
        MealSwapPage(
          currentName: original.name,
          portions: 2,
          alternatives: [MealAlternative(soup, [], 1)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final option = find.byKey(const ValueKey('meal-alternative-Brokkolisuppe'));
    await reveal(tester, option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      app(
        IngredientReplacementPage(
          recipe: original,
          portions: 2,
          allows: (_) => true,
          stock: MealStock(
            pantry: [],
            purchases: [cauliflower],
            reserved: [],
            date: DateTime.now(),
            knownIngredients: [cauliflower],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ingredient = find.byKey(
      const ValueKey('ingredient-alternative-cauliflower'),
    );
    await reveal(tester, ingredient);
    await tester.tap(ingredient);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'checked purchases enable swap; basket and checks survive reload',
    (tester) async {
      final memory = store(reserve: true);
      final before = WeeklyPlan.fromJson(memory.rows[dateKey(week)]!, recipes);
      final basketBefore = buildShoppingList(before.meals.values)
          .map(ingredientTextForTest)
          .toList();
      await mount(tester, memory);
      await openSwap(tester);
      expect(find.text('Zu große Suppe'), findsNothing);
      expect(find.text('Kein zusätzlicher Einkauf'), findsWidgets);
      await selectSoup(tester);
      expect(memory.saveCalls, 1);
      var restored = WeeklyPlan.fromJson(memory.rows[dateKey(week)]!, recipes);
      expect(restored.meals[day]!.recipe.id, soup.id);
      expect(restored.meals[(day + 1) % 7]!.recipe.id, cauliSoup.id);
      expect(restored.checked, before.checked);
      expect(
        buildShoppingList(restored.meals.values).map(ingredientTextForTest),
        basketBefore,
      );
      await tester.pumpWidget(const SizedBox());
      await mount(tester, memory);
      restored = WeeklyPlan.fromJson(memory.rows[dateKey(week)]!, recipes);
      expect(restored.meals[day]!.shoppingSnapshot, isNotNull);
      expect(find.text('Brokkolisuppe'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancel and save failure keep original meal and purchased items',
    (tester) async {
      final memory = store();
      final before = jsonEncode(memory.rows[dateKey(week)]);
      await mount(tester, memory);
      await openSwap(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(memory.saveCalls, 0);
      await openSwap(tester);
      memory.fail = true;
      await selectSoup(tester);
      expect(memory.saveCalls, 1);
      expect(jsonEncode(memory.rows[dateKey(week)]), before);
      expect(find.text('Reispfanne'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a transferred purchase cannot count again after stock is depleted',
    (tester) async {
      await LocalStore.instance.write(
        'preference:mise-preferences-guest',
        jsonEncode({
          'pantry': [],
          'shoppingPurchaseLedger': {
            '${dateKey(week)}:broccoli|g': 400,
            '${dateKey(week)}:broccoli|g:required': 400,
            '${dateKey(week)}:rice|g': 100,
            '${dateKey(week)}:rice|g:required': 100,
          },
        }),
      );
      final memory = store();
      await mount(tester, memory);
      await openSwap(tester);
      expect(find.text('Gerade passt kein anderes Rezept'), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('confirm-meal-swap')),
      );
      expect(button.onPressed, isNull);
      expect(memory.saveCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ingredient substitution saves an adapted recipe and updates only its basket demand',
    (tester) async {
      final memory = store();
      await mount(tester, memory);
      final replace = find.byKey(ValueKey('replace-meal-ingredient-$day'));
      await openMealAdjustments(tester, day);
      await reveal(tester, replace);
      await tester.tap(replace);
      await tester.pumpAndSettle();
      expect(find.textContaining('400 g Blumenkohl'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('ingredient-alternative-cauliflower')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('confirm-ingredient-replacement')),
      );
      await tester.pumpAndSettle();
      final restored = WeeklyPlan.fromJson(
        memory.rows[dateKey(week)]!,
        recipes,
      );
      expect(
        restored.meals[day]!.recipe.ingredients.first.ingredientId,
        'cauliflower',
      );
      expect(
        restored.meals[day]!.recipe.steps.last,
        contains('Brokkoli durch Blumenkohl'),
      );
      expect(restored.checked, {('rice', 'g')});
      expect(
        buildShoppingList(restored.meals.values).map((i) => i.ingredientId),
        ['cauliflower', 'rice'],
      );
      expect(original.ingredients.first.ingredientId, 'broccoli');
      expect(tester.takeException(), isNull);
    },
  );
}
