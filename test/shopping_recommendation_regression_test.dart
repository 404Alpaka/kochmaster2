import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/shopping/domain/shopping_assistant.dart';
import 'package:kochmaster/features/offers/domain/market_offer.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/meal_planning/domain/home_recipe_suggestion.dart';

import 'market_offers_test.dart' as fixture;

void main() {
  final now = DateTime(2026, 12, 15);
  List<RefillSuggestion> ideas(Map<String, dynamic> row) => suggestRefills(
    ledger: const {
      '2026-11-30:rice|g': 500,
      '2026-12-07:rice|g': 500,
      '2026-12-14:rice|g': 500,
    },
    catalog: const {'rice': 'Reis'},
    pantry: [row],
    basket: [],
    today: now,
  );
  test('known name without ID covers refill', () {
    expect(ideas({'name': 'Reis', 'amount': '1 kg'}), isEmpty);
  });
  test('expired pack with unknown quantity does not block refill', () {
    expect(
      ideas({
        'ingredientId': 'rice',
        'name': 'Reis',
        'amount': '1 Packung',
        'expires': '2026-12-14',
      }),
      hasLength(1),
    );
  });
  test('rating and deferred suppress even high stock matches', () {
    final dish = Recipe(
      id: 'r',
      name: 'Reis',
      minutes: 10,
      servings: 2,
      ingredients: const [IngredientAmount('rice', 'Reis', 200, 'g')],
      steps: const ['Kochen'],
    );
    for (final low in [true, false]) {
      expect(
        personalRecipeRecommendations(
          eligibleRecipes: [dish],
          pantry: [
            {'name': 'Reis', 'amount': '1 kg'},
          ],
          portions: 2,
          today: now,
          ratings: {'r': low ? 2 : 5},
          favorites: {'r'},
          deferred: low ? {} : {'r'},
        ),
        isEmpty,
      );
    }
  });
  test('Fresh produce labels retain variety and packaging matches', () {
    for (final title in [
      'REWE Bio Rispentomaten 500 g',
      'Cherry-Tomaten aus Spanien',
      'Tomaten 1 kg',
    ]) {
      expect(
        offerMatches(
          fixture.tomatoOffer(title: title),
          const IngredientAmount('tomato', 'Tomaten', 500, 'g'),
        ),
        isTrue,
        reason: title,
      );
    }
  });
  test('Legacy stock respects explicit unlinking and unknown amounts', () {
    expect(
      ideas({'name': 'Reis', 'amount': '1 kg', 'unlinked': true}),
      hasLength(1),
    );
    expect(ideas({'name': 'Reis', 'amount': '1 Packung'}), isEmpty);
    expect(
      ideas({'name': 'Reis', 'amount': '100 g'}).single.item.quantity,
      400,
    );
  });
  test('Personal ranking learns ingredient preferences and forgets removed feedback', () {
    Recipe meal(String id, String ingredient) => Recipe(
      id: id,
      name: id,
      minutes: 15,
      servings: 2,
      ingredients: [IngredientAmount(ingredient, ingredient, 100, 'g')],
      steps: const ['Kochen'],
    );
    final meals = [
      meal('liked', 'rice'),
      meal('z', 'rice'),
      meal('a', 'lentils'),
    ];
    List<String> rank(int? rating) => personalRecipeRecommendations(
      eligibleRecipes: meals,
      pantry: [
        for (final id in ['rice', 'lentils'])
          {'ingredientId': id, 'name': id, 'amount': '200 g'},
      ],
      portions: 2,
      today: now,
      ratings: {'liked': ?rating},
      favorites: const {},
    ).map((r) => r.recipe.id).toList();
    expect(rank(5), ['liked', 'z', 'a']);
    expect(rank(1), ['a', 'z']);
    expect(rank(null), ['a', 'liked', 'z']);
  });
  for (final title in [
    'Tomaten Mozzarella Tortelloni',
    'Tomaten Pesto',
    'Tomaten Paprika Aufstrich',
  ]) {
    test('exclude $title as fresh tomatoes', () {
      final m = fixture.testMarket;
      final prices = compareIngredientOffers(
        item: const IngredientAmount('tomato', 'Tomaten', 600, 'g'),
        markets: [m],
        batches: {
          m.key: OfferBatch(
            market: m,
            offers: [
              fixture.tomatoOffer(title: title, day: now, price: 99),
              fixture.tomatoOffer(day: now, price: 149),
            ],
            fetchedAt: now,
            complete: true,
          ),
        },
        now: now,
      );
      expect(prices[m.key]?.totalCents, 298);
    });
  }
}
