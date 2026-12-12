part of 'planning_page.dart';

extension _MealAdaptationViews on _PlanningPageState {
  bool mealWasCooked(int day, PlannedMeal meal) =>
      meal.preparedConsumed ||
      cookingSession.cookedEntries.contains(
        '${dateKey(week.add(Duration(days: day)))}:${meal.recipe.id}',
      );

  bool canAdaptMeal(int day) {
    final meal = plan[day];
    return meal != null &&
        meal.preparedMealId == null &&
        !mealWasCooked(day, meal) &&
        !saving &&
        !loading &&
        !readOnlyPlanEdits &&
        !weekConflict &&
        loadError == null &&
        cookingSession.key !=
            '${dateKey(week.add(Duration(days: day)))}:${meal.recipe.id}';
  }

  MealStock adaptationStock({int? day}) {
    final checks = normalizeCheckedItems(
      plan.values,
      checked,
      additionalItems: shoppingAdditionalItems,
    );
    final purchases = [
      for (final entry in currentShoppingPurchases)
        if (checks.contains((entry.item.ingredientId, entry.item.unit)) &&
            pendingTransfer(entry) > 0)
          IngredientAmount(
            entry.item.ingredientId,
            entry.item.name,
            pendingTransfer(entry),
            entry.item.unit,
          ),
    ];
    final targetDate = day == null
        ? pantryToday
        : week.add(Duration(days: day));
    return MealStock(
      pantry: pantry,
      purchases: purchases,
      date: targetDate.isAfter(pantryToday) ? targetDate : pantryToday,
      knownIngredients: [
        for (final recipe in recipes) ...recipe.ingredients,
        for (final meal in plan.values) ...meal.recipe.ingredients,
      ],
      reserved: [
        for (final entry in plan.entries)
          if (entry.key != day &&
              entry.value.preparedMealId == null &&
              !mealWasCooked(entry.key, entry.value))
            ...entry.value.cookingIngredients,
        ...menuShoppingItems,
      ],
      consumedPurchases: [
        for (final entry in plan.entries)
          if (entry.value.preparedMealId == null &&
              mealWasCooked(entry.key, entry.value))
            ...entry.value.cookingIngredients,
      ],
    );
  }

  List<MealAlternative> mealAlternatives(int day) {
    final date = week.add(Duration(days: day));
    final limit = dayTimeLimits[dateKey(date)] ?? maxMinutes;
    return const MealAlternatives().suggest(
      current: plan[day]!,
      recipes: dinnerRecipes,
      stock: adaptationStock(day: day),
      allows: (recipe) => recipeMatchesPlanning(recipe, minutesLimit: limit),
    );
  }

  Future<void> swapMealFromShopping(int day) async {
    if (!canAdaptMeal(day)) return;
    final previous = plan[day]!;
    final targetWeek = week;
    final scope = activeHouseholdId;
    final result = await Navigator.of(context).push<MealAlternative>(
      MaterialPageRoute(
        builder: (_) => MealSwapPage(
          currentName: previous.recipe.name,
          portions: previous.servings,
          alternatives: mealAlternatives(day),
        ),
      ),
    );
    if (result == null ||
        !mounted ||
        week != targetWeek ||
        activeHouseholdId != scope ||
        !identical(plan[day], previous) ||
        !canAdaptMeal(day)) {
      return;
    }
    final fresh = mealAlternatives(day).where(
      (option) =>
          option.recipe.id == result.recipe.id &&
          jsonEncode(recipeSnapshot(option.recipe)) ==
              jsonEncode(recipeSnapshot(result.recipe)),
    );
    if (fresh.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Dein Bestand hat sich geändert. Bitte wähle erneut eine Alternative.',
          ),
        ),
      );
      return;
    }
    if (!await saveMeals({...plan, day: fresh.first.replace(previous)}) ||
        !mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Gericht getauscht. Deine Einkaufsliste bleibt erhalten.',
        ),
      ),
    );
  }

  Future<void> replaceMealIngredient({int? day, Recipe? recipe}) async {
    if (day != null && !canAdaptMeal(day)) return;
    final previous = day == null ? null : plan[day];
    final source = previous?.recipe ?? recipe;
    if (source == null || source.ingredients.isEmpty) return;
    if (source.householdVariants.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Für Änderungen je Person die Essensprofile anpassen und den Vorschlag neu erstellen.',
          ),
        ),
      );
      return;
    }
    final targetWeek = week;
    final scope = activeHouseholdId;
    final result = await Navigator.of(context).push<Recipe>(
      MaterialPageRoute(
        builder: (_) => IngredientReplacementPage(
          recipe: source,
          portions: previous?.servings ?? detailServings,
          stock: adaptationStock(day: day),
          updatesShopping: day != null,
          allows: (recipe) => recipeMatchesPlanning(recipe, minutesLimit: 0),
        ),
      ),
    );
    if (result == null ||
        !mounted ||
        week != targetWeek ||
        activeHouseholdId != scope ||
        !recipeMatchesPlanning(result, minutesLimit: 0)) {
      return;
    }
    if (day == null) {
      if (identical(openedRecipe, source)) {
        updatePlanning(() => openedRecipe = result);
      }
      return;
    }
    if (!identical(plan[day], previous) || !canAdaptMeal(day)) return;
    if (!await saveMeals({
          ...plan,
          day: PlannedMeal(
            result,
            previous!.servings,
            eatLeftoversNextDay: previous.eatLeftoversNextDay,
          ),
        }) ||
        !mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Zutat ersetzt und Einkaufsliste angepasst.'),
      ),
    );
  }
}
