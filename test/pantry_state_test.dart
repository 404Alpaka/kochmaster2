import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/application/pantry_state.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/domain/prepared_meal.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

void main() {
  Map<String, dynamic> storedMeal() => {
    'id': 'stored',
    'name': 'Lasagne',
    'portions': 6,
    'location': 'Kühlschrank',
    'cookedOn': '2026-12-10',
    'storedOn': '2026-12-10',
    'menuPortionNote': '2.0 Menüportionen',
    'futureMetadata': {
      'source': ['menu', 'private'],
    },
  };

  test('Existing meal JSON round-trips with optional and unknown fields', () {
    final original = storedMeal();
    final meal = PreparedMeal.fromJson(original);
    expect(meal.toJson(), original);
    meal.portions--;
    expect(meal.toJson(), {...original, 'portions': 5});
    expect(original['portions'], 6);
    expect(meal.menuPortionNote, '2.0 Menüportionen');
  });

  test('Editing a copy leaves the stored meal and reservations untouched', () {
    final meal = PreparedMeal.fromJson({
      ...storedMeal(),
      'reservations': {'2026-12-12': 2},
    });
    final copy = meal.copy()..name = 'Neue Lasagne';
    copy.reservations['2026-12-12'] = 3;
    expect(meal.name, 'Lasagne');
    expect(meal.reserved(), 2);
    expect(copy.available(), 3);
    expect(copy.available(exceptDate: '2026-12-12'), 6);
    final identity = meal;
    meal.updateFrom(copy);
    expect(identical(identity, meal), isTrue);
    expect(meal.name, 'Neue Lasagne');
    expect(meal.reserved(), 3);
  });

  test(
    'Unknown menu note formats are preserved without entering display text',
    () {
      final original = {
        ...storedMeal(),
        'menuPortionNote': {'future': 2},
      };
      final meal = PreparedMeal.fromJson(original);
      expect(meal.menuPortionNote, isNull);
      expect(meal.toJson(), original);
    },
  );

  test('Pantry restore preserves legacy rows and removes obsolete state', () {
    final state = PantryState();
    final data = {
      'pantry': [
        {'name': 'Reis', 'amount': '1 kg', 'custom': 'original'},
      ],
      'preparedMeals': [storedMeal()],
    };
    state.restore(data);
    expect(state.toJson(), data);
    expect(state.preparedPortions, 6);
    expect(state.findPrepared('stored')?.name, 'Lasagne');
    state.restore({});
    expect(state.items, isEmpty);
    expect(state.preparedMeals, isEmpty);
  });

  test('Reservations replace one week and preserve other weeks', () {
    final state = PantryState()
      ..restore({
        'preparedMeals': [
          {
            ...storedMeal(),
            'reservations': {'2026-12-07': 1, '2026-12-14': 2},
          },
        ],
      });
    final recipe = DemoRecipeRepository().getAll().first;
    state.syncReservations(DateTime(2026, 12, 7), {
      1: PlannedMeal(recipe, 3, preparedMealId: 'stored'),
      2: PlannedMeal(
        recipe,
        1,
        preparedMealId: 'stored',
        preparedConsumed: true,
      ),
    });
    final meal = state.findPrepared('stored')!;
    expect(meal.reservations, {'2026-12-08': 3, '2026-12-14': 2});
    expect(meal.available(), 1);
    expect(meal.available(exceptDate: '2026-12-08'), 4);
  });
}
