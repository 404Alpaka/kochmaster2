import '../../recipes/domain/recipe.dart';

class PlannedMeal {
  PlannedMeal(
    this.recipe,
    this.servings, {
    this.preparedMealId,
    this.preparedConsumed = false,
    this.eatLeftoversNextDay = false,
    this.shoppingSnapshot,
  }) {
    if (servings <= 0) throw ArgumentError.value(servings, 'servings');
  }
  final Recipe recipe;
  final int servings;
  final String? preparedMealId;
  final bool preparedConsumed;
  final bool eatLeftoversNextDay;

  /// Absolute quantities kept from the basket when swapping after shopping.
  final List<IngredientAmount>? shoppingSnapshot;

  List<IngredientAmount> get cookingIngredients => [
    for (final item in recipe.ingredients)
      IngredientAmount(
        item.ingredientId,
        item.name,
        item.quantity * servings / recipe.servings,
        item.unit,
      ),
  ];
  List<IngredientAmount> get shoppingIngredients =>
      shoppingSnapshot ?? cookingIngredients;

  PlannedMeal withServings(
    int count, {
    bool? eatLeftoversNextDay,
  }) => PlannedMeal(
    recipe,
    count,
    preparedMealId: preparedMealId,
    preparedConsumed: preparedConsumed,
    eatLeftoversNextDay: eatLeftoversNextDay ?? this.eatLeftoversNextDay,
    // A deliberate portion edit starts a new requirement for the real recipe.
    shoppingSnapshot: count == servings ? shoppingSnapshot : null,
  );
}
