part of 'planning_page.dart';

extension _HomeViews on _PlanningPageState {
  Future<bool> editFoodPreferences({
    bool creatingPlan = false,
    bool preferReweOffers = false,
  }) async {
    if (promptGuest(creatingPlan ? AppSection.plan : AppSection.profile)) {
      return false;
    }
    if (cloudOffline) {
      offlineEditMessage();
      return false;
    }
    final preferencesRoute = MaterialPageRoute<FoodPreferences>(
      builder: (_) => FoodPreferencesPage(
        week: week,
        creatingPlan: creatingPlan,
        offersController: offersController,
        ingredientOptions: planningIngredientOptions,
        onEditPeople: editPlanningDiners,
        onEditHouseholdPlanning: editHouseholdMealSettings,
        initial: FoodPreferences(
          diet: diet,
          exclusions: {...exclusions},
          servings: servings,
          supermarkets: {...preferredSupermarkets},
          days: planningDays,
          selectedDays: !surveyCompleted
              ? {
                  for (
                    var day = dateKey(week) == dateKey(mondayOf(pantryToday))
                        ? pantryToday.weekday - 1
                        : 0;
                    day < 7 &&
                        day <
                            (dateKey(week) == dateKey(mondayOf(pantryToday))
                                    ? pantryToday.weekday - 1
                                    : 0) +
                                3;
                    day++
                  )
                    day,
                }
              : planningDayIndices.toSet(),
          minutes: maxMinutes,
          budget: planBudgetInitialized ? planBudget : null,
          offerPlanning: planningOfferOptions.copyWith(
            enabled: preferReweOffers ? true : null,
          ),
        ),
      ),
    );
    final result = await Navigator.of(context).push(preferencesRoute);
    // Apply the new proposal after the preferences screen has left the tree.
    await preferencesRoute.completed;
    if (result == null || !mounted) return false;
    offersController.updatePlanning(result.offerPlanning);
    updatePlanning(() {
      diet = result.diet;
      exclusions
        ..clear()
        ..addAll(result.exclusions);
      servings = result.servings;
      preferredSupermarkets
        ..clear()
        ..addAll(result.supermarkets);
      planningDays = result.days;
      selectedPlanningDays = result.selectedDays;
      if (selectedPlanningDays != null) {
        planningDays = selectedPlanningDays!.length;
        startDay = (selectedPlanningDays!.toList()..sort()).first;
      }
      if (selectedPlanningDays == null) {
        startDay = startDay.clamp(0, 7 - planningDays);
      }
      maxMinutes = result.minutes;
      planBudget = result.budget;
      planBudgetInitialized = true;
      if (result.budget != null) budget = result.budget!;
      surveyCompleted = true;
    });
    savePreferences();
    if (!creatingPlan) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Präferenzen für neue Wochenplanvorschläge übernommen.',
          ),
        ),
      );
    }
    return true;
  }

  void openHomeHousehold() {
    selectTab(AppSection.profile);
    updatePlanning(() => householdPage = HouseholdScreen.profile);
  }

  Future<void> openTodayCooking() async {
    if (promptGuest(AppSection.plan)) return;
    if (loading || saving) return;
    if (cookingSession.recipe != null &&
        !cookingSession.cookedEntries.contains(cookingSession.key)) {
      updatePlanning(() => cookingSession.page = cookingSession.resumePage);
      unawaited(CookingRuntime.enableKeepScreenOn());
      return;
    }
    final today = pantryToday;
    final currentWeek = mondayOf(today);
    selectTab(AppSection.plan);
    updatePlanning(() => selectedDay = today.weekday - 1);
    if (dateKey(week) != dateKey(currentWeek)) {
      final offset =
          DateTime.utc(
            currentWeek.year,
            currentWeek.month,
            currentWeek.day,
          ).difference(DateTime.utc(week.year, week.month, week.day)).inDays ~/
          7;
      await changeWeek(offset);
      if (!mounted) return;
    }
    if (loadError != null) return;
    final meal = plan[today.weekday - 1];
    if (meal == null) return;
    if (cookingSession.cookedEntries.contains(
          '${dateKey(today)}:${meal.recipe.id}',
        ) ||
        meal.preparedConsumed) {
      details(meal.recipe, portions: meal.servings);
    } else if (meal.preparedMealId != null) {
      // Prepared portions are handled in the plan instead of cooked again.
      return;
    } else {
      await openCooking(
        meal.recipe,
        portions: meal.servings,
        day: today.weekday - 1,
      );
    }
  }

  Widget homeIconBadge(IconData icon, {double size = 40}) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: colors.primary, size: size * .5),
    );
  }
}
