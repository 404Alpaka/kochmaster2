import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_alternatives.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/recipes/domain/ingredient_substitutions.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/build_shopping_list.dart';

Recipe dish(
  String id,
  List<IngredientAmount> ingredients, {
  int servings = 2,
  List<String> steps = const ['Gemüse garen.'],
  Set<String> categories = const {'main'},
}) => Recipe(
  id: id,
  name: id,
  minutes: 20,
  servings: servings,
  ingredients: ingredients,
  steps: steps,
  categories: categories,
  verifiedAllergens: const {},
  verifiedDiets: const {'Vegan', 'Vegetarisch'},
);

const broccoli = IngredientAmount('broccoli', 'Brokkoli', 400, 'g');
const cauliflower = IngredientAmount('cauliflower', 'Blumenkohl', 400, 'g');
const rice = IngredientAmount('rice', 'Reis', 100, 'g');

void main() {
  const substitutions = IngredientSubstitutions();
  final original = dish('Reispfanne', const [broccoli, rice]);
  final soup = dish('Suppe', const [broccoli]);
  final cauliflowerSoup = dish('Blumenkohlsuppe', const [cauliflower]);

  MealStock stock({
    List<IngredientAmount> purchases = const [broccoli, rice],
    List<IngredientAmount> reserved = const [],
    List<Map<String, dynamic>> pantry = const [],
    List<IngredientAmount> consumed = const [],
  }) => MealStock(
    pantry: pantry,
    purchases: purchases,
    reserved: reserved,
    date: DateTime(2026, 12, 5),
    consumedPurchases: consumed,
    knownIngredients: const [broccoli, cauliflower, rice],
  );
  List<MealAlternative> suggest(
    MealStock stock, {
    int portions = 2,
    List<Recipe>? recipes,
  }) => const MealAlternatives().suggest(
    current: PlannedMeal(original, portions),
    recipes: recipes ?? [soup, cauliflowerSoup],
    stock: stock,
    allows: (r) => matchesVerifiedRestrictions(r, 'Vegan', {}),
  );

  test(
    'only fully covered alternatives qualify, scaling and reserving quantities',
    () {
      expect(suggest(stock()).map((a) => a.recipe.id), [
        'Suppe',
        'Blumenkohlsuppe',
      ]);
      expect(suggest(stock(), portions: 4), isEmpty);
      expect(
        suggest(
          stock(
            reserved: const [IngredientAmount('broccoli', 'Brokkoli', 1, 'g')],
          ),
        ),
        isEmpty,
      );
      expect(
        suggest(
          stock(
            purchases: const [
              IngredientAmount('broccoli', 'Brokkoli', 0.4, 'kg'),
            ],
          ),
        ).length,
        2,
      );
    },
  );

  test(
    'automatic substitutions use available stock and update instructions',
    () {
      final alternatives = suggest(stock());
      final adapted = alternatives.last;
      expect(adapted.substitutions.single.replacement.ingredientId, 'broccoli');
      expect(adapted.recipe.ingredients.single.ingredientId, 'broccoli');
      expect(adapted.recipe.steps.last, contains('Blumenkohl durch Brokkoli'));
    },
  );

  test('a shared stock quantity cannot cover two demands or duplicate ingredient rows', () {
    final both = dish('Beides', const [broccoli, cauliflower]);
    final duplicate = dish('Doppelt', const [broccoli, broccoli]);
    expect(suggest(stock(), recipes: [both, duplicate]), isEmpty);
  });

  test(
    'simultaneous substitutions never cascade into another ingredient demand',
    () {
      const penne = IngredientAmount('penne', 'Penne', 100, 'g');
      const fusilli = IngredientAmount('fusilli', 'Fusilli', 200, 'g');
      const spaghetti = IngredientAmount('spaghetti', 'Spaghetti', 200, 'g');
      final mixed = dish(
        'Gemischte Pasta',
        [penne, fusilli],
        steps: ['Penne und Fusilli getrennt kochen.'],
      );
      final available = MealStock(
        pantry: [],
        reserved: [],
        date: DateTime.now(),
        purchases: const [
          IngredientAmount('fusilli', 'Fusilli', 100, 'g'),
          spaghetti,
        ],
        knownIngredients: const [penne, fusilli, spaghetti],
      );
      final result = const MealAlternatives()
          .suggest(
            current: PlannedMeal(original, 2),
            recipes: [mixed],
            stock: available,
            allows: (_) => true,
          )
          .single;
      expect(result.recipe.ingredients.map((i) => i.ingredientId), [
        'fusilli',
        'spaghetti',
      ]);
      expect(result.recipe.ingredients.map((i) => i.quantity), [100, 200]);
      expect(
        result.recipe.steps.first,
        'Fusilli und Spaghetti getrennt kochen.',
      );
      expect(result.recipe.ingredients.every(available.covers), isTrue);
    },
  );

  test(
    'explicit spoon quantities match without guessing ml or package contents',
    () {
      final oily = dish('Gemüsepfanne', const [
        broccoli,
        IngredientAmount('olive', 'Olivenöl', 1, 'EL'),
      ]);
      final available = MealStock(
        pantry: [],
        reserved: [],
        date: DateTime.now(),
        purchases: const [
          broccoli,
          IngredientAmount('rapeseed', 'Rapsöl', 1, 'EL'),
        ],
        knownIngredients: const [
          broccoli,
          IngredientAmount('rapeseed', 'Rapsöl', 1, 'EL'),
        ],
      );
      final result = const MealAlternatives()
          .suggest(
            current: PlannedMeal(original, 2),
            recipes: [oily],
            stock: available,
            allows: (_) => true,
          )
          .single;
      expect(result.substitutions.single.replacement.ingredientId, 'rapeseed');
      expect(
        available.covers(const IngredientAmount('rapeseed', 'Rapsöl', 1, 'TL')),
        isFalse,
      );
      expect(
        available.covers(
          const IngredientAmount('rapeseed', 'Rapsöl', 15, 'ml'),
        ),
        isFalse,
      );
    },
  );

  test(
    'pantry expiry, opaque packages and consumed purchases do not imply stock',
    () {
      expect(
        suggest(
          stock(
            purchases: [],
            pantry: [
              {
                'ingredientId': 'broccoli',
                'name': 'Brokkoli',
                'amount': '400 g',
                'expires': '2026-12-04',
              },
              {
                'ingredientId': 'broccoli',
                'name': 'Brokkoli',
                'amount': '1 Packung',
              },
            ],
          ),
        ),
        isEmpty,
      );
      expect(suggest(stock(consumed: const [broccoli])), isEmpty);
      expect(
        suggest(
          stock(
            purchases: [],
            pantry: [
              {'name': 'Brokkoli', 'amount': '400 g', 'expires': '2026-12-05'},
            ],
          ),
        ).length,
        2,
      );
    },
  );

  test('ambiguous unlinked pantry names cannot supply two ingredient IDs', () {
    final ambiguous = MealStock(
      pantry: [
        {'name': 'Brokkoli', 'amount': '400 g'},
      ],
      purchases: [],
      reserved: [],
      date: DateTime(2026, 12, 5),
      knownIngredients: const [
        broccoli,
        IngredientAmount('other', 'Brokkoli', 1, 'g'),
      ],
    );
    expect(ambiguous.covers(broccoli), isFalse);
  });

  test('basket, checks and real recipe survive repeated swaps and JSON restoration', () {
    final current = PlannedMeal(original, 4, eatLeftoversNextDay: true);
    final replacement = MealAlternative(soup, [], 1).replace(current);
    final again = MealAlternative(cauliflowerSoup, [], 0).replace(replacement);
    final before = buildShoppingList([current]);
    final after = buildShoppingList([again]);
    expect(after.map(ingredientTextForTest), before.map(ingredientTextForTest));
    final checks = {('broccoli', 'g'), ('rice', 'g')};
    expect(retainCheckedItems([current], [again], checks), checks);
    final restored = WeeklyPlan.fromJson(
      jsonDecode(
        jsonEncode(WeeklyPlan(meals: {0: again}, checked: checks).toJson()),
      ) as Map<String, dynamic>,
      [],
    );
    final meal = restored.meals[0]!;
    expect(meal.recipe.id, cauliflowerSoup.id);
    expect(meal.cookingIngredients.single.quantity, 800);
    expect(meal.cookingIngredients.single.ingredientId, 'cauliflower');
    expect(
      buildShoppingList([meal]).map(ingredientTextForTest),
      before.map(ingredientTextForTest),
    );
    expect(restored.checked, checks);
    expect(meal.eatLeftoversNextDay, isTrue);
    expect(buildShoppingList([meal.withServings(2)]).first.quantity, 400);
    expect(meal.withServings(2).shoppingSnapshot, isNull);
    expect(
      buildShoppingList([meal.withServings(2)]).single.ingredientId,
      'cauliflower',
    );
  });

  test(
    'linked ingredient references and separate step amounts remain valid',
    () {
      final linked = dish(
        'Röschen',
        const [
          IngredientAmount('broccoli', 'Brokkoli', 100, 'g', stepKey: 'first'),
          IngredientAmount('broccoli', 'Brokkoli', 300, 'g', stepKey: 'second'),
        ],
        steps: [
          '{{ingredient:first}} garen. Brokkoli schneiden. Brokkolipulver bleibt.',
          '{{ingredient:second}} anbraten.',
        ],
      );
      final option = substitutions
          .suggestions(
            recipe: linked,
            ingredient: broccoli,
            knownIngredients: [cauliflower],
          )
          .single;
      final adjusted = substitutions.apply(linked, option);
      expect(
        renderedRecipeSteps(adjusted, portions: 4).first,
        '200 g Blumenkohl garen. Blumenkohl schneiden. Brokkolipulver bleibt.',
      );
      expect(
        renderedRecipeSteps(adjusted, portions: 4)[1],
        '600 g Blumenkohl anbraten.',
      );
      expect(linked.ingredients.first.ingredientId, 'broccoli');
    },
  );

  test(
    'culinary context and verified restrictions constrain substitutions',
    () {
      const zucchini = IngredientAmount('zucchini', 'Zucchini', 200, 'g');
      expect(
        substitutions.suggestions(
          recipe: dish('Zucchinikuchen', [zucchini], categories: {'cake'}),
          ingredient: zucchini,
        ),
        isEmpty,
      );
      expect(
        substitutions.suggestions(
          recipe: dish('Zucchinisalat', [zucchini], categories: {'salad'}),
          ingredient: zucchini,
        ),
        isEmpty,
      );
      expect(
        substitutions.suggestions(
          recipe: original,
          ingredient: const IngredientAmount('egg', 'Eier', 2, 'Stück'),
        ),
        isEmpty,
      );
      expect(
        substitutions.suggestions(
          recipe: original,
          ingredient: const IngredientAmount(
            'broccoli',
            'Brokkoli',
            1,
            'Packung',
          ),
        ),
        isEmpty,
      );
      final pasta = dish('Pasta', const [
        IngredientAmount('pasta', 'Nudeln', 200, 'g'),
      ]);
      final changed = substitutions.apply(
        pasta,
        substitutions
            .suggestions(recipe: pasta, ingredient: pasta.ingredients.single)
            .first,
      );
      expect(
        matchesVerifiedRestrictions(changed, 'Ohne Einschränkung', {'Gluten'}),
        isFalse,
      );
      expect(matchesVerifiedRestrictions(changed, 'Vegan', {}), isFalse);
    },
  );

  test('a legacy weekly plan keeps its ordinary shopping behaviour', () {
    final loaded = WeeklyPlan.fromJson({
      'meals': [
        {'day': 0, 'recipe': recipeSnapshot(original), 'servings': 2},
      ],
      'checked': [],
    }, []);
    expect(loaded.meals[0]!.shoppingSnapshot, isNull);
    expect(
      buildShoppingList(loaded.meals.values).map(ingredientTextForTest),
      buildShoppingList([PlannedMeal(original, 2)]).map(ingredientTextForTest),
    );
  });
}

String ingredientTextForTest(IngredientAmount i) =>
    '${i.ingredientId}|${i.quantity}|${i.unit}';
