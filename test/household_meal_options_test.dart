import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/recipes/domain/recipe_quality.dart';
import 'package:kochmaster/features/meal_planning/domain/household_meal_options.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_diner.dart';
import 'package:kochmaster/features/meal_planning/domain/weekly_planner.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/shopping/domain/build_shopping_list.dart';
import 'package:kochmaster/features/meal_planning/domain/cooking_step_context.dart';

Recipe meal(
  String id,
  String ingredient, {
  Set<String> allergens = const {},
  Set<String>? mealTypes,
}) => Recipe(
  id: id,
  name: id,
  minutes: 20,
  activeMinutes: 10,
  servings: 2,
  mealTypes: mealTypes,
  categories: const {'main'},
  verifiedDiets: const {'Vegetarisch', 'Vegan'},
  verifiedAllergens: allergens,
  ingredients: [
    const IngredientAmount('rice', 'Reis', 100, 'g', stepKey: 'rice'),
    IngredientAmount(ingredient, ingredient, 100, 'g', stepKey: 'extra'),
  ],
  steps: [
    '{{ingredient:rice}} 10 Minuten kochen.',
    '{{ingredient:extra}} klein schneiden und zugeben.',
  ],
);
PlanningDiner person(
  String id, {
  Set<String> dislikes = const {},
  Set<String> exclusions = const {},
}) => PlanningDiner(
  id: id,
  name: id,
  confirmed: true,
  dislikes: dislikes,
  exclusions: exclusions,
);
Recipe withTomatoRule(Recipe r) => recipeFromSnapshot({
  ...recipeSnapshot(r),
  'adaptation_rules': [
    {
      'id': 'without-tomato',
      'basis': recipeAdaptationBasis(r),
      'kind': 'separate',
      'ingredients': [
        {
          'ingredient_id': 'rice',
          'name': 'Reis',
          'quantity': 100,
          'unit': 'g',
          'step_key': 'rice',
        },
      ],
      'steps': [
        '{{ingredient:rice}} 10 Minuten kochen. Ohne Tomaten servieren.',
      ],
      'note': 'Tomaten erst auf die anderen Teller geben.',
      'extra_minutes': 5,
      'compatible_diets': ['Vegetarisch', 'Vegan'],
      'added_allergens': [],
    },
  ],
});

