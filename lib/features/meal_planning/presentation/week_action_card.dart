part of 'planning_page.dart';

extension _WeekActionCard on _PlanningPageState {
  Widget weekActionCard() {
    final date = week.add(Duration(days: selectedDay));
    final isToday = dateKey(date) == dateKey(pantryToday);
    final meal = plan[selectedDay];
    final cooked = meal != null && mealWasCooked(selectedDay, meal);
    final blocked =
        loading ||
        saving ||
        readOnlyPlanEdits ||
        (cloudOffline && meal?.preparedMealId != null) ||
        (plan.isNotEmpty && (loadError != null || weekConflict));
    final colors = Theme.of(context).colorScheme;
    final action = plan.isEmpty
        ? 'Wochenplan erstellen'
        : meal == null
        ? 'Gericht hinzufügen'
        : cooked
        ? 'Rezept ansehen'
        : meal.preparedMealId != null
        ? 'Als gegessen markieren'
        : 'Jetzt kochen';
    void open() {
      if (plan.isEmpty) {
        startPlanning();
      } else if (meal == null) {
        selectTab(0);
      } else if (cooked) {
        details(meal.recipe);
      } else if (meal.preparedMealId != null) {
        consumePreparedMeal(selectedDay);
      } else {
        openCooking(meal.recipe, portions: meal.servings, day: selectedDay);
      }
    }

    return Card(
      key: const ValueKey('week-meal-card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (meal != null) ...[
              InkWell(
                onTap: () => details(meal.recipe),
                borderRadius: BorderRadius.circular(16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    children: [
                      recipePhoto(meal.recipe, height: 165),
                      if (isToday || cooked)
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              cooked
                                  ? (isToday
                                        ? 'Heute erledigt ✓'
                                        : 'Bereits erledigt ✓')
                                  : 'Heute',
                              style: TextStyle(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              gap(10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          meal.recipe.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        gap(3),
                        Text(
                          '${meal.recipe.minutes} Min. · ${meal.servings} Portionen${meal.preparedMealId != null ? ' · vorbereitet' : ''}',
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    key: ValueKey('meal-adjustments-$selectedDay'),
                    tooltip: 'Gericht anpassen',
                    onPressed: blocked
                        ? null
                        : () => openMealAdjustments(selectedDay),
                    icon: const Icon(Icons.tune, size: 20),
                  ),
                ],
              ),
              gap(12),
            ] else ...[
              gap(8),
              Center(
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(
                    Icons.dinner_dining_outlined,
                    size: 46,
                    color: colors.primary,
                  ),
                ),
              ),
              gap(18),
              Text(
                plan.isEmpty
                    ? 'Was kommt diese Woche auf den Tisch?'
                    : 'Hier ist noch Platz für Genuss.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontSize: 24),
              ),
              gap(8),
              Text(
                plan.isEmpty
                    ? 'Ein Wochenplan, der zu dir passt.'
                    : isToday
                    ? 'Heute ist nichts geplant. Wähle ein Gericht oder genieße deinen freien Tag.'
                    : 'An diesem Tag ist nichts geplant. Wähle ein Gericht oder genieße deinen freien Tag.',
                textAlign: TextAlign.center,
                style: muted,
              ),
              gap(20),
            ],
            if (loadError != null && plan.isEmpty) ...[
              Text(
                'Der gespeicherte Plan konnte nicht geladen werden. Du kannst einen Vorschlag vorbereiten; zum Speichern muss der Ladefehler zuerst behoben werden.',
                style: muted,
              ),
              gap(12),
            ],
            FilledButton.icon(
              key: const ValueKey('week-primary-action'),
              onPressed: blocked ? null : open,
              icon: Icon(
                cooked
                    ? Icons.menu_book_outlined
                    : meal == null
                    ? Icons.add_circle_outline
                    : Icons.restaurant_outlined,
                size: 20,
              ),
              label: Text(action, textAlign: TextAlign.center),
            ),
            if (meal != null && meal.preparedMealId == null && !cooked) ...[
              gap(8),
              OutlinedButton.icon(
                key: const ValueKey('swap-from-shopping'),
                onPressed: canAdaptMeal(selectedDay)
                    ? () => swapMealFromShopping(selectedDay)
                    : null,
                icon: const Icon(Icons.swap_horiz, size: 20),
                label: const Text('Gericht tauschen'),
              ),
              gap(3),
              Text(
                'Mit deinem vorhandenen Einkauf',
                textAlign: TextAlign.center,
                style: muted.copyWith(fontSize: 12),
              ),
            ],
            if (meal?.shoppingSnapshot != null) ...[
              gap(8),
              Text('Mit vorhandenem Einkauf getauscht', style: muted),
            ],
          ],
        ),
      ),
    );
  }
}
