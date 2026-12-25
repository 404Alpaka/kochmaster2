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
        selectTab(AppSection.recipes);
      } else if (cooked) {
        details(meal.recipe, portions: meal.servings);
      } else if (meal.preparedMealId != null) {
        consumePreparedMeal(selectedDay);
      } else {
        openCooking(meal.recipe, portions: meal.servings, day: selectedDay);
      }
    }

    return Card(
      key: const ValueKey('week-meal-card'),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Bild randlos oben in der Karte, wie auf der Startseite.
          if (meal != null)
            InkWell(
              onTap: () => details(meal.recipe, portions: meal.servings),
              child: Stack(
                children: [
                  recipePhoto(meal.recipe, height: 190),
                  if (isToday || cooked)
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: ShapeDecoration(
                          color: colors.surface,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          cooked
                              ? (isToday
                                    ? 'Heute erledigt ✓'
                                    : 'Bereits erledigt ✓')
                              : 'Heute',
                          style: TextStyle(
                            color: colors.secondary,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                            letterSpacing: .3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (meal != null) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              meal.recipe.name,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontSize: 24, height: 1.2),
                            ),
                            gap(4),
                            Text(
                              '${meal.recipe.minutes} Min. · ${meal.servings} Portionen${meal.preparedMealId != null ? ' · vorbereitet' : ''}',
                              style: muted,
                            ),
                          ],
                        ),
                      ),
                      IconButton.outlined(
                        key: ValueKey('meal-adjustments-$selectedDay'),
                        style: IconButton.styleFrom(
                          side: BorderSide(color: colors.outlineVariant),
                        ),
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
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.dinner_dining_outlined,
                        size: 36,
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
                        ?.copyWith(fontSize: 25, height: 1.2),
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
        ],
      ),
    );
  }
}
