import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/recipes/domain/recipe_quality.dart';
import 'package:kochmaster/features/recipes/domain/ingredient_substitutions.dart';
import 'package:kochmaster/features/recipes/presentation/recipe_image.dart';
import 'package:kochmaster/features/recipes/presentation/recipe_nutrition_facts.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_timing.dart';

void main() {
  final pack = jsonDecode(
    File('supabase/data/recipe_enrichment_20261207.json').readAsStringSync(),
  ) as Map;
  final recipes = [
    for (final entry in pack['recipes'] as List)
      recipeFromSnapshot(Map<String, dynamic>.from(entry['recipe'] as Map)),
  ];

  test('All 88 completed recipes support planning, quantities, step links and nutrition', () {
    expect(recipes, hasLength(88));
    for (final recipe in recipes) {
      expect(
        inspectRecipeQuality(recipe, includeFeatureHints: true).issues,
        isEmpty,
        reason: recipe.name,
      );
      expect(
        recipeSnapshot(recipeFromSnapshot(recipeSnapshot(recipe))),
        recipeSnapshot(recipe),
      );
      expect(recipe.primarySide, isNotEmpty);
      expect(recipe.mainIngredient, isNotEmpty);
      expect(recipe.preparationMethod, isNotEmpty);
      expect(recipe.flavors, isNotEmpty);
      expect(recipe.imageUrl, isNotEmpty);
      expect(recipe.steps.any((s) => s.contains('{{ingredient:')), isTrue);
      expect(
        renderedRecipeSteps(
          recipe,
          portions: 4,
        ).any((s) => s.contains('[Zutat entfernt]')),
        isFalse,
      );
      for (final value in [
        recipe.caloriesPerServing,
        recipe.proteinPerServing,
        recipe.carbsPerServing,
        recipe.fatPerServing,
      ]) {
        expect(value, isNotNull, reason: recipe.name);
        expect(value!.isFinite && value >= 0, isTrue);
      }
      expect(recipe.nutritionIsEstimated, isTrue);
      expect(
        planningAllergens.toSet().containsAll(recipe.verifiedAllergens!),
        isTrue,
      );
    }
  });

  test('Diet review is based on explicit product specifications', () {
    expect(
      recipes.firstWhere((r) => r.name == 'Pesto-Tagliatelle').verifiedDiets,
      isEmpty,
    );
    final salad = recipes.firstWhere((r) => r.name == 'Couscous-Feta-Salat');
    expect(salad.verifiedDiets, {'Vegetarisch'});
    expect(
      salad.ingredients.any((i) => i.name.contains('mikrobielles Lab')),
      isTrue,
    );
    expect(
      recipes
          .firstWhere((r) => r.name == 'Thunfischsalat')
          .ingredients
          .any((i) => i.name.startsWith('Thunfisch')),
      isTrue,
    );
    expect(
      recipes
          .firstWhere((r) => r.name == 'Hähnchen mit Nudeln')
          .ingredients
          .any((i) => i.name == 'Hähnchenbrust'),
      isTrue,
    );
    expect(
      recipes.firstWhere((r) => r.name == 'Tiramisu im Glas').minutes,
      145,
    );
  });

  test(
    'Ingredient replacement clears nutrient estimates for the original dish',
    () {
      final original = recipes.firstWhere((r) => r.id == 'example-02');
      final broccoli = original.ingredients.firstWhere(
        (i) => i.name == 'Brokkoli',
      );
      final alternatives = const IngredientSubstitutions().suggestions(
        recipe: original,
        ingredient: broccoli,
      );
      final changed = const IngredientSubstitutions().apply(
        original,
        alternatives.first,
      );
      expect(changed.caloriesPerServing, isNull);
      expect(changed.proteinPerServing, isNull);
    },
  );

  testWidgets('Nutrition is labeled per portion and fits narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RecipeNutritionFacts(recipe: recipes.first)),
      ),
    );
    expect(find.text('Nährwerte pro Portion · geschätzt'), findsOneWidget);
    expect(find.textContaining('Energie:'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Generated pictures have an explicit serving-suggestion caption', () {
    final generated = recipes.firstWhere((r) => r.id == 'example-03');
    expect(
      recipeImageCaption(generated),
      'KI-generiertes Bild · Serviervorschlag',
    );
  });
  test('Nutrition changes preserve confirmed menu timing signatures', () {
    final recipe = recipes.first;
    final changed = recipeFromSnapshot({
      ...recipeSnapshot(recipe),
      'calories_kcal_per_serving': 999,
    });
    expect(menuRecipeSignature(changed), menuRecipeSignature(recipe));
  });
}
