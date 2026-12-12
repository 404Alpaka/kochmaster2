import '../domain/week_plan.dart';
import '../domain/meal_plan.dart';
import '../domain/prepared_meal.dart';

/// Pantry data and reservations are independent of pages and navigation.
class PantryState {
  List<Map<String, dynamic>> items = [];
  final preparedMeals = <PreparedMeal>[];

  int get preparedPortions =>
      preparedMeals.fold(0, (sum, meal) => sum + meal.portions.clamp(0, 9999));

  PreparedMeal? findPrepared(String id) {
    for (final meal in preparedMeals) {
      if (meal.id == id) return meal;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'pantry': items,
    'preparedMeals': preparedMeals.map((meal) => meal.toJson()).toList(),
  };

  void restore(Map<String, dynamic> data) {
    final nextItems = (data['pantry'] as List? ?? [])
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    final nextMeals = (data['preparedMeals'] as List? ?? [])
        .map(
          (row) => PreparedMeal.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
    items = nextItems;
    preparedMeals
      ..clear()
      ..addAll(nextMeals);
  }

  void syncReservations(DateTime week, Map<int, PlannedMeal> plan) {
    final days = {
      for (var day = 0; day < 7; day++) dateKey(week.add(Duration(days: day))),
    };
    for (final meal in preparedMeals) {
      meal.reservations.removeWhere((date, _) => days.contains(date));
      for (final entry in plan.entries) {
        if (entry.value.preparedMealId == meal.id &&
            !entry.value.preparedConsumed) {
          meal.reservations[dateKey(week.add(Duration(days: entry.key)))] =
              entry.value.servings;
        }
      }
    }
  }
}
