import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/pantry_recipe_matcher.dart';
import 'package:kochmaster/features/meal_planning/domain/pantry_cooking.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'rewe_planning_test.dart' as prices;

void main() {
  final today = DateTime(2026, 12, 8);
  List<PantryRecipeMatch> select(List<Recipe> recipes, {int portions = 2}) =>
      const PantryRecipeMatcher().match(
        recipes: recipes,
        portions: portions,
        today: today,
        pantry: [
          {
            'name': 'TOMATE MINI RIS',
            'amount': '0,25 kg',
            'expires': '2026-12-10',
          },
          {'name': 'Tomaten', 'amount': '1 kg', 'expires': '2026-12-07'},
          {'name': 'Tomaten', 'amount': '1 kg', 'expires': 'kaputt'},
          {'name': 'Reis', 'amount': '1 Packung'},
          {'name': 'Butter', 'amount': '50 g'},
          {'name': 'RD-HACKFLEISCH', 'amount': '500 g'},
        ],
      );
  test(
    'Only usable lots contribute to expiry, quantity and portion filters',
    () {
      final recipes = [
        prices.meal('Suppe'),
        prices.meal('Reis', ingredient: 'rice', name: 'Reis'),
        prices.meal(
          'Butter',
          ingredient: 'butter',
          name: 'Butter',
          amount: 20,
          minutes: 10,
        ),
      ];
      final matches = select(recipes);
      expect(matches.where(PantryCookingFilter.ready.accepts), hasLength(2));
      expect(
        matches.where(PantryCookingFilter.urgent.accepts).single.recipe.id,
        'Suppe',
      );
      expect(
        pantryCookingIdeas(
          matches,
          preferred: {'TOMATE MINI RIS'},
        ).single.match.recipe.id,
        'Suppe',
      );
      expect(
        pantryCookingIdeas(matches, maxMinutes: 15).single.match.recipe.id,
        'Butter',
      );
      final scaled = select(
        recipes,
        portions: 4,
      ).where(PantryCookingFilter.one.accepts).single;
      expect(scaled.matches.single.missingQuantity, 150);
      expect(scaled.firstDue, 2);
    },
  );
  test('Price just the shortfall in whole packs, exclude unknown totals under a limit', () {
    final matches = select([
      prices.meal('Suppe', amount: 750),
      prices.meal('Reis', ingredient: 'rice', name: 'Reis'),
      prices.meal('Salat'),
    ]);
    final ideas = pantryCookingIdeas(matches, prices: prices.context());
    expect(
      ideas.singleWhere((i) => i.match.recipe.id == 'Suppe').extraCents,
      149,
    );
    expect(
      ideas.singleWhere((i) => i.match.recipe.id == 'Reis').extraCents,
      isNull,
    );
    expect(
      pantryCookingIdeas(
        matches,
        prices: prices.context(),
        maxExtraCents: 148,
      ).single.match.recipe.id,
      'Salat',
    );
    expect(
      pantryCookingIdeas(matches, maxExtraCents: 2000).single.extraCents,
      0,
    );
  });
  test(
    'Leftovers prioritise dated stock, minimum shopping and empty packs',
    () {
      final matches = select([
        prices.meal('A', amount: 100),
        prices.meal('B', amount: 250),
        prices.meal('C', amount: 450),
        prices.meal('D', ingredient: 'butter', name: 'Butter', amount: 50),
        prices.meal('E', ingredient: 'rice', name: 'Reis'),
      ]);
      expect(
        pantryCookingIdeas(
          matches,
          useLeftovers: true,
        ).map((i) => i.match.recipe.id),
        ['B', 'A', 'C', 'D'],
      );
      expect(
        pantryCookingIdeas(
          matches,
          useLeftovers: true,
          maxExtraCents: 0,
        ).map((i) => i.match.recipe.id),
        ['B', 'A', 'D'],
      );
      expect(pantryCookingIdeas(matches).last.match.recipe.id, 'E');
    },
  );
  test('Replacement hints do not count as fully covered stock', () {
    final match = select([
      prices.meal(
        'Hack',
        ingredient: 'mix',
        name: 'Gemischtes Hackfleisch',
        amount: 300,
      ),
    ]).single;
    expect(PantryCookingFilter.alternatives.accepts(match), isTrue);
    expect(PantryCookingFilter.ready.accepts(match), isFalse);
  });
}
