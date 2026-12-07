import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/recipes/data/supabase_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/recipes/domain/recipe_quality.dart';

void main() {
  test('120 neue Rezepte erfüllen Funktionsdaten und trennen Menügänge', () {
    final pack = jsonDecode(
      File('supabase/data/zutio_recipes_20261207.json').readAsStringSync(),
    ) as Map;
    final records = (pack['recipes'] as List).cast<Map<String, dynamic>>();
    expect(records, hasLength(120));
    final knownNames = {
      for (final r in pack['expected_existing_recipes'] as List)
        (r['name'] as String).toLowerCase(),
    };
    final ids = <String>{};
    final qualityIssues = <String>[];
    var dinners = 0;
    for (final record in records) {
      expect(
        knownNames,
        isNot(contains(record['name'].toString().toLowerCase())),
      );
      expect(ids.add(record['id']), isTrue);
      final recipe = recipeFromRow({
        ...record,
        'recipe_ingredients': [
          for (final i in record['ingredients'])
            <String, dynamic>{
              ...Map<String, dynamic>.from(i as Map),
              'ingredients': <String, dynamic>{'name': i['name']},
            },
        ],
      });
      final quality = inspectRecipeQuality(recipe, includeFeatureHints: true);
      qualityIssues.addAll(
        quality.issues.map(
          (issue) => '${recipe.name}: ${issue.code}: ${issue.message}',
        ),
      );
      expect(
        recipe.categories.difference(recipeCategoryLabels.keys.toSet()),
        isEmpty,
      );
      expect(recipe.activeMinutes, inInclusiveRange(1, recipe.minutes));
      expect(recipe.verifiedAllergens, isNotNull);
      expect(recipe.verifiedDiets, isNotNull);
      expect(recipe.caloriesPerServing, greaterThan(0));
      expect(recipe.nutritionIsEstimated, isTrue);
      expect(recipe.imageUrl, contains('editorial-20261207-zutio-'));
      final snapshot = recipeFromSnapshot(recipeSnapshot(recipe));
      expect(snapshot.ingredients.length, recipe.ingredients.length);
      expect(snapshot.mealTypes, recipe.mealTypes);
      expect(snapshot.caloriesPerServing, recipe.caloriesPerServing);
      if (record['kind'] == 'dinner') {
        expect(isDinnerRecipe(recipe), isTrue);
        dinners++;
      } else {
        expect(isDinnerRecipe(recipe), isFalse);
        expect(recipe.categories, contains(record['kind']));
      }
    }
    expect(dinners, 100);
    expect(qualityIssues, isEmpty);
    expect(records.where((r) => r['kind'] == 'dessert'), hasLength(10));
    expect(records.where((r) => r['kind'] == 'starter'), hasLength(10));
  });
}
