import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/home_recipe_suggestion.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

void main() {
  final today = DateTime(2026, 12, 11);
  const spinach = Recipe(
    id: 'spinach',
    name: 'Spinat-Pasta',
    minutes: 20,
    servings: 2,
    ingredients: [
      IngredientAmount('spinach', 'Spinat', 200, 'g'),
      IngredientAmount('pasta', 'Nudeln', 200, 'g'),
    ],
    steps: ['Garen.'],
  );
  const rice = Recipe(
    id: 'rice',
    name: 'Reispfanne',
    minutes: 15,
    servings: 2,
    ingredients: [IngredientAmount('rice', 'Reis', 200, 'g')],
    steps: ['Garen.'],
  );
  Map<String, dynamic> stock(String id, String amount, {String? expires}) => {
    'ingredientId': id,
    'name': id == 'spinach' ? 'Spinat' : id,
    'amount': amount,
    'expires': ?expires,
  };

  test(
    'Prioritizes a due ingredient and accurately reports missing amounts',
    () {
      final result = homeRecipeSuggestion(
        recipes: [rice, spinach],
        pantry: [
          stock('spinach', '100 g', expires: '2026-12-11'),
          stock('rice', '500 g'),
        ],
        portions: 4,
        today: today,
      )!;
      expect(result.match.recipe.id, 'spinach');
      expect(result.urgentIngredients, ['Spinat']);
      expect(result.match.portions, 4);
      expect(result.match.missingCount, 2);
      expect(result.match.matches.first.missingQuantity, 300);
    },
  );
  test('Expired and invalid dates cannot supply a recipe', () {
    final result = homeRecipeSuggestion(
      recipes: [spinach],
      pantry: [
        stock('spinach', '500 g', expires: '2026-12-10'),
        stock('pasta', '500 g', expires: 'invalid'),
      ],
      portions: 2,
      today: today,
    );
    expect(result, isNull);
  });
  test('Empty stock and no matching recipe do not invent a recommendation', () {
    expect(
      homeRecipeSuggestion(
        recipes: [rice],
        pantry: [],
        portions: 2,
        today: today,
      ),
      isNull,
    );
    expect(
      homeRecipeSuggestion(
        recipes: [rice],
        pantry: [stock('spinach', '200 g')],
        portions: 2,
        today: today,
      ),
      isNull,
    );
  });
  test('Zero quantity due lots cannot give priority to other lots', () {
    final result = homeRecipeSuggestion(
      recipes: [spinach, rice],
      pantry: [
        stock('spinach', '0 g', expires: '2026-12-11'),
        stock('spinach', '500 g'),
        stock('rice', '500 g'),
      ],
      portions: 2,
      today: today,
    )!;
    expect(result.match.recipe.id, 'rice');
    expect(result.urgentIngredients, isEmpty);
    expect(result.match.immediatelyCookable, isTrue);
  });
}
