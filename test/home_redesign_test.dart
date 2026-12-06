import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/app_bottom_navigation.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  const missingPhoto = Recipe(
    id: 'long-no-photo',
    name: 'Warmer Reis-Kichererbsen-Salat mit Tomaten und frischen Kräutern',
    minutes: 25,
    servings: 2,
    ingredients: [IngredientAmount('rice', 'Reis', 150, 'g')],
    steps: ['Garen und servieren.'],
  );
  final recipes = [...DemoRecipeRepository().getAll(), missingPhoto];
  final today = DateTime.now().weekday - 1;
  final week = mondayOf(DateTime.now());
  Future<MemoryWeekStore> open(
    WidgetTester tester, {
    double width = 390,
    bool dark = false,
    double scale = 1,
    bool planned = false,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryWeekStore();
    if (planned) {
      store.rows[dateKey(week)] = WeeklyPlan(
        meals: {today: PlannedMeal(recipes.first, 4)},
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
    return store;
  }

  for (final width in [320.0, 390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Home fits $width with enlarged text, dark=$dark, without floating overlays',
        (tester) async {
          await open(tester, width: width, dark: dark, scale: 1.6);
          expect(find.byType(FloatingActionButton), findsNothing);
          final assistant = find.byKey(
            const ValueKey('home-cooking-assistant'),
          );
          expect(
            tester.getRect(assistant).bottom,
            lessThan(
              tester
                  .getRect(find.byKey(const ValueKey('home-create-plan')))
                  .top,
            ),
          );
          await reveal(
            tester,
            find.byKey(const ValueKey('home-browse-recipes')),
          );
          expect(find.text('Noch kein Rezeptbild'), findsNothing);
          final kitchens = find.byKey(const ValueKey('home-kitchen-shortcuts'));
          await reveal(tester, kitchens);
          expect(find.text('Deine Küche'), findsOneWidget);
          expect(find.text('Deine Woche ist noch frei'), findsNothing);
          await reveal(tester, find.byKey(const ValueKey('home-open-pantry')));
          await tester.tap(find.byKey(const ValueKey('home-open-pantry')));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<AppBottomNavigation>(find.byType(AppBottomNavigation))
                .selectedTab,
            2,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'Today meal is the primary action and never repeated among recipe ideas',
    (tester) async {
      final store = await open(tester, planned: true);
      expect(find.text('Dein erster Wochenplan'), findsNothing);
      expect(find.byKey(const ValueKey('home-today-card')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-idea-${recipes.first.id}')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('home-start-cooking')));
      await tester.pumpAndSettle();
      expect(find.text('Zeit zu kochen.'), findsOneWidget);
      expect(find.text('4 Portionen'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Grouped shopping shortcut opens the existing basket without changing the plan',
    (tester) async {
      final store = await open(tester, planned: true);
      final before = store.rows.toString();
      final shopping = find.byKey(const ValueKey('home-open-shopping'));
      await reveal(tester, shopping);
      await tester.tap(shopping);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppBottomNavigation>(find.byType(AppBottomNavigation))
            .selectedTab,
        3,
      );
      expect(store.rows.toString(), before);
      expect(store.saveCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