void main() {
  test('All 88 recipes have explicit meal types and all 13 curated rules match their exact food', () {
    final catalog = jsonDecode(
      File('supabase/data/recipe_enrichment_20261207.json').readAsStringSync(),
    ) as Map;
    final features = jsonDecode(
      File('supabase/data/household_recipe_features_20261207.json')
          .readAsStringSync(),
    ) as Map;
    final definitions = {
      for (final e in features['recipes'] as List) e['id']: e,
    };
    var dinners = 0, adaptations = 0;
    for (final e in catalog['recipes'] as List) {
      final data = Map<String, dynamic>.from(e['recipe'] as Map);
      final feature = definitions[data['id']] as Map;
      data['meal_types'] = feature['meal_types'];
      data['adaptation_rules'] = feature['adaptation_rules'];
      final recipe = recipeFromSnapshot(data);
      expect(recipe.mealTypes, isNotEmpty, reason: recipe.name);
      if (isDinnerRecipe(recipe)) dinners++;
      for (final rule in recipe.adaptationRules) {
        adaptations++;
        expect(
          rule['basis'],
          recipeAdaptationBasis(recipe),
          reason: recipe.name,
        );
        final child = recipeFromSnapshot({
          ...recipeSnapshot(recipe),
          'ingredients': rule['ingredients'],
          'steps': rule['steps'],
          'adaptation_rules': [],
        });
        expect(
          inspectRecipeQuality(child).hasBlockingIssues,
          isFalse,
          reason: recipe.name,
        );
        expect(
          renderedRecipeSteps(child).join('\n'),
          isNot(contains('[Zutat entfernt]')),
        );
      }
    }
    expect(dinners, 82);
    expect(adaptations, 13);
  });
  test(
    'Four profiles produce three ordinary and one reviewed tomato-free portion',
    () {
      final r = withTomatoRule(meal('Wrap', 'Tomaten'));
      final diners = [
        person('Anna', dislikes: {'Tomate'}),
        person('Ben'),
        person('Clara'),
        person('David'),
      ];
      final options = householdMealOptions(
        catalog: [r],
        diners: diners,
        mode: HouseholdMealMode.adapt,
        canUse: (_) => true,
      );
      expect(options, hasLength(1));
      final adapted = options.single;
      expect(householdRecipeAllows(adapted, diners), isTrue);
      expect(inspectRecipeQuality(adapted).hasBlockingIssues, isFalse);
      expect(
        adapted.householdVariants.map((g) => g.portions),
        containsAll([1, 3]),
      );
      final list = buildShoppingList([PlannedMeal(adapted, 4)]);
      expect(list.firstWhere((i) => i.name == 'Tomaten').quantity, 150);
      expect(list.firstWhere((i) => i.name == 'Reis').quantity, 200);
      final instructions = renderedRecipeSteps(adapted, portions: 8).join('\n');
      expect(instructions, contains('6 Portionen für Ben, Clara, David'));
      expect(instructions, contains('300 g Tomaten'));
      expect(instructions, contains('100 g Reis'));
      expect(instructions, isNot(contains('{{')));
      final step = adapted.steps.firstWhere((s) => s.contains('group1:extra'));
      expect(
        ingredientsForCookingStep(adapted, step, portions: 4).single.quantity,
        150,
      );
      final restored = WeeklyPlan.fromJson(
        jsonDecode(
          jsonEncode(WeeklyPlan(meals: {0: PlannedMeal(adapted, 4)}).toJson()),
        ) as Map<String, dynamic>,
        [],
      );
      expect(
        renderedRecipeSteps(restored.meals[0]!.recipe, portions: 8).join('\n'),
        instructions,
      );
    },
  );
  test('Strict mode excludes dislikes; stale rules and essential ingredients are never removed', () {
    final r = withTomatoRule(meal('Wrap', 'Tomaten'));
    final d = person('Anna', dislikes: {'Tomaten'});
    expect(recipeForDiner(r, d, HouseholdMealMode.together), isNull);
    final changed = recipeFromSnapshot({
      ...recipeSnapshot(r),
      'steps': ['Geänderte Kochanleitung'],
    });
    expect(recipeForDiner(changed, d, HouseholdMealMode.adapt), isNull);
    expect(
      recipeForDiner(
        meal('Tomatensuppe', 'Tomaten'),
        d,
        HouseholdMealMode.adapt,
      ),
      isNull,
    );
  });
  test('A dislike adaptation cannot waive fixed exclusions', () {
    final r = withTomatoRule(meal('Wrap', 'Tomaten', allergens: {'Milch'}));
    expect(
      recipeForDiner(
        r,
        person('Anna', dislikes: {'Tomaten'}, exclusions: {'Milch'}),
        HouseholdMealMode.adapt,
      ),
      isNull,
    );
  });
  test(
    'Two dishes are assigned per person and only when allowed and necessary',
    () {
      final catalog = [
        meal('Tomatenreis', 'Tomaten', allergens: {'Milch'}),
        meal('Pilzreis', 'Pilze'),
      ];
      final diners = [
        person('Anna', dislikes: {'Tomaten'}, exclusions: {'Milch'}),
        person('Ben', dislikes: {'Pilze'}),
      ];
      expect(
        householdMealOptions(
          catalog: catalog,
          diners: diners,
          mode: HouseholdMealMode.adapt,
          canUse: (_) => true,
        ),
        isEmpty,
      );
      final profile = PlannerProfile(
        diners: diners,
        householdMode: HouseholdMealMode.twoMeals,
      );
      final result = const WeeklyPlanner().generate(
        catalog: catalog,
        days: {0: PlannerDay(DateTime(2026, 12, 7), servings: 2)},
        profile: profile,
      );
      expect(result.recipes, hasLength(1));
      final r = result.recipes[0]!;
      expect(r.householdVariants, hasLength(2));
      expect(householdRecipeAllows(r, diners), isTrue);
      expect(r.minutes, 40);
      expect(result.recipes[0]!.originIds, {'Tomatenreis', 'Pilzreis'});
      final common = householdMealOptions(
        catalog: [...catalog, meal('Brokkolireis', 'Brokkoli')],
        diners: diners,
        mode: HouseholdMealMode.twoMeals,
        canUse: (_) => true,
      );
      expect(common.single.id, 'Brokkolireis');
    },
  );
  test(
    'Daily attendance excludes absent preferences and adjusts eligibility',
    () {
      final catalog = [meal('Tomatenreis', 'Tomaten')];
      final profile = PlannerProfile(
        diners: [
          person('Anna', dislikes: {'Tomaten'}),
          person('Ben'),
        ],
      );
      final result = const WeeklyPlanner().generate(
        catalog: catalog,
        days: {
          0: PlannerDay(DateTime(2026, 12, 7), servings: 1, dinerIds: {'Ben'}),
        },
        profile: profile,
      );
      expect(result.recipes[0]?.id, 'Tomatenreis');
      expect(
        const WeeklyPlanner()
            .generate(
              catalog: catalog,
              days: {0: PlannerDay(DateTime(2026, 12, 7), dinerIds: {})},
              profile: profile,
            )
            .recipes,
        isEmpty,
      );
    },
  );
  test(
    'Sweet pancakes are excluded and explicitly savory pancakes are dinner',
    () {
      expect(isDinnerRecipe(meal('Pancakes mit Beeren', 'Mehl')), isFalse);
      expect(
        isDinnerRecipe(
          meal(
            'Herzhafte Gemüsepfannkuchen',
            'Brokkoli',
            mealTypes: {'dinner'},
          ),
        ),
        isTrue,
      );
      expect(
        isDinnerRecipe(
          meal('Süße Pancakes', 'Mehl', mealTypes: {'breakfast', 'dessert'}),
        ),
        isFalse,
      );
    },
  );
  test(
    'Shared taste declarations and daily attendance survive serialization',
    () {
      final d = person('Anna', dislikes: {'Tomaten'});
      expect(PlanningDiner.fromJson(d.id, d.name, d.toJson()).dislikes, {
        'Tomaten',
      });
      final settings = HouseholdMealSettings(
        mode: HouseholdMealMode.twoMeals,
        dayDiners: {
          '2026-12-07': {'Anna'},
        },
      );
      expect(
        HouseholdMealSettings.fromJson(settings.toJson()).toJson(),
        settings.toJson(),
      );
    },
  );
}
