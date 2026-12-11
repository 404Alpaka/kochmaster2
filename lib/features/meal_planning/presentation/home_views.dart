part of 'planning_page.dart';

extension _HomeViews on _PlanningPageState {
  TextStyle homeDisplay(double size, {Color? color}) => TextStyle(
    fontFamily: AppTheme.editorialFont,
    fontSize: size,
    height: 1.1,
    letterSpacing: -.6,
    fontWeight: FontWeight.w400,
    color: color ?? Theme.of(context).colorScheme.onSurface,
  );

  Future<bool> editFoodPreferences({
    bool creatingPlan = false,
    bool preferReweOffers = false,
  }) async {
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
    update(() {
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
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: colors.secondary,
              ),
              const SizedBox(width: 8),
              Expanded(child: eyebrow('Deine Woche')),
            ],
          ),
          gap(12),
          Text('Dein erster Wochenplan', style: homeDisplay(28)),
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
        if (urgentPantry.isNotEmpty) ...[gap(18), urgentPantryHomeCard()],
        gap(18),
        section(
          todayMeal != null ? 'Eine Idee für morgen' : 'Ideen für heute',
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
              const Divider(height: 1, indent: 72, endIndent: 16),
              homeQuickAction(
                key: const ValueKey('home-open-shopping'),
                icon: Icons.shopping_basket_outlined,
                title: 'Einkaufsliste',
                subtitle: 'Rezepte und eigene Artikel zusammen',
                onTap: () => selectTab(3),
              ),
              const Divider(height: 1, indent: 72, endIndent: 16),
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
                const Divider(height: 1, indent: 72, endIndent: 16),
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
              AppConfig.appName,
              style: homeDisplay(28)
                  .copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.3),
            ),
          ),
          cookingAssistantButton(),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Zum Profil',
            onPressed: openHomeHousehold,
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 44),
              shape: const CircleBorder(),
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            icon: const Icon(Icons.person_outline, size: 22),
          ),
        ],
      ),
      gap(22),
      eyebrow(homeDateLabel(today), color: muted.color),
      gap(6),
      Text(
        name.isNotEmpty
            ? 'Hallo, $name!'
            : continuing
            ? 'Weiter am Herd.'
            : todayMeal != null
            ? 'Der Abend\nkann kommen.'
            : 'Was gibt’s heute?',
        style: homeDisplay(36),
      ),
      gap(6),
      Text(
        continuing
            ? 'Dein Kochvorgang wartet auf dich.'
            : todayMeal != null
            ? 'Für heute ist schon gesorgt.'
            : 'Einfach planen, entspannt kochen.',
        style: muted.copyWith(fontSize: 15),
      ),
      gap(22),
      if (pendingGuestPlan != null) ...[guestPlanNotice(), gap(16)],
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
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    leading: homeIconBadge(icon),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(subtitle, style: muted),
    trailing: const Icon(Icons.chevron_right, size: 20),
    onTap: onTap,
  );

  Widget homePlanCard() {
    final colors = Theme.of(context).colorScheme;
    final meals = draft ?? plan;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        key: const ValueKey('home-open-plan'),
        onTap: () => selectTab(1),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      draft != null ? 'Entwurf fortsetzen' : 'Deine Woche',
                      style: homeDisplay(22),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Zum Plan',
                    style: muted.copyWith(color: colors.primary),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_forward, size: 16, color: colors.primary),
                ],
              ),
              gap(5),
              Text(
                draft != null
                    ? 'Noch nicht übernommen'
                    : '${meals.length} von 7 Abendessen geplant',
                style: muted.copyWith(fontSize: 12),
              ),
              gap(14),
              Row(
                children: [
                  for (var day = 0; day < 7; day++)
                    Expanded(
                      child: Semantics(
                        label:
                            '${_PlanningPageState.days[day]}, '
                            '${compactWeekDate(week.add(Duration(days: day)))}, '
                            '${meals.containsKey(day) ? 'geplant' : 'frei'}',
                        excludeSemantics: true,
                        child: Column(
                          children: [
                            Text(
                              const [
                                'Mo',
                                'Di',
                                'Mi',
                                'Do',
                                'Fr',
                                'Sa',
                                'So',
                              ][day],
                              style: muted.copyWith(fontSize: 11),
                            ),
                            gap(6),
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    dateKey(week.add(Duration(days: day))) ==
                                        dateKey(pantryToday)
                                    ? colors.primary
                                    : meals.containsKey(day)
                                    ? colors.primaryContainer
                                    : colors.surface,
                                border: Border.all(
                                  color: colors.outlineVariant,
                                ),
                              ),
                              child: Text(
                                '${week.add(Duration(days: day)).day}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color:
                                      dateKey(week.add(Duration(days: day))) ==
                                          dateKey(pantryToday)
                                      ? colors.onPrimary
                                      : meals.containsKey(day)
                                      ? colors.onPrimaryContainer
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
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
      child: Stack(
        children: [
          if (recipeImageSource(recipe) != null)
            Positioned.fill(child: recipePhoto(recipe, height: 440)),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.photoShade.withValues(alpha: .08),
                    AppColors.photoShade.withValues(alpha: .18),
                    AppColors.photoShade.withValues(alpha: .94),
                  ],
                  stops: const [0, .35, 1],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.photoText,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Text(
                            continuing
                                ? 'Weiter am Herd'
                                : cooked
                                ? 'Heute schon gekocht'
                                : prepared
                                ? 'Für heute vorbereitet'
                                : 'Heute geplant',
                            style: const TextStyle(
                              color: AppColors.sage,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    recipeHeartButton(recipe),
                  ],
                ),
                gap(108),
                Text(
                  recipe.name,
                  style: homeDisplay(30, color: AppColors.photoText),
                ),
                gap(10),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.photoText,
                    fontSize: 13,
                  ),
                ),
                gap(18),
                FilledButton(
                  key: const ValueKey('home-start-cooking'),
                  onPressed: loading || saving ? null : openTodayCooking,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.photoText,
                    foregroundColor: AppColors.sage,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          continuing
                              ? 'Kochvorgang fortsetzen'
                              : cooked
                              ? 'Rezept ansehen'
                              : prepared
                              ? 'Zum Gericht'
                              : 'Kochen starten',
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.north_east, size: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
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
                onLongPress: () => recipeMenu(recipe),
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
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
                            eyebrow(
                              '${recipe.minutes} Min. · ${recipe.servings} ${recipe.servings == 1 ? 'Portion' : 'Portionen'}',
                              color: muted.color,
                            ),
                            gap(4),
                            Text(
                              recipe.name,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(height: 1.3),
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

  String homeDateLabel(DateTime day) {
    const weekdays = [
      'Montag',
      'Dienstag',
      'Mittwoch',
      'Donnerstag',
      'Freitag',
      'Samstag',
      'Sonntag',
    ];
    const months = [
      'Januar',
      'Februar',
      'März',
      'April',
      'Mai',
      'Juni',
      'Juli',
      'August',
      'September',
      'Oktober',
      'November',
      'Dezember',
    ];
    return '${weekdays[day.weekday - 1]}, ${day.day}. ${months[day.month - 1]}';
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
