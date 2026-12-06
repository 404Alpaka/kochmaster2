import 'package:supabase/supabase.dart';

import '../../recipes/domain/recipe.dart';
import '../domain/meal_plan.dart';
import '../../../core/quantities.dart' show sameQuantity;

DateTime mondayOf(DateTime date) =>
    DateTime(date.year, date.month, date.day - date.weekday + 1);
String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class WeeklyPlan {
  WeeklyPlan({
    Map<int, PlannedMeal>? meals,
    Set<(String, String)>? checked,
    Map<(String, String), double>? checkedMenuAmounts,
  }) : meals = meals ?? {},
       checked = checked ?? {},
       checkedMenuAmounts = checkedMenuAmounts ?? {};
  final Map<int, PlannedMeal> meals;
  final Set<(String, String)> checked;
  // Stored inside the existing checked JSON, without a new server column.
  // Changed menu demand must never inherit an old purchased checkmark.
  final Map<(String, String), double> checkedMenuAmounts;
  Set<(String, String)> checksForMenuAmounts(
    Map<(String, String), double> current,
  ) => {
    for (final key in checked)
      if (sameQuantity(checkedMenuAmounts[key] ?? 0, current[key] ?? 0)) key,
  };
  Map<String, dynamic> toJson() => {
    'meals': [
      for (final entry in meals.entries)
        {
          'day': entry.key,
          'recipe_id': entry.value.recipe.id,
          'recipe': recipeSnapshot(entry.value.recipe),
          'servings': entry.value.servings,
          'prepared_meal_id': entry.value.preparedMealId,
          'prepared_consumed': entry.value.preparedConsumed,
          'eat_leftovers_next_day': entry.value.eatLeftoversNextDay,
          if (entry.value.shoppingSnapshot != null)
            'shopping_snapshot': [
              for (final item in entry.value.shoppingSnapshot!)
                {
                  'ingredient_id': item.ingredientId,
                  'name': item.name,
                  'quantity': item.quantity,
                  'unit': item.unit,
                },
            ],
        },
    ],
    'checked': [
      for (final item in checked)
        {
          'ingredient_id': item.$1,
          'unit': item.$2,
          if ((checkedMenuAmounts[item] ?? 0) > 0)
            'menu_quantity': checkedMenuAmounts[item],
        },
    ],
  };
  factory WeeklyPlan.fromJson(Map<String, dynamic> data, List<Recipe> recipes) {
    final byId = {for (final recipe in recipes) recipe.id: recipe};
    final plan = WeeklyPlan();
    for (final value in data['meals'] as List) {
      final row = value as Map<String, dynamic>;
      final day = row['day'] as int;
      final recipe = row['recipe'] is Map<String, dynamic>
          ? recipeFromSnapshot(row['recipe'] as Map<String, dynamic>)
          : byId[row['recipe_id']];
      if (recipe == null) {
        throw StateError('Ein geplantes Rezept ist nicht mehr verfügbar.');
      }
      if (day < 0 || day > 6 || plan.meals.containsKey(day)) {
        throw const FormatException('Ungültiger Wochentag');
      }
      plan.meals[day] = PlannedMeal(
        recipe,
        row['servings'] as int,
        preparedMealId: row['prepared_meal_id'] as String?,
        preparedConsumed: row['prepared_consumed'] == true,
        eatLeftoversNextDay: row['eat_leftovers_next_day'] == true,
        shoppingSnapshot: (row['shopping_snapshot'] as List?)?.map((value) {
          final item = value as Map;
          final quantity = (item['quantity'] as num).toDouble();
          if (!quantity.isFinite || quantity <= 0) {
            throw const FormatException('Ungültige Einkaufsmenge');
          }
          return IngredientAmount(
            item['ingredient_id'] as String,
            item['name'] as String,
            quantity,
            item['unit'] as String,
          );
        }).toList(),
      );
    }
    for (final value in data['checked'] as List) {
      final row = value as Map<String, dynamic>;
      plan.checked.add((row['ingredient_id'] as String, row['unit'] as String));
      final menuAmount = (row['menu_quantity'] as num?)?.toDouble() ?? 0;
      if (!menuAmount.isFinite || menuAmount < 0) {
        throw const FormatException('Ungültige Menümenge');
      }
      if (menuAmount > 0) {
        plan.checkedMenuAmounts[(
              row['ingredient_id'] as String,
              row['unit'] as String,
            )] =
            menuAmount;
      }
    }
    return plan;
  }
}

abstract interface class WeeklyPlanRepository {
  Future<WeeklyPlan> load(DateTime week, List<Recipe> recipes);
  Future<void> save(DateTime week, WeeklyPlan plan);
}

class SupabaseWeeklyPlanRepository implements WeeklyPlanRepository {
  SupabaseWeeklyPlanRepository(this.client, this.userId);
  final SupabaseClient client;
  final String userId;
  final _revisions = <String, int>{};
  @override
  Future<WeeklyPlan> load(DateTime week, List<Recipe> recipes) async {
    final row = await client
        .from('user_week_plans')
        .select('meals,checked,revision')
        .eq('user_id', userId)
        .eq('week_start', dateKey(week))
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    final plan = row == null ? WeeklyPlan() : WeeklyPlan.fromJson(row, recipes);
    _revisions[dateKey(week)] = (row?['revision'] as num?)?.toInt() ?? 0;
    return plan;
  }

  @override
  Future<void> save(DateTime week, WeeklyPlan plan) async {
    if (client.auth.currentUser?.id != userId) {
      throw StateError('Bitte erneut anmelden.');
    }
    final key = dateKey(week);
    if (!_revisions.containsKey(key)) {
      throw StateError('Wochenplan zuerst laden.');
    }
    final data = plan.toJson();
    final revision = await client
        .rpc(
          'save_user_week_plan',
          params: {
            'p_user': userId,
            'p_week': key,
            'p_meals': data['meals'],
            'p_checked': data['checked'],
            'p_revision': _revisions[key],
          },
        )
        .timeout(const Duration(seconds: 15));
    _revisions[key] = (revision as num).toInt();
  }
}
