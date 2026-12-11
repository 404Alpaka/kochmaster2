import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/recipes/domain/recipe_quality.dart';

void main() {
  Recipe recipe({
    List<IngredientAmount> ingredients = const [
      IngredientAmount('rice', 'Reis', 100, 'g'),
    ],
    List<String> steps = const ['Reis in Wasser 15 Minuten garen.'],
    String name = 'Reispfanne',
  }) => Recipe(
    id: 'q',
    name: name,
    minutes: 20,
    servings: 2,
    ingredients: ingredients,
    steps: steps,
  );
  test('Complete recipes pass while invalid amounts and missing steps block automatic suggestions', () {
    expect(inspectRecipeQuality(recipe()).issues, isEmpty);
    expect(
      inspectRecipeQuality(
        recipe(ingredients: const [IngredientAmount('rice', 'Reis', 0, 'g')]),
      ).hasBlockingIssues,
      isTrue,
    );
    expect(
      inspectRecipeQuality(recipe(steps: const [])).hasBlockingIssues,
      isTrue,
    );
  });
  test('Missing title ingredient and terse instructions are review hints', () {
    final report = inspectRecipeQuality(
      recipe(name: 'Hähnchen mit Reis', steps: const ['Zubereiten.']),
    );
    expect(
      report.issues.map((issue) => issue.code),
      containsAll(['title_ingredient', 'short_steps']),
    );
    expect(report.hasBlockingIssues, isFalse);
  });
  test('Broken ingredient references block publication readiness', () {
    expect(
      inspectRecipeQuality(
        recipe(steps: const ['{{ingredient:missing}} garen.']),
      ).issues.any((issue) => issue.code == 'reference' && issue.blocking),
      isTrue,
    );
  });
  test(
    'Naturtofu and explicit egg-free noodles do not trigger false warnings',
    () {
      final tofu = recipe(
        name: 'Tofu-Gemüse-Pfanne',
        ingredients: const [IngredientAmount('tofu', 'Naturtofu', 200, 'g')],
      );
      expect(
        inspectRecipeQuality(tofu).issues
            .any((i) => i.code == 'title_ingredient'),
        isFalse,
      );
      final noodles = recipeFromSnapshot({
        ...recipeSnapshot(
          recipe(
            ingredients: const [
              IngredientAmount('pasta', 'Hartweizennudeln ohne Ei', 200, 'g'),
            ],
          ),
        ),
        'verified_diets': ['Vegan', 'Vegetarisch'],
      });
      expect(
        inspectRecipeQuality(noodles).issues.any((i) => i.code == 'diet'),
        isFalse,
      );
      final withEgg = recipeFromSnapshot({
        ...recipeSnapshot(noodles),
        'ingredients': [
          ...(recipeSnapshot(noodles)['ingredients'] as List),
          {
            'ingredient_id': 'egg',
            'name': 'Eier',
            'quantity': 1,
            'unit': 'Stück',
          },
        ],
      });
      expect(
        inspectRecipeQuality(withEgg).issues.any((i) => i.code == 'diet'),
        isTrue,
      );
    },
  );
}
