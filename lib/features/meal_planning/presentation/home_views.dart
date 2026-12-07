part of 'planning_page.dart';

extension _HomeViews on _PlanningPageState {
  Future<bool> editFoodPreferences({bool creatingPlan = false}) async {
    if (cloudOffline) {
      offlineEditMessage();
      return false;
    }
    final result = await Navigator.of(context).push<FoodPreferences>(
      MaterialPageRoute(
        builder: (_) => FoodPreferencesPage(
          week: week,
          creatingPlan: creatingPlan,
          onEditPeople:editPlanningDiners,
          onEditHouseholdPlanning:editHouseholdMealSettings,
          initial: FoodPreferences(
            diet: diet,
            exclusions: {...exclusions},
            servings: servings,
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
          ),
        ),
      ),
    );
    if (result == null || !mounted) return false;
    update(() {
      diet = result.diet;
      exclusions
        ..clear()
        ..addAll(result.exclusions);
      servings = result.servings;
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

  Widget foodPreferencesCard() => ListTile(
    key: const ValueKey('food-preferences-card'),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
    leading: Icon(
      Icons.tune_rounded,
      color: Theme.of(context).colorScheme.primary,
    ),
    title: const Text(
      'So isst du',
      style: TextStyle(fontWeight: FontWeight.w600),
    ),
    subtitle: const Text('Ernährung und Ausschlüsse'),
    trailing: const Icon(Icons.chevron_right, size: 20),
    onTap: editFoodPreferences,
  );

  Widget firstPlanCard() {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 22,
                color: colors.primary,
              ),
              const SizedBox(width: 10),
              Text(
                'DEINE WOCHE',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: colors.primary,
                ),
              ),
            ],
          ),
          gap(14),
          Text(
            'Dein erster Wochenplan',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontSize: 23),
          ),
          gap(6),
          Text(
            'Ein paar Vorlieben. Ein Plan, der zu dir passt.',
            style: muted.copyWith(fontSize: 14),
          ),
          gap(18),
          FilledButton.icon(
            key: const ValueKey('home-create-plan'),
            onPressed: loading || saving || readOnlyPlanning
                ? null
                : startPlanning,
            icon: const Icon(Icons.add, size: 20),
            label: const Text('Wochenplan erstellen'),
          ),
        ],
      ),
    );
  }

  void openHomeHousehold() {
    selectTab(4);
    update(() => householdPage = 0);
  }

  Future<void> openTodayCooking() async {
    if (loading || saving) return;
    if (cookingSession.recipe != null &&
        !cookingSession.cookedEntries.contains(cookingSession.key)) {
      update(() => cookingSession.page = cookingSession.resumePage);
      unawaited(CookingRuntime.enableKeepScreenOn());
      return;
    }
    final today = pantryToday;
    final currentWeek = mondayOf(today);
    selectTab(1);
    update(() => selectedDay = today.weekday - 1);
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
      details(meal.recipe);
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

  List<Widget> homeView() {
    final rawName = widget.user?.userMetadata?['first_name'];
    final name = rawName is String ? rawName.trim() : '';
    final today = pantryToday;
    final todayMeal = dateKey(week) == dateKey(mondayOf(today))
        ? plan[today.weekday - 1]
        : null;
    final continuing =
        cookingSession.recipe != null &&
        !cookingSession.cookedEntries.contains(cookingSession.key);
    final candidates = recipes
        .where(
          (r) =>
              recipeMatchesPlanning(r) &&
              r.id != todayMeal?.recipe.id &&
              (!continuing || r.id != cookingSession.recipe!.id),
        )
        .toList();
    final dayNumber = DateTime.utc(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime.utc(2026)).inDays;
    final suggestion = candidates.isEmpty
        ? null
        : candidates[dayNumber % candidates.length];
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (continuing || todayMeal != null) ...[
          homeCookingCard(
            continuing ? cookingSession.recipe! : todayMeal!.recipe,
            continuing
                ? 'Schritt ${cookingSession.step + 1} von ${cookingSession.recipe!.steps.length}'
                : '${todayMeal!.recipe.minutes} Min. · ${todayMeal.servings} ${todayMeal.servings == 1 ? 'Portion' : 'Portionen'}',
          ),
          gap(12),
          homePlanCard(),
        ] else if (plan.isEmpty && draft == null)
          firstPlanCard()
        else
          homePlanCard(),
        gap(24),
        section(
          'Ideen für heute',
          action: TextButton(
            key: const ValueKey('home-browse-recipes'),
            onPressed: () => selectTab(0),
            child: const Text('Alle Rezepte'),
          ),
        ),
        if (suggestion != null)
          homeRecipeCard(suggestion)
        else
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gerade keine weitere passende Idee',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  gap(6),
                  Text(
                    'Schau dir alle Rezepte an oder passe deine Essenspräferenzen an.',
                    style: muted,
                  ),
                ],
              ),
            ),
          ),
        if (candidates.length > 1) ...[
          gap(10),
          homeRecipeCard(candidates.firstWhere((r) => r.id != suggestion!.id)),
        ],
      ],
    );
    final shortcuts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section('Deine Küche'),
        Card(
          key: const ValueKey('home-kitchen-shortcuts'),
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              homeQuickAction(
                key: const ValueKey('home-open-pantry'),
                icon: Icons.kitchen_outlined,
                title: 'Vorrat im Blick',
                subtitle: pantry.isEmpty
                    ? 'Was ist noch zu Hause?'
                    : '${pantry.length} ${pantry.length == 1 ? 'Eintrag' : 'Einträge'} im Vorrat',
                onTap: () => selectTab(2),
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              homeQuickAction(
                key: const ValueKey('home-open-shopping'),
                icon: Icons.shopping_basket_outlined,
                title: 'Einkaufsliste',
                subtitle: 'Rezepte und eigene Artikel zusammen',
                onTap: () => selectTab(3),
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              homeQuickAction(
                key: const ValueKey('guest-menus-entry'),
                icon: Icons.celebration_outlined,
                title: 'Gäste & Menüs',
                subtitle: 'Besuch und Einkauf planen',
                onTap: menuBusy || loading || saving || accountLoading
                    ? null
                    : openMenus,
              ),
              if (!surveyCompleted) ...[
                const Divider(height: 1, indent: 56, endIndent: 16),
                foodPreferencesCard(),
              ],
            ],
          ),
        ),
        gap(16),
        if (widget.user == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                Icon(
                  Icons.phone_android_outlined,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Auf diesem Gerät gespeichert',
                    style: muted.copyWith(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        if (widget.user == null && widget.client != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: account,
              icon: const Icon(Icons.cloud_outlined, size: 18),
              label: const Text('Auf allen Geräten verwenden'),
            ),
          ),
      ],
    );
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              'mise.',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          cookingAssistantButton(),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: 'Zum Profil',
            onPressed: openHomeHousehold,
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              foregroundColor: Theme.of(context).colorScheme.primary,
            ),
            icon: const Icon(Icons.person_outline, size: 24),
          ),
        ],
      ),
      gap(18),
      Text(
        name.isEmpty ? 'Was gibt’s heute?' : 'Hallo, $name!',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      gap(6),
      Text(
        'Einfach planen, entspannt kochen.',
        style: muted.copyWith(fontSize: 14),
      ),
      gap(20),
      if (pendingGuestPlan != null) ...[guestPlanNotice(), gap(16)],
      if (urgentPantry.isNotEmpty) ...[urgentPantryHomeCard(), gap(16)],
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 760) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: main),
                const SizedBox(width: 24),
                Expanded(flex: 2, child: shortcuts),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [main, gap(24), shortcuts],
          );
        },
      ),
    ];
  }

  Widget homeQuickAction({
    Key? key,
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) => ListTile(
    key: key,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(subtitle, style: muted),
    trailing: const Icon(Icons.chevron_right, size: 20),
    onTap: onTap,
  );

  Widget homePlanCard() {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        key: const ValueKey('home-open-plan'),
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.calendar_today_outlined,
            color: colors.primary,
            size: 22,
          ),
        ),
        title: Text(
          draft != null ? 'Entwurf fortsetzen' : 'Dein Wochenplan',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              draft != null
                  ? 'Noch nicht übernommen'
                  : '${plan.length} von 7 Tagen geplant',
              style: muted,
            ),
            gap(4),
            Text(
              '${compactWeekDate(week)} – ${compactWeekDate(week.add(const Duration(days: 6)))}',
              style: muted.copyWith(fontSize: 12),
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: () => selectTab(1),
      ),
    );
  }

  Widget homeCookingCard(Recipe recipe, String subtitle) {
    final continuing =
        cookingSession.recipe != null &&
        !cookingSession.cookedEntries.contains(cookingSession.key);
    final todayMeal = dateKey(week) == dateKey(mondayOf(pantryToday))
        ? plan[pantryToday.weekday - 1]
        : null;
    final cooked =
        !continuing &&
        todayMeal != null &&
        mealWasCooked(pantryToday.weekday - 1, todayMeal);
    final prepared = !continuing && todayMeal?.preparedMealId != null;
    return Card(
      key: const ValueKey('home-today-card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (recipeImageSource(recipe) != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: recipePhoto(recipe, height: 150),
              ),
              gap(12),
            ],
            Text(
              continuing
                  ? 'Weiter am Herd'
                  : cooked
                  ? 'Heute schon gekocht'
                  : prepared
                  ? 'Für heute vorbereitet'
                  : 'Heute auf deinem Teller',
              style: muted.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            gap(4),
            Text(recipe.name, style: Theme.of(context).textTheme.titleLarge),
            gap(5),
            Text(subtitle, style: muted),
            gap(14),
            FilledButton.icon(
              key: const ValueKey('home-start-cooking'),
              onPressed: loading || saving ? null : openTodayCooking,
              icon: Icon(
                continuing
                    ? Icons.play_arrow_rounded
                    : cooked
                    ? Icons.menu_book_outlined
                    : prepared
                    ? Icons.arrow_forward
                    : Icons.restaurant_outlined,
                size: 20,
              ),
              label: Text(
                continuing
                    ? 'Kochvorgang fortsetzen'
                    : cooked
                    ? 'Rezept ansehen'
                    : prepared
                    ? 'Zum Gericht'
                    : 'Kochen starten',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget homeRecipeCard(Recipe recipe) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('home-idea-${recipe.id}'),
      margin: EdgeInsets.zero,
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: 'Rezept ansehen',
              child: InkWell(
                onTap: () => details(recipe),
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          width: 72,
                          height: 80,
                          child: recipeImageSource(recipe) == null
                              ? ColoredBox(
                                  color: colors.primaryContainer,
                                  child: Icon(
                                    Icons.restaurant_outlined,
                                    color: colors.primary,
                                    size: 28,
                                  ),
                                )
                              : recipePhoto(recipe, height: 80),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              recipe.name,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            gap(5),
                            Text(
                              '${recipe.minutes} Min. · ${recipe.servings} ${recipe.servings == 1 ? 'Portion' : 'Portionen'}',
                              style: muted.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: recipeHeartButton(recipe),
          ),
        ],
      ),
    );
  }
}
