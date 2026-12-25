part of 'planning_page.dart';

enum _MealAdjustment { recipe, swap, ingredient, personal, remove }

extension _WeekOverview on _PlanningPageState {
  bool get weekOverviewActive =>
      tab == AppSection.plan &&
      cookingSession.page == 0 &&
      surveyStep == 0 &&
      draft == null &&
      !readOnlyPlanEdits;

  bool get weekControlsBlocked =>
      saving ||
      loading ||
      weekConflict ||
      loadError != null ||
      readOnlyPlanEdits;

  void selectWeekDay(int day) {
    if (saving || loading) return;
    updatePlanning(() => selectedDay = day);
    if (weekOverviewScrollController.hasClients) {
      unawaited(
        weekOverviewScrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  String compactWeekDate(DateTime date) {
    const months = [
      'Jan.',
      'Feb.',
      'März',
      'Apr.',
      'Mai',
      'Juni',
      'Juli',
      'Aug.',
      'Sept.',
      'Okt.',
      'Nov.',
      'Dez.',
    ];
    return '${date.day}. ${months[date.month - 1]}';
  }

  List<Widget> weekOverview({required bool empty}) => [
    Row(
      children: [
        Expanded(
          child: Text(
            'Deine Woche',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontSize: 32, height: 1.15, letterSpacing: -0.7),
          ),
        ),
        IconButton.outlined(
          tooltip: 'Wochenplan-Vorlagen',
          onPressed: weekControlsBlocked ? null : manageWeekTemplates,
          style: IconButton.styleFrom(
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          icon: const Icon(Icons.bookmarks_outlined, size: 20),
        ),
        if (!empty) ...[
          const SizedBox(width: 6),
          IconButton.outlined(
            key: const ValueKey('edit-week'),
            tooltip: 'Wochenplan bearbeiten',
            onPressed: weekControlsBlocked ? null : editExistingPlan,
            style: IconButton.styleFrom(
              side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
        ],
        if (accountConnected || widget.client != null) ...[
          const SizedBox(width: 6),
          if (accountConnected)
            householdNoticesButton(outlined: true)
          else
            IconButton.outlined(
              tooltip: 'Anmelden für Haushaltsmeldungen',
              onPressed: account,
              style: IconButton.styleFrom(
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              icon: const Icon(Icons.notifications_none_outlined, size: 20),
            ),
        ],
      ],
    ),
    gap(12),
    weekPicker(compact: true),
    gap(14),
    weekDaySelector(),
    gap(24),
    if (empty) ...[
      weekActionCard(),
      Align(
        alignment: Alignment.center,
        child: TextButton.icon(
          onPressed: loading || saving ? null : reusePreviousWeek,
          icon: const Icon(Icons.history, size: 19),
          label: const Text('Vorwoche übernehmen'),
        ),
      ),
      gap(16),
      section('Ideen für deine Woche'),
      for (final recipe in dinnerRecipes.take(2))
        weekRecipeRow(
          recipe: recipe,
          caption: '${recipe.minutes} Min.',
          onTap: () => details(recipe),
        ),
    ] else ...[
      Text(
        '${dateKey(week.add(Duration(days: selectedDay))) == dateKey(pantryToday) ? 'Heute · ' : ''}${_PlanningPageState.days[selectedDay]}, ${compactWeekDate(week.add(Duration(days: selectedDay)))}',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      gap(12),
      mealDropZone(selectedDay, weekActionCard()),
      if (plan[selectedDay] != null &&
          !isDinnerRecipe(plan[selectedDay]!.recipe)) ...[
        gap(10),
        Text(
          'Dieses gespeicherte Gericht ist nicht als Abendessen vorgesehen. Neue Vorschläge berücksichtigen nur Abendessen / Abendbrot.',
          style: muted,
        ),
        TextButton(
          onPressed: weekControlsBlocked
              ? null
              : () => openMealAdjustments(selectedDay),
          child: const Text('Abendessen auswählen'),
        ),
      ],
      gap(26),
      if (plan.keys.any((d) => d != selectedDay)) section('Weitere Tage'),
      for (final day
          in (plan.keys.where((d) => d != selectedDay).toList()..sort()))
        mealDropZone(
          day,
          weekRecipeRow(
            recipe: plan[day]!.recipe,
            eyebrow:
                dateKey(week.add(Duration(days: day))) ==
                    dateKey(pantryToday.add(const Duration(days: 1)))
                ? 'Morgen'
                : _PlanningPageState.days[day],
            caption:
                '${plan[day]!.recipe.minutes} Min. · ${plan[day]!.servings} Portionen',
            onTap: () => selectWeekDay(day),
          ),
        ),
    ],
    guestMenusEntry(),
    ...guestMenuWeekCards(),
    if (activeHousehold != null) ...[gap(12), householdWishesButton()],
    if (nextWeekHints.containsKey(dateKey(week))) ...[
      gap(12),
      surveyCard(
        'Deine Wünsche für diese Woche',
        nextWeekHints[dateKey(week)]!['note'] as String? ?? '',
        color: Theme.of(context).colorScheme.primaryContainer,
      ),
      if (nextWeekHints[dateKey(week)]!['checkPrepared'] == true)
        recipeAction(
          'Vorhandene Mahlzeiten prüfen →',
          false,
          openPreparedMeals,
        ),
    ],
    if (!empty) ...[
      gap(10),
      Row(
        children: [
          Expanded(
            child: Text('${plan.length} von 7 Tagen geplant', style: muted),
          ),
          TextButton(
            onPressed: weekControlsBlocked ? null : editBudget,
            child: const Text('Budget'),
          ),
        ],
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: weekControlsBlocked ? null : reusePreviousWeek,
          icon: const Icon(Icons.history, size: 18),
          label: const Text('Vorwoche übernehmen'),
        ),
      ),
    ],
    if (saveError != null ||
        liveSyncError != null ||
        loading ||
        saving ||
        loadError != null) ...[
      gap(12),
      storageStatus(),
    ],
  ];

  Widget weekDaySelector() {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var day = 0; day < 7; day++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: day == 6 ? 0 : 4),
              child: mealDropZone(
                day,
                Semantics(
                  selected: selectedDay == day,
                  button: true,
                  label:
                      '${_PlanningPageState.days[day]}, ${displayDate(week.add(Duration(days: day)))}${plan.containsKey(day) ? ', Gericht geplant' : ', frei'}',
                  excludeSemantics: true,
                  onTap: saving || loading ? null : () => selectWeekDay(day),
                  child: Material(
                    color: selectedDay == day ? colors.primary : colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: selectedDay == day
                            ? colors.primary
                            : colors.outlineVariant,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('week-day-$day'),
                      onTap: saving || loading
                          ? null
                          : () => selectWeekDay(day),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          children: [
                            Text(
                              _PlanningPageState.days[day].substring(0, 2),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                letterSpacing: .4,
                                color: selectedDay == day
                                    ? colors.onPrimary
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                            gap(3),
                            Text(
                              '${week.add(Duration(days: day)).day}',
                              style: TextStyle(
                                fontFamily: AppTheme.displayFont,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: selectedDay == day
                                    ? colors.onPrimary
                                    : colors.onSurface,
                              ),
                            ),
                            gap(4),
                            Container(
                              width: 4,
                              height: 4,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: plan.containsKey(day)
                                    ? (selectedDay == day
                                          ? colors.onPrimary
                                          : colors.secondary)
                                    : Colors.transparent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                draggable: false,
              ),
            ),
          ),
      ],
    );
  }

  Widget weekRecipeRow({
    required Recipe recipe,
    required String caption,
    required VoidCallback onTap,
    String? eyebrow,
  }) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 58,
          height: 58,
          child: recipePhoto(recipe, height: 58),
        ),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null)
            Text(
              eyebrow,
              style: muted.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: .3,
                color: Theme.of(context).colorScheme.secondary,
              ),
            ),
          Text(recipe.name, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
      subtitle: Text(caption, style: muted),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    ),
  );

  Future<void> openMealAdjustments(int day) async {
    if (plan[day] == null || weekControlsBlocked) return;
    final targetWeek = week;
    final scope = activeHouseholdId;
    var busy = false;
    String? error;
    final action = await showModalBottomSheet<_MealAdjustment>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, change) {
          final meal = plan[day];
          final valid =
              meal != null && targetWeek == week && scope == activeHouseholdId;
          final blocked = busy || !valid || weekControlsBlocked;
          Future<void> changeMeal(Future<void> Function() save) async {
            if (blocked) return;
            change(() {
              busy = true;
              error = null;
            });
            try {
              await save();
              if (context.mounted) change(() => error = saveError);
            } finally {
              if (context.mounted) change(() => busy = false);
            }
          }

          Widget actionRow({
            required IconData icon,
            required String title,
            String? subtitle,
            required _MealAdjustment result,
            bool disabled = false,
            Key? key,
            Color? color,
          }) => ListTile(
            key: key,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              icon,
              color: color ?? Theme.of(context).colorScheme.primary,
            ),
            title: Text(
              title,
              style: TextStyle(fontWeight: FontWeight.w600, color: color),
            ),
            subtitle: subtitle == null ? null : Text(subtitle, style: muted),
            trailing: result == _MealAdjustment.remove
                ? null
                : const Icon(Icons.chevron_right, size: 20),
            enabled: !blocked && !disabled,
            onTap: () => Navigator.pop(sheetContext, result),
          );
          return PopScope(
            canPop: !busy,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .85,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Gericht anpassen',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              gap(12),
                              if (meal != null)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 56,
                                      height: 56,
                                      child: recipePhoto(
                                        meal.recipe,
                                        height: 56,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    meal.recipe.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right,
                                    size: 20,
                                  ),
                                  onTap: blocked
                                      ? null
                                      : () => Navigator.pop(
                                          sheetContext,
                                          _MealAdjustment.recipe,
                                        ),
                                ),
                              const Divider(),
                              if (meal != null)
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 16,
                                  children: [
                                    const Text(
                                      'Portionen',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton.filledTonal(
                                          key: ValueKey('decrease-$day'),
                                          tooltip: 'Weniger Portionen',
                                          onPressed:
                                              blocked ||
                                                  meal.preparedConsumed ||
                                                  meal.servings <= 1
                                              ? null
                                              : () => changeMeal(
                                                  () => adjustServings(day, -1),
                                                ),
                                          icon: const Icon(
                                            Icons.remove,
                                            size: 20,
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                          ),
                                          child: Semantics(
                                            liveRegion: true,
                                            excludeSemantics: true,
                                            label: '${meal.servings} Portionen',
                                            child: Text(
                                              '${meal.servings}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                        IconButton.filledTonal(
                                          key: ValueKey('increase-$day'),
                                          tooltip: 'Mehr Portionen',
                                          onPressed:
                                              blocked || meal.preparedConsumed
                                              ? null
                                              : () => changeMeal(
                                                  () => adjustServings(day, 1),
                                                ),
                                          icon: const Icon(Icons.add, size: 20),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              const Divider(),
                              if (meal?.preparedMealId == null) ...[
                                actionRow(
                                  icon: Icons.swap_horiz,
                                  title: 'Gericht tauschen',
                                  subtitle: 'Passend zu deinem Einkauf',
                                  result: _MealAdjustment.swap,
                                  disabled: !canAdaptMeal(day),
                                ),
                                actionRow(
                                  key: ValueKey('replace-meal-ingredient-$day'),
                                  icon: Icons.eco_outlined,
                                  title: 'Zutat ersetzen',
                                  subtitle: 'Sinnvolle Alternativen finden',
                                  result: _MealAdjustment.ingredient,
                                  disabled: !canAdaptMeal(day),
                                ),
                                if (meal != null)
                                  SwitchListTile(
                                    key: ValueKey('leftovers-plan-$day'),
                                    contentPadding: EdgeInsets.zero,
                                    secondary: const Icon(
                                      Icons.soup_kitchen_outlined,
                                    ),
                                    title: const Text(
                                      'Für morgen mitkochen',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      meal.eatLeftoversNextDay
                                          ? 'Für zwei Tage eingeplant'
                                          : 'Portionen verdoppeln und morgen Zeit sparen',
                                      style: muted,
                                    ),
                                    value: meal.eatLeftoversNextDay,
                                    onChanged:
                                        blocked || mealWasCooked(day, meal)
                                        ? null
                                        : (enabled) => changeMeal(
                                            () => toggleLeftoversNextDay(
                                              day,
                                              enabled,
                                            ),
                                          ),
                                  ),
                                actionRow(
                                  icon: Icons.people_outline,
                                  title: 'Pro Person planen',
                                  result: _MealAdjustment.personal,
                                ),
                              ],
                              const Divider(),
                              actionRow(
                                key: ValueKey('remove-$day'),
                                icon: Icons.delete_outline,
                                title: 'Gericht entfernen',
                                result: _MealAdjustment.remove,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              if (busy) const LinearProgressIndicator(),
                              if (error != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    error!,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      gap(12),
                      FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.check),
                        label: const Text('Fertig'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    if (!mounted ||
        targetWeek != week ||
        scope != activeHouseholdId ||
        plan[day] == null) {
      return;
    }
    switch (action) {
      case _MealAdjustment.recipe:
        details(plan[day]!.recipe, portions: plan[day]!.servings);
      case _MealAdjustment.swap:
        await swapMealFromShopping(day);
      case _MealAdjustment.ingredient:
        await replaceMealIngredient(day: day);
      case _MealAdjustment.personal:
        openHouseholdMeals(day: day);
      case _MealAdjustment.remove:
        final meal = plan[day]!;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Gericht entfernen?'),
            content: Text(
              '${meal.recipe.name} wird aus diesem Tag entfernt. Die Einkaufsliste wird entsprechend angepasst.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Behalten'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Entfernen'),
              ),
            ],
          ),
        );
        if (confirmed == true &&
            mounted &&
            targetWeek == week &&
            scope == activeHouseholdId &&
            identical(plan[day], meal) &&
            !weekControlsBlocked) {
          await saveMeals(Map<int, PlannedMeal>.from(plan)..remove(day));
        }
      case null:
        break;
    }
    if (mounted && liveRefreshPending) scheduleHouseholdRefresh();
  }
}
