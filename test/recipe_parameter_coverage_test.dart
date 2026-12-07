import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/admin_recipe_repository.dart';
import 'package:kochmaster/features/recipes/data/supabase_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/recipes/domain/recipe_quality.dart';
import 'package:kochmaster/features/recipes/presentation/recipe_editor_page.dart';

import 'admin_recipes_test.dart' show AdminMemoryStore;
import 'scroll_helpers.dart';

const complete = Recipe(
  id: 'personal-complete',
  name: 'Gewürzreis',
  minutes: 25,
  servings: 2,
  imageUrl: 'assets/images/rice.jpg',
  categories: {'main', 'rice', 'vegan'},
  primarySide: 'rice',
  dishType: 'reispfanne',
  mainIngredient: 'reis',
  activeMinutes: 8,
  preparationMethod: 'köcheln',
  flavors: {'würzig'},
  costClass: 'low',
  caloriesPerServing: 270,
  proteinPerServing: 5.3,
  carbsPerServing: 59.3,
  fatPerServing: 0.5,
  verifiedAllergens: {},
  verifiedDiets: {'Vegetarisch', 'Vegan'},
  ingredients: [
    IngredientAmount('rice', 'Reis', 150, 'g', stepKey: 'rice-step'),
  ],
  steps: ['{{ingredient:rice-step}} in Wasser 15 Minuten garen.'],
);

void main() {
  test(
    'Every recipe field survives database loading and saved week snapshots',
    () {
      final snapshot = recipeSnapshot(complete);
      final fromDatabase = recipeFromRow({
        ...snapshot,
        'prep_minutes': complete.minutes,
        'recipe_ingredients': [
          for (final item in complete.ingredients)
            {
              'ingredient_id': item.ingredientId,
              'quantity': item.quantity,
              'unit': item.unit,
              'step_key': item.stepKey,
              'ingredients': {'name': item.name},
            },
        ],
      });
      expect(recipeSnapshot(fromDatabase), snapshot);
      final saved = WeeklyPlan(meals: {0: PlannedMeal(fromDatabase, 4)})
          .toJson();
      final restored = WeeklyPlan.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(saved)) as Map),
        const [],
      );
      expect(recipeSnapshot(restored.meals[0]!.recipe), snapshot);
      expect(
        renderedRecipeSteps(restored.meals[0]!.recipe, portions: 4).single,
        contains('300 g Reis'),
      );
    },
  );

  test(
    'Missing feature metadata stays distinct from invalid basic recipe data',
    () {
      final minimal = recipeFromSnapshot({
        ...recipeSnapshot(complete),
        for (final field in recipePlanningFields) field: null,
        'categories': <String>[],
        'verified_allergens': null,
        'verified_diets': null,
      });
      final report = inspectRecipeQuality(minimal, includeFeatureHints: true);
      expect(report.hasBlockingIssues, isFalse);
      expect(
        report.issues.map((i) => i.code),
        containsAll([
          'categories_missing',
          'variety_missing',
          'active_time_missing',
          'allergens_unreviewed',
          'diets_unreviewed',
          'cost_class_missing',
        ]),
      );
      expect(
        inspectRecipeQuality(complete, includeFeatureHints: true).issues,
        isEmpty,
      );
    },
  );

  test(
    'Impossible active time and ambiguous ingredient links block suggestions',
    () {
      final snapshot = recipeSnapshot(complete);
      expect(
        inspectRecipeQuality(
          recipeFromSnapshot({...snapshot, 'active_minutes': 26}),
        ).hasBlockingIssues,
        isTrue,
      );
      expect(
        inspectRecipeQuality(
          recipeFromSnapshot({
            ...snapshot,
            'ingredients': [
              ...(snapshot['ingredients'] as List),
              {
                'ingredient_id': 'salt',
                'name': 'Salz',
                'quantity': 1,
                'unit': 'g',
                'step_key': 'rice-step',
              },
            ],
          }),
        ).issues.any((i) => i.code == 'ingredient_reference' && i.blocking),
        isTrue,
      );
      expect(validateActiveMinutes('', 25), isNull);
      expect(validateActiveMinutes('0', 25), isNull);
      expect(validateActiveMinutes('acht', 25), isNotNull);
    },
  );

  testWidgets('Admin review uses and saves the real planning metadata', (
    tester,
  ) async {
    final store = AdminMemoryStore();
    await tester.pumpWidget(
      MaterialApp(
        home: RecipeEditorPage(
          repository: store,
          existing: const AdminRecipe(complete, published: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final check = find.text('Rezeptprüfung starten');
    await reveal(tester, check);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(find.text('Keine Prüfhinweise'), findsOneWidget);
    final active = find.byKey(const ValueKey('planning-active_minutes'));
    await reveal(tester, active);
    await tester.enterText(active, '26');
    await tester.tap(find.text('Rezept speichern'));
    await tester.pumpAndSettle();
    expect(store.payload, isNull);
    await reveal(tester, active);
    await tester.enterText(active, '10');
    await tester.tap(find.text('Rezept speichern'));
    await tester.pumpAndSettle();
    expect(store.payload!['active_minutes'], 10);
    for (final field in recipePlanningFields.where(
      (f) => f != 'active_minutes',
    )) {
      expect(store.payload![field], recipeSnapshot(complete)[field]);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Personal editing preserves metadata, image and scaled step links',
    (tester) async {
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'personalRecipes': [
            {
              'recipe': recipeSnapshot(complete),
              'kind': 'own',
              'source': 'Eigenes Rezept',
              'notes': '',
            },
          ],
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const PlanningPage(isDemo: true, recipes: []),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rezepte'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text(complete.name).first);
      await tester.tap(find.text(complete.name).first);
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Notizen & weitere Aktionen'));
      await tester.tap(find.text('Notizen & weitere Aktionen'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Eigenes Rezept bearbeiten'));
      await tester.tap(find.text('Eigenes Rezept bearbeiten'));
      await tester.pumpAndSettle();
      final active = find.byKey(const ValueKey('planning-active_minutes'));
      await reveal(tester, active);
      await tester.enterText(active, '26');
      await tester.tap(find.text('Änderungen speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Änderungen speichern'), findsOneWidget);
      final unchanged =
          jsonDecode(readSession('mise-preferences-guest')!) as Map;
      expect(
        (unchanged['personalRecipes'] as List)
            .single['recipe']['active_minutes'],
        8,
      );
      await reveal(tester, active);
      await tester.enterText(active, '12');
      await tester.tap(find.text('Änderungen speichern'));
      await tester.pumpAndSettle();
      final data = jsonDecode(readSession('mise-preferences-guest')!) as Map;
      final saved = recipeFromSnapshot(
        Map<String, dynamic>.from(
          (data['personalRecipes'] as List).single['recipe'] as Map,
        ),
      );
      for (final field in recipePlanningFields.where(
        (f) => f != 'active_minutes',
      )) {
        expect(recipeSnapshot(saved)[field], recipeSnapshot(complete)[field]);
      }
      expect(saved.activeMinutes, 12);
      expect(saved.caloriesPerServing, complete.caloriesPerServing);
      expect(saved.proteinPerServing, complete.proteinPerServing);
      expect(saved.imageUrl, complete.imageUrl);
      expect(saved.ingredients.single.stepKey, 'rice-step');
      expect(
        renderedRecipeSteps(saved, portions: 4).single,
        contains('300 g Reis'),
      );
      // Personal edits never turn an old catalog label into a reviewed certificate.
      expect(saved.verifiedAllergens, isNull);
      expect(saved.verifiedDiets, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
