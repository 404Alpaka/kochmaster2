import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/receipt_history.dart';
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

  test('Waste and spending promote usable stock without double counting manual costs', () {
    final habits = KitchenHabits.fromRecords(
      today: today,
      ingredients: {'spinach': 'Spinat', 'rice': 'Reis'},
      budget: 100,
      manual: {'2026-12-07': 60, '2026-11-30': 110, '2026-11-23': 115},
      receipts: [
        {'week': '2026-12-07', 'amountCents': 2000},
      ],
      reviews: {
        '2026-12-07': {
          'waste': [
            {'name': 'Spinat', 'quantity': '100'},
          ],
        },
        '2026-11-30': {
          'expensesComplete': true,
          'expenses': [
            {'amount': '40,00'},
          ],
        },
      },
    );
    expect(habits.tightBudget, isTrue);
    expect(habits.repeatedOverrun, isFalse);
    final results = personalRecipeRecommendations(
      eligibleRecipes: [rice, spinach],
      pantry: [
        stock('rice', '200 g'),
        stock('spinach', '200 g'),
        stock('pasta', '200 g'),
      ],
      portions: 2,
      today: today,
      ratings: const {},
      favorites: const {},
      habits: habits,
    );
    expect(results.first.recipe.id, 'spinach');
    expect(results.first.reasons.join(' '), contains('weggeworfen'));
    expect(results.last.reasons.join(' '), contains('80 %'));
    expect(results.last.reasons.join(' '), isNot(contains('weggeworfen')));
  });

  test('Habits count distinct recent dates and respect negative feedback', () {
    List<PersonalRecipeRecommendation> rank({
      bool repeat = false,
      bool reject = false,
    }) => personalRecipeRecommendations(
      eligibleRecipes: [rice, spinach],
      pantry: const [],
      portions: 2,
      today: today,
      ratings: const {},
      favorites: const {},
      purchases: [
        for (final date in [
          '2026-12-10',
          '2026-12-10',
          '2026-12-12',
          '2026-09-12',
          null,
          if (repeat) '2026-12-09',
        ])
          ReceiptPrice('Reis', 'REWE', date, 199, '500 g', 'rice'),
      ],
      cooked: [
        for (final date in [
          '2026-12-08',
          '2026-12-08',
          if (repeat) '2026-12-07',
        ])
          {'recipeId': 'spinach', 'date': date},
      ],
      rejections: {if (reject) 'spinach': 1},
    );
    expect(rank(), isEmpty);
    final results = rank(repeat: true);
    expect(results.first.reasons, [
      'In den letzten 90 Tagen an 2 Tagen gekocht',
    ]);
    expect(results.last.reasons, ['Häufig gekauft: Reis']);
    expect(rank(repeat: true, reject: true).single.recipe.id, 'rice');
  });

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
  test('Personal ranking credits pantry and feedback without reviving excluded recipes', () {
    final results = personalRecipeRecommendations(
      eligibleRecipes: [rice, spinach],
      pantry: [
        stock('spinach', '200 g', expires: '2026-12-11'),
        stock('rice', '500 g', expires: '2026-12-10'),
      ],
      portions: 2,
      today: today,
      ratings: const {'spinach': 4, 'rice': 2, 'not-eligible': 5},
      favorites: const {'not-eligible'},
    );
    expect(results.map((e) => e.recipe.id), ['spinach']);
    expect(results.single.reasons, contains('Bald verbrauchen: Spinat'));
    expect(results.single.reasons, contains('1 von 2 Zutaten da'));
    expect(results.single.reasons, contains('Von dir gut bewertet'));
  });

  test(
    'Personal recommendations work with feedback even before pantry setup',
    () {
      final results = personalRecipeRecommendations(
        eligibleRecipes: [rice, spinach],
        pantry: const [],
        portions: 2,
        today: today,
        ratings: const {'spinach': 5},
        favorites: const {'rice'},
        deferred: const {'spinach'},
      );
      expect(results.single.recipe.id, 'rice');
      expect(results.single.reasons, ['Dein Favorit']);
    },
  );
  test('Explains a single partially available ingredient in the singular', () {
    final results = personalRecipeRecommendations(
      eligibleRecipes: [rice],
      pantry: [stock('rice', '50 g')],
      portions: 2,
      today: today,
      ratings: const {},
      favorites: const {},
    );
    expect(results.single.reasons, ['1 Zutat teilweise vorrätig']);
  });
}
