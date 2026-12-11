import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/households/domain/household_merge.dart';
import 'package:kochmaster/features/households/data/household_repository.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

import 'account_household_test.dart' as account;

void main() {
  final recipes = DemoRecipeRepository().getAll();
  final pasta = PlannedMeal(recipes.first, 2),
      rice = PlannedMeal(recipes.last, 2);
  test(
    'different days and independent checkmarks merge without overwriting',
    () {
      final base = WeeklyPlan(meals: {0: pasta, 1: rice});
      final local = WeeklyPlan(
        meals: {0: pasta.withServings(4), 1: rice},
        checked: {('pasta', 'g')},
      );
      final remote = WeeklyPlan(
        meals: {0: pasta, 1: rice.withServings(3)},
        checked: {('rice', 'g')},
      );
      final merged = mergeHouseholdWeek(base, local, remote);
      expect(merged.meals[0]!.servings, 4);
      expect(merged.meals[1]!.servings, 3);
      expect(merged.checked, {('pasta', 'g'), ('rice', 'g')});
    },
  );
  test(
    'concurrent changes to one day require a choice, including deletion',
    () {
      final base = WeeklyPlan(meals: {0: pasta});
      final local = WeeklyPlan(meals: {0: rice});
      final remote = WeeklyPlan(meals: {0: pasta.withServings(4)});
      expect(
        () => mergeHouseholdWeek(base, local, remote),
        throwsA(
          isA<HouseholdWeekConflict>().having((e) => e.days, 'days', {0}),
        ),
      );
      expect(
        mergeHouseholdWeek(
          base,
          local,
          remote,
          localChoices: {0: false},
        ).meals[0]!.servings,
        4,
      );
      expect(
        () => mergeHouseholdWeek(base, WeeklyPlan(), remote),
        throwsA(isA<HouseholdWeekConflict>()),
      );
    },
  );
  test('a changed combined shopping quantity cannot inherit an old check', () {
    final base = WeeklyPlan(meals: {0: pasta});
    final local = WeeklyPlan(meals: {0: pasta}, checked: {('pasta', 'g')});
    final remote = WeeklyPlan(meals: {0: pasta.withServings(4)});
    expect(mergeHouseholdWeek(base, local, remote).checked, isEmpty);
  });
  test(
    'stock lots and separate map fields merge; competing edits remain explicit',
    () {
      final base = <String, dynamic>{
        'pantry': [
          {
            'ingredientId': 'rice',
            'name': 'Reis',
            'amount': '500 g',
            'location': 'Trocken',
          },
          {
            'ingredientId': 'pasta',
            'name': 'Nudeln',
            'amount': '400 g',
            'location': 'Trocken',
          },
        ],
        'budget': 75,
      };
      final local = <String, dynamic>{
        'pantry': [
          {
            'ingredientId': 'rice',
            'name': 'Reis',
            'amount': '300 g',
            'location': 'Trocken',
          },
          {
            'ingredientId': 'pasta',
            'name': 'Nudeln',
            'amount': '400 g',
            'location': 'Trocken',
          },
        ],
        'budget': 75,
      };
      final remote = <String, dynamic>{
        'pantry': [
          {
            'ingredientId': 'rice',
            'name': 'Reis',
            'amount': '500 g',
            'location': 'Trocken',
          },
          {
            'ingredientId': 'pasta',
            'name': 'Nudeln',
            'amount': '200 g',
            'location': 'Trocken',
          },
        ],
        'budget': 90,
      };
      final result = mergeHouseholdData(base, local, remote);
      expect((result['pantry'] as List).map((p) => p['amount']), [
        '300 g',
        '200 g',
      ]);
      expect(result['budget'], 90);
      expect(
        () => mergeHouseholdData(base, local, {
          ...remote,
          'pantry': [
            {
              'ingredientId': 'rice',
              'name': 'Reis',
              'amount': '100 g',
              'location': 'Trocken',
            },
          ],
        }),
        throwsA(isA<HouseholdDataConflict>()),
      );
    },
  );
  test(
    'distinct recipe snapshots compare by content rather than map order',
    () {
      expect(
        householdValueEqual(
          {
            'b': 2,
            'a': {'y': 1, 'x': 3},
          },
          {
            'a': {'x': 3, 'y': 1},
            'b': 2,
          },
        ),
        isTrue,
      );
      expect(
        mergeHouseholdWeek(
          WeeklyPlan(meals: {0: pasta}),
          WeeklyPlan(meals: {0: pasta}),
          WeeklyPlan(meals: {0: rice}),
        ).meals[0]!.recipe.id,
        rice.recipe.id,
      );
    },
  );
  test('two real repository clients merge independent edits and surface overlapping ones', () async {
    final backend = account.AccountBackend();
    backend.sharedWeek = {
      ...WeeklyPlan(meals: {0: pasta, 1: rice}).toJson(),
      'revision': 1,
    };
    final a = backend.client(account.accountA),
        b = backend.client(account.accountB);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    await account.login(a);
    await account.login(b);
    final first = HouseholdWeeklyPlanRepository(a, account.householdId);
    final second = HouseholdWeeklyPlanRepository(b, account.householdId);
    final week = DateTime(2026, 12, 7);
    await first.load(week, recipes);
    await second.load(week, recipes);
    await first.save(
      week,
      WeeklyPlan(meals: {0: pasta.withServings(3), 1: rice}),
    );
    await second.save(
      week,
      WeeklyPlan(meals: {0: pasta, 1: rice.withServings(4)}),
    );
    expect(second.savedPlan(week)!.meals[0]!.servings, 3);
    expect(second.savedPlan(week)!.meals[1]!.servings, 4);
    await first.load(week, recipes);
    await second.load(week, recipes);
    await first.save(
      week,
      WeeklyPlan(meals: {0: pasta.withServings(5), 1: rice.withServings(4)}),
    );
    await expectLater(
      second.save(week, WeeklyPlan(meals: {0: rice, 1: rice.withServings(4)})),
      throwsA(isA<HouseholdWeekConflict>()),
    );
  });
  test(
    'shared documents merge separate changes after a real revision conflict',
    () async {
      final backend = account.AccountBackend();
      backend.shared = {
        'budget': 75,
        'shoppingCategories': <String, dynamic>{},
      };
      final a = backend.client(account.accountA),
          b = backend.client(account.accountB);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await account.login(a);
      await account.login(b);
      final first = HouseholdRepository(a), second = HouseholdRepository(b);
      await first.loadState(account.householdId);
      await second.loadState(account.householdId);
      await first.saveState(account.householdId, {
        'budget': 90,
        'shoppingCategories': {},
      }, 0);
      await second.saveState(account.householdId, {
        'budget': 75,
        'shoppingCategories': {'rice': 'Trocken'},
      }, 0);
      expect(backend.shared['budget'], 90);
      expect((backend.shared['shoppingCategories'] as Map)['rice'], 'Trocken');
    },
  );
}
