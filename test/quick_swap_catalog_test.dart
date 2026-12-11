import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_alternatives.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/domain/weekly_planner.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/build_shopping_list.dart';

void main() {
  final pack = jsonDecode(
    File('supabase/data/quick_swap_recipes_20261205.json').readAsStringSync(),
  ) as Map;
  final rows = (pack['recipes'] as List).cast<Map<String, dynamic>>();
  final recipes = rows.map(recipeFromSnapshot).toList();

  test('quick catalogue has complete, scalable and linked recipes', () {
    expect(recipes, hasLength(16));
    expect(recipes.map((r) => r.id).toSet(), hasLength(recipes.length));
    for (final recipe in recipes) {
      expect(recipe.minutes, inInclusiveRange(15, 30), reason: recipe.name);
      expect(recipe.servings, 2);
      expect(recipe.categories, contains('main'));
      expect(recipe.steps.length, greaterThanOrEqualTo(4));
      expect(recipe.verifiedAllergens, isNotNull);
      expect(recipe.verifiedDiets, contains('Vegetarisch'));
      final tokens = <String>{};
      for (final step in recipe.steps) {
        tokens.addAll(
          RegExp(r'\{\{ingredient:([^}]+)\}\}')
              .allMatches(step)
              .map((m) => m[1]!),
        );
      }
      expect(
        tokens,
        recipe.ingredients.map((i) => i.referenceKey).toSet(),
        reason: recipe.name,
      );
      expect(
        renderedRecipeSteps(recipe, portions: 4).join('\n'),
        isNot(contains('[Zutat entfernt]')),
      );
      for (final i in recipe.ingredients) {
        expect(i.quantity, greaterThan(0));
        expect(['g', 'ml', 'Stück'], contains(i.unit));
      }
    }
  });

  test('each shopping basket supplies at least two different dishes without additions', () {
    for (var index = 0; index < recipes.length; index++) {
      final recipe = recipes[index];
      final family = rows[index]['family'];
      final current = PlannedMeal(recipe, 4);
      final stock = MealStock(
        pantry: [],
        purchases: current.cookingIngredients,
        reserved: [],
        date: DateTime(2026, 12, 5),
        knownIngredients: [for (final r in recipes) ...r.ingredients],
      );
      final alternatives = const MealAlternatives().suggest(
        current: current,
        recipes: recipes,
        stock: stock,
        allows: (_) => true,
      );
      final sameFamily = {
        for (final r in rows)
          if (r['family'] == family) r['id'],
      };
      expect(
        alternatives.where((a) => sameFamily.contains(a.recipe.id)).length,
        greaterThanOrEqualTo(2),
        reason: recipe.name,
      );
      final before = buildShoppingList([current])
          .map((i) => '${i.ingredientId}|${i.quantity}|${i.unit}')
          .toList();
      for (final alternative in alternatives) {
        final after = buildShoppingList([alternative.replace(current)])
            .map((i) => '${i.ingredientId}|${i.quantity}|${i.unit}')
            .toList();
        expect(
          after,
          before,
          reason: '${recipe.name} -> ${alternative.recipe.name}',
        );
      }
    }
  });

  test('existing broccoli and frittata purchases unlock the new recipes', () {
    for (final value in pack['reviewed_existing'] as List) {
      final reviewed = recipeFromSnapshot(
        Map<String, dynamic>.from(value as Map),
      );
      if (reviewed.id == 'example-18') continue;
      final current = PlannedMeal(reviewed, 2);
      final alternatives = const MealAlternatives().suggest(
        current: current,
        recipes: recipes,
        stock: MealStock(
          pantry: [],
          purchases: current.cookingIngredients,
          reserved: [],
          date: DateTime.now(),
        ),
        allows: (_) => true,
      );
      expect(
        alternatives.where((a) => a.substitutions.isEmpty).length,
        greaterThanOrEqualTo(3),
        reason: reviewed.name,
      );
    }
  });

  test('diet and allergen declarations constrain the real planner', () {
    final result = const WeeklyPlanner().generate(
      catalog: recipes,
      days: {
        for (var day = 0; day < 7; day++)
          day: PlannerDay(
            DateTime(2026, 12, 7 + day),
            maxMinutes: 30,
            servings: 2,
          ),
      },
      profile: const PlannerProfile(
        diet: 'Vegan',
        exclusions: {'Milch', 'Eier'},
      ),
      history: [],
    );
    expect(result.recipes, hasLength(7));
    for (final recipe in result.recipes.values) {
      expect(recipe.verifiedDiets, contains('Vegan'));
      expect(
        recipe.verifiedAllergens!.intersection({'Milch', 'Eier'}),
        isEmpty,
      );
    }
    final pasta = recipes.firstWhere((r) => r.primarySide == 'pasta');
    expect(matchesVerifiedRestrictions(pasta, 'Vegan', {'Gluten'}), isFalse);
    final eggDish = recipes.firstWhere(
      (r) => r.verifiedAllergens!.contains('Eier'),
    );
    expect(matchesVerifiedRestrictions(eggDish, 'Vegan', {}), isFalse);
    expect(
      matchesVerifiedRestrictions(eggDish, 'Vegetarisch', {'Milch'}),
      isFalse,
    );
    expect(
      recipes.where((r) => r.verifiedDiets!.contains('Vegan')),
      hasLength(13),
    );
  });
}
