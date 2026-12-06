import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/cooking_step_context.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

void main() {
  const recipe = Recipe(
    id: 'context',
    name: 'Reispfanne',
    minutes: 20,
    servings: 2,
    ingredients: [
      IngredientAmount('rice', 'Reis', 150, 'g', stepKey: 'rice'),
      IngredientAmount('vinegar', 'Reisessig', 10, 'ml'),
      IngredientAmount('tomato', 'Tomaten', 200, 'g'),
    ],
    steps: [],
  );

  test(
    'explicit references keep the scaled amount after ingredient replacement',
    () {
      final ingredients = ingredientsForCookingStep(
        recipe,
        '{{ingredient:rice}} garen und Tomaten zugeben.',
        portions: 4,
      );
      expect(ingredients.map((item) => item.ingredientId), ['rice', 'tomato']);
      expect(ingredients.map((item) => item.quantity), [300, 400]);
    },
  );

  test(
    'legacy text matches whole names without confusing Reis and Reisessig',
    () {
      final ingredients = ingredientsForCookingStep(
        recipe,
        'Mit REISESSIG abschmecken.',
        portions: 2,
      );
      expect(ingredients.map((item) => item.ingredientId), ['vinegar']);
      expect(
        ingredientsForCookingStep(recipe, 'Alles servieren.', portions: 2),
        isEmpty,
      );
    },
  );

  test(
    'time ranges suggest their upper value and support German time units',
    () {
      expect(suggestedCookingSeconds('10–12 Minuten garen.'), 720);
      expect(suggestedCookingSeconds('10 bis 15 Min. backen.'), 900);
      expect(suggestedCookingSeconds('1,5 Stunden ruhen lassen.'), 5400);
      expect(suggestedCookingSeconds('30 Sekunden rühren.'), 30);
      expect(suggestedCookingSeconds('10 Minuten köcheln.'), 600);
    },
  );

  test(
    'missing or ambiguous times never create an automatic five-minute timer',
    () {
      expect(suggestedCookingSeconds('200 g Reis kochen.'), isNull);
      expect(
        suggestedCookingSeconds('5 Minuten braten, dann 10 Minuten backen.'),
        isNull,
      );
      expect(suggestedCookingSeconds('0 Minuten warten.'), isNull);
      expect(suggestedCookingSeconds('48 Stunden marinieren.'), isNull);
    },
  );
}
