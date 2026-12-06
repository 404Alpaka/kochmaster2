part of 'planning_page.dart';

extension _MiseViews on _PlanningPageState {
  String euro(double value) =>
      '${value.toStringAsFixed(2).replaceAll('.', ',')} €';
  TextStyle get muted => TextStyle(
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    fontSize: 13,
    height: 1.5,
  );
  Widget gap([double size = 20]) => SizedBox(height: size);
  Widget title(String text) =>
      Text(text, style: Theme.of(context).textTheme.headlineMedium);
  Widget section(String text, {Widget? action}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
        ?action,
      ],
    ),
  );
  Widget panel(
    Widget child, {
    Color? color,
    EdgeInsets padding = const EdgeInsets.all(18),
  }) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
    ),
    child: Theme(
      // Highlight cards retain their deliberate light background. Keep their
      // inherited text readable even when the surrounding page uses dark mode.
      data: color != null && color.computeLuminance() > .5
          ? AppTheme.light
          : Theme.of(context),
      child: Material(color: Colors.transparent, child: child),
    ),
  );
  Widget primary(
    String text,
    VoidCallback action, {
    IconData icon = Icons.arrow_forward,
  }) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: action,
      icon: Icon(icon, size: 18),
      label: Text(text),
    ),
  );
  void selectTab(int value) {
    final leavingCooking = cookingSession.page > 0;
    update(() {
      if (value == 3 && tab != 3) {
        shoppingExample = false;
        shoppingPage = 0;
      }
      tab = value;
      cookingSession.page = 0;
      openedRecipe = null;
    });
    if (leavingCooking) unawaited(CookingRuntime.disableKeepScreenOn());
  }

  bool get hasBottomAction =>
      pantryOverviewActive ||
      (realShoppingActive && !readOnlyPlanning) ||
      (weekOverviewActive && plan.isNotEmpty) ||
      (openedRecipe != null && cookingSession.page == 0) ||
      cookingSession.page > 0 ||
      (!readOnlyPlanning &&
          cookingSession.page == 0 &&
          (showPlanningAction ||
              showProposalAction ||
              (tab == 3 && showShoppingAction) ||
              (tab == 2 && pantryPage != 0))) ||
      (cookingSession.page == 0 &&
          tab == 0 &&
          collectionPage > 0 &&
          openedRecipe == null) ||
      (cookingSession.page == 0 &&
          tab == 4 &&
          householdPage > 0 &&
          householdPage < 14 &&
          (householdDemoJoined || householdPage >= 5));

  Widget miseScaffold() => Scaffold(
    floatingActionButton: recipeDiscoveryActive
        ? recipeDiscoveryControls()
        : null,
    extendBody: false,
    body: SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            children: [
              if (recipeDiscoveryActive) recipePinnedHeader(),
              if (tab == 4 && householdPage >= 7 && householdPage < 14)
                AppBar(
                  title: Text(switch (householdPage) {
                    7 => 'Ausschlüsse & Abneigungen',
                    8 => 'Fester Ausschluss',
                    9 => 'Ausgeblendete Rezepte',
                    10 => 'Abneigung',
                    11 => 'Wochenrückblick',
                    12 => 'Woche vervollständigen',
                    13 => 'Nächste Woche',
                    _ => 'Einstellungen',
                  }),
                  leading: BackButton(
                    onPressed: () => householdGo(
                      householdPage == 7 || householdPage == 11
                          ? 0
                          : householdPage == 12 || householdPage == 13
                          ? 11
                          : 7,
                    ),
                  ),
                ),
              Expanded(
                child: Builder(
<<<<<<< HEAD
                  builder: (contentContext) => ListView(
                    controller: weekOverviewActive
                        ? weekOverviewScrollController
                        : null,
                    key: ValueKey(
                      'mise-page-$tab-${dateKey(week)}-${openedRecipe?.id ?? 'overview'}-$surveyStep-${draft != null}-$swappingDay-$shoppingPage-$shoppingExample-$pantryPage-$householdPage-${cookingSession.page}-${cookingSession.step}-$collectionPage',
                    ),
                    padding: EdgeInsets.fromLTRB(
                      weekOverviewActive ||
                              realShoppingActive ||
                              pantryOverviewActive ||
                              tab == 5
                          ? 16
                          : 22,
                      recipeDiscoveryActive ? 10 : 18,
                      weekOverviewActive ||
                              realShoppingActive ||
                              pantryOverviewActive ||
                              tab == 5
                          ? 16
                          : 22,
                      28 + MediaQuery.paddingOf(contentContext).bottom,
                    ),
                    children: [
                      if (accountConnected &&
                          tab != 5 &&
                          !weekOverviewActive &&
                          !pantryOverviewActive &&
                          !realShoppingActive)
                        Align(
                          alignment: Alignment.centerRight,
                          child: householdNoticesButton(),
                        ),
                      if (cookingSession.page > 0) ...cookingFlow(),
                      if (cookingSession.page == 0) ...[
                        if (tab == 5) ...homeView(),
                        if (tab == 0)
                          ...openedRecipe == null
                              ? collectionPage == 0
                                    ? recipeView()
                                    : recipeCollectionFlow()
                              : recipeDetail(openedRecipe!),
                        if (readOnlyShared && tab >= 1 && tab <= 3)
                          ...sharedReadOnlyFlow(),
                        if (!readOnlyShared &&
                            cloudOffline &&
                            !offlineEditsAvailable &&
                            tab >= 1 &&
                            tab <= 2)
                          ...offlinePlanningFlow(),
                        if (!readOnlyPlanEdits && tab == 1) ...[
                          if (!weekOverviewActive) ...[weekPicker(), gap(16)],
                          ...planningFlow(),
                        ],
                        if (tab == 2 &&
                            (!readOnlyPlanning ||
                                (offlineEditsAvailable &&
                                    (pantryPage == 0 || pantryPage == 6))))
                          ...pantryFlow(),
                        if (!readOnlyShared && tab == 3) ...shoppingFlow(),
                        if (tab == 4) ...householdFlow(),
                      ],
                      gap(24),
                      if (tab != 0 &&
                          tab != 5 &&
                          !weekOverviewActive &&
                          !(tab == 1 &&
                              plan.isNotEmpty &&
                              draft == null &&
                              surveyStep == 0) &&
                          !(tab == 2 && pantryPage == 0) &&
                          !(tab == 3 &&
                              (shoppingPage == 0 || showingShoppingList)) &&
                          !(tab == 4 && householdPage == 0))
                        storageStatus(),
                      if (saving) const LinearProgressIndicator(),
                      if (loadError != null) ...[
                        Text(
                          loadError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
=======
                  builder: (contentContext) => AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      fit: StackFit.expand,
                      children: [
                        ...previousChildren,
                        ?currentChild,
                      ],
                    ),
                    transitionBuilder: (child, animation) {
                      final fade = CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOut,
                      );
                      final slide = Tween<Offset>(
                        begin: const Offset(0.018, 0),
                        end: Offset.zero,
                      ).animate(fade);
                      return FadeTransition(
                        opacity: fade,
                        child: SlideTransition(position: slide, child: child),
                      );
                    },
                    child: ListView(
                      key: ValueKey(
                        'mise-page-$tab-${dateKey(week)}-${openedRecipe?.id ?? 'overview'}-$surveyStep-${draft != null}-$swappingDay-$shoppingPage-$shoppingExample-$pantryPage-$householdPage-${cookingSession.page}-${cookingSession.step}-$collectionPage',
                      ),
                      padding: EdgeInsets.fromLTRB(
                        22,
                        recipeDiscoveryActive ? 10 : 18,
                        22,
                        28 + MediaQuery.paddingOf(contentContext).bottom,
                      ),
                      children: [
                        if (cookingSession.page > 0) ...cookingFlow(),
                        if (cookingSession.page == 0) ...[
                          if (tab == 5) ...homeView(),
                          if (tab == 0)
                            ...openedRecipe == null
                                ? collectionPage == 0
                                      ? recipeView()
                                      : recipeCollectionFlow()
                                : recipeDetail(openedRecipe!),
                          if (readOnlyShared && tab >= 1 && tab <= 3)
                            ...sharedReadOnlyFlow(),
                          if (!readOnlyShared &&
                              cloudOffline &&
                              tab >= 1 &&
                              tab <= 2)
                            ...offlinePlanningFlow(),
                          if (!readOnlyPlanning && tab == 1) ...[
                            weekPicker(),
                            gap(16),
                            if (nextWeekHints.containsKey(dateKey(week))) ...[
                              surveyCard(
                                'Deine Wünsche für diese Woche',
                                nextWeekHints[dateKey(week)]!['note']
                                        as String? ??
                                    '',
                                color: AppColors.softGreen,
                              ),
                              gap(14),
                              if (nextWeekHints[dateKey(
                                    week,
                                  )]!['checkPrepared'] ==
                                  true) ...[
                                recipeAction(
                                  'Vorhandene Mahlzeiten prüfen →',
                                  false,
                                  openPreparedMeals,
                                ),
                                gap(14),
                              ],
                            ],
                            ...planningFlow(),
                          ],
                          if (!readOnlyPlanning && tab == 2) ...pantryFlow(),
                          if (!readOnlyShared && tab == 3) ...shoppingFlow(),
                          if (tab == 4) ...householdFlow(),
                        ],
                        gap(24),
                        if (tab != 0 &&
                            tab != 5 &&
                            !(tab == 2 && pantryPage == 0) &&
                            !(tab == 3 &&
                                (shoppingPage == 0 || showingShoppingList)) &&
                            !(tab == 4 && householdPage == 0))
                          storageStatus(),
                        if (saving) const LinearProgressIndicator(),
                        if (loadError != null) ...[
                          Text(
                            loadError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
>>>>>>> c7b8be4a1c0b17a26da168826cc2a26c505249be
                          ),
                          TextButton(
                            onPressed: loadWeek,
                            child: const Text('Wochenplan erneut laden'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    bottomNavigationBar: Container(
      key: const ValueKey('app-bottom-dock'),
      color: hasBottomAction ? Theme.of(context).scaffoldBackgroundColor : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cookingSession.page > 0) cookingActionBar(),
          if (cookingSession.page == 0) ...[
<<<<<<< HEAD
            if (pantryOverviewActive) pantryListDock(),
            if (realShoppingActive && !readOnlyPlanning) shoppingListDock(),
            if (weekOverviewActive && plan.isNotEmpty)
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: weekShoppingShortcut(),
                  ),
                ),
              ),
            if (openedRecipe != null) recipeDetailActionBar(),
            if (tab == 0 && collectionPage > 0 && openedRecipe == null)
              recipeCollectionActionBar(),
            if (!readOnlyPlanEdits && showPlanningAction) planningActionBar(),
            if (!readOnlyPlanEdits && showProposalAction) proposalActionBar(),
            if (!readOnlyShared && tab == 3 && showShoppingAction)
              shoppingActionBar(),
            if (!readOnlyPlanning && tab == 2 && pantryPage != 0)
              pantryActionBar(),
            if (tab == 4 &&
                householdPage > 0 &&
                householdPage < 14 &&
                (householdDemoJoined || householdPage >= 5))
              householdActionBar(),
=======
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  sizeFactor: animation,
                  alignment: Alignment.bottomCenter,
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey(
                  'bottom-action-$tab-$collectionPage-$surveyStep-$draft-$pantryPage-$shoppingPage-$householdPage-$showShoppingAction',
                ),
                child: tab == 0 && collectionPage > 0 && openedRecipe == null
                    ? recipeCollectionActionBar()
                    : !readOnlyPlanning && showPlanningAction
                    ? planningActionBar()
                    : !readOnlyPlanning && showProposalAction
                    ? proposalActionBar()
                    : !readOnlyShared && tab == 3 && showShoppingAction
                    ? shoppingActionBar()
                    : !readOnlyPlanning && tab == 2 && pantryPage != 0
                    ? pantryActionBar()
                    : tab == 4 &&
                          householdPage > 0 &&
                          householdPage < 14 &&
                          (householdDemoJoined || householdPage >= 5)
                    ? householdActionBar()
                    : const SizedBox.shrink(),
              ),
            ),
>>>>>>> c7b8be4a1c0b17a26da168826cc2a26c505249be
          ],
          AppBottomNavigation(selectedTab: tab, onSelect: selectTab),
        ],
      ),
    ),
  );

  List<Widget> recipeView() => recipeDiscoveryView();

  void toggleRecipePreference(Set<String> values, Recipe recipe) {
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    update(() {
      if (!values.add(recipe.id)) values.remove(recipe.id);
    });
    savePreferences();
  }

  void showRecipeCollection() => update(() {
    collectionPage = 1;
    openedRecipe = null;
  });

  void stopSuggestingRecipe(Recipe recipe) {
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    update(() {
      hiddenRecipes.add(recipe.id);
      if (openedRecipe?.id == recipe.id) openedRecipe = null;
    });
    savePreferences();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Rezept wird nicht mehr vorgeschlagen.'),
        action: SnackBarAction(
          label: 'Rückgängig',
          onPressed: () {
            update(() => hiddenRecipes.remove(recipe.id));
            savePreferences();
          },
        ),
      ),
    );
  }

  void recipeMenu(Recipe recipe) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: const Text('Rezept ansehen'),
                  leading: const Icon(Icons.menu_book_outlined),
                  onTap: () {
                    Navigator.pop(context);
                    details(recipe);
                  },
                ),
                ListTile(
                  title: Text(
                    rememberedRecipes.contains(recipe.id)
                        ? 'Nicht mehr merken'
                        : 'Merken',
                  ),
                  leading: Icon(
                    rememberedRecipes.contains(recipe.id)
                        ? Icons.bookmark
                        : Icons.bookmark_border,
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    toggleRecipePreference(rememberedRecipes, recipe);
                  },
                ),
                ListTile(
                  title: Text(
                    favoriteRecipes.contains(recipe.id)
                        ? 'Aus Favoriten entfernen'
                        : 'Als Favorit speichern',
                  ),
                  leading: Icon(
                    favoriteRecipes.contains(recipe.id)
                        ? Icons.favorite
                        : Icons.favorite_border,
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    toggleRecipePreference(favoriteRecipes, recipe);
                  },
                ),
                ListTile(
                  title: const Text('Zum Wochenplan hinzufügen'),
                  leading: const Icon(Icons.calendar_month_outlined),
                  onTap: saving || loading || loadError != null
                      ? null
                      : () {
                          Navigator.pop(context);
                          addRecipe(recipe);
                        },
                ),
                ListTile(
                  title: const Text('Nicht mehr vorschlagen'),
                  leading: const Icon(Icons.visibility_off_outlined),
                  onTap: () {
                    Navigator.pop(context);
                    stopSuggestingRecipe(recipe);
                  },
                ),
                if (canManageRecipe(recipe)) ...[
                  const Divider(),
                  for (final action in [
                    ('edit', 'Rezept bearbeiten', Icons.edit_outlined),
                    (
                      'draft',
                      'In Entwürfe verschieben',
                      Icons.visibility_off_outlined,
                    ),
                    ('delete', 'Rezept löschen', Icons.delete_outline),
                  ])
                    ListTile(
                      title: Text(action.$2),
                      leading: Icon(action.$3),
                      onTap: adminActionBusy
                          ? null
                          : () {
                              Navigator.pop(context);
                              adminRecipeAction(action.$1, recipe);
                            },
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget recipeHeartButton(Recipe recipe) => IconButton(
    key: ValueKey('recipe-actions-${recipe.id}'),
    tooltip: 'Rezeptaktionen für ${recipe.name}',
    style: IconButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: AppColors.sage,
      fixedSize: const Size(40, 40),
      shape: const CircleBorder(),
    ),
    onPressed: () => recipeMenu(recipe),
    icon: Icon(
      favoriteRecipes.contains(recipe.id)
          ? Icons.favorite
          : Icons.favorite_border,
      size: 20,
    ),
  );

  Widget recipeCard(Recipe recipe, {bool featured = false}) {
    final scaler = MediaQuery.textScalerOf(context);
    final titleStyle = TextStyle(
      fontSize: featured ? 18 : 14,
      height: 1.3,
      fontWeight: FontWeight.w600,
    );
    final metadataStyle = muted.copyWith(fontSize: 12, height: 1.4);
    return Card(
      key: ValueKey(
        '${featured ? 'featured' : 'compact'}-recipe-card-${recipe.id}',
      ),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              Tooltip(
                message: 'Rezept ansehen',
                child: InkWell(
                  onTap: () => details(recipe),
                  child: recipePhoto(recipe, height: featured ? 190 : 116),
                ),
              ),
              if (featured)
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      'REZEPT DES TAGES',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: AppColors.sage,
                        letterSpacing: .4,
                      ),
                    ),
                  ),
                ),
              Positioned(top: 6, right: 6, child: recipeHeartButton(recipe)),
            ],
          ),
          InkWell(
            onTap: () => details(recipe),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (featured)
                    Text(
                      recipe.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
                    )
                  else
                    SizedBox(
                      height: scaler.scale(14) * 1.3 * 2,
                      child: Text(
                        recipe.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                    ),
                  gap(5),
                  SizedBox(
                    height: featured ? null : scaler.scale(12) * 1.4 * 2,
                    child: Text(
                      '${recipe.minutes} Min. · ${recipe.servings} ${recipe.servings == 1 ? 'Portion' : 'Portionen'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: metadataStyle,
                    ),
                  ),
                  if (featured) ...[
                    gap(14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => details(recipe),
                        child: Text(
                          'Rezept ansehen',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget recipeAction(String label, bool selected, VoidCallback onPressed) =>
      TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: selected ? AppColors.sage : AppColors.softGreen,
          foregroundColor: selected ? Colors.white : AppColors.lightText,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 14)),
      );

  Widget recipePhoto(Recipe recipe, {required double height}) => RecipeImage(
    recipeImageSource(recipe),
    height: height,
    semanticLabel: 'Rezeptbild für ${recipe.name}',
  );

<<<<<<< HEAD
=======
  String _pantryMatchLabel(PantryIngredientMatch match) {
    String amount(double value) => value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'\.0+$'), '')
        .replaceAll('.', ',');
    final needed =
        '${amount(match.requiredQuantity)} ${match.unit == 'piece' ? 'Stück' : match.unit}';
    return switch (match.state) {
      PantryIngredientState.full =>
        '${match.ingredient.name}: $needed vorhanden',
      PantryIngredientState.partial =>
        '${match.ingredient.name}: ${amount(match.availableQuantity)} ${match.unit == 'piece' ? 'Stück' : match.unit} vorhanden, $needed benötigt',
      PantryIngredientState.missing =>
        '${match.ingredient.name}: $needed benötigt, nicht vorhanden',
    };
  }

>>>>>>> c7b8be4a1c0b17a26da168826cc2a26c505249be
  List<Widget> recipeDetail(Recipe recipe) {
    Widget action(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      bool selected = false,
    }) => Expanded(
      child: Semantics(
        selected: selected,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
            minimumSize: const Size(0, 64),
            foregroundColor: selected ? AppColors.sage : AppColors.lightText,
            backgroundColor: selected
                ? AppColors.softGreen
                : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
    return [
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => update(() => openedRecipe = null),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: Text(collectionPage > 0 ? 'Meine Sammlung' : 'Rezepte'),
              ),
            ),
          ),
          recipeHeartButton(recipe),
        ],
      ),
      gap(8),
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: recipePhoto(
          recipe,
          height: recipeImageSource(recipe) == null ? 88 : 190,
        ),
      ),
      if (recipeImageSource(recipe) != null) ...[
        gap(4),
        Text(recipeImageCaption(recipe), style: muted.copyWith(fontSize: 10)),
      ],
      gap(16),
      title(recipe.name),
      gap(6),
      Text(
        '${recipe.minutes} Min. · ${recipe.ingredients.length} Zutaten',
        style: muted,
      ),
      gap(12),
      Row(
        children: [
          Expanded(
            child: Text('Für', style: Theme.of(context).textTheme.titleLarge),
          ),
          IconButton(
            tooltip: 'Weniger Portionen',
            onPressed: detailServings > 1
                ? () => update(() => detailServings--)
                : null,
            icon: const Icon(Icons.remove, size: 16),
          ),
          Text(
            '$detailServings Personen',
            style: const TextStyle(fontSize: 12),
          ),
          IconButton(
            tooltip: 'Mehr Portionen',
            onPressed: detailServings < 30
                ? () => update(() => detailServings++)
                : null,
            icon: const Icon(Icons.add, size: 16),
          ),
        ],
      ),
      gap(10),
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('Zutaten')),
          ButtonSegment(value: true, label: Text('Zubereitung')),
        ],
        selected: {recipeShowPreparation},
        onSelectionChanged: (value) =>
            update(() => recipeShowPreparation = value.single),
      ),
      gap(14),
      if (!recipeShowPreparation) ...[
        OutlinedButton.icon(
          key: const ValueKey('replace-recipe-ingredient'),
          onPressed: () => replaceMealIngredient(recipe: recipe),
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Zutat sinnvoll ersetzen'),
        ),
        gap(10),
        panel(
          Builder(
            builder: (context) {
              final match = const PantryRecipeMatcher()
                  .match(
                    recipes: [recipe],
                    pantry: pantry,
                    portions: detailServings,
                  )
                  .single;
              return Column(
                children: [
                  for (final ingredientMatch in match.matches)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ingredientMatch.ingredient.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (ingredientMatch.availableQuantity > 0)
                                  Text(
                                    '${amountLabel(ingredientMatch.availableQuantity, ingredientMatch.unit)} vorhanden · ${amountLabel(ingredientMatch.missingQuantity, ingredientMatch.unit)} fehlen',
                                    style: muted,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            amountLabel(
                              ingredientMatch.requiredQuantity,
                              ingredientMatch.unit,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  if (match.missingCount > 0) ...[
                    gap(12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => addMissingIngredients(match),
                        icon: const Icon(Icons.shopping_cart_outlined),
                        label: const Text('Fehlende Zutaten zur Einkaufsliste'),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        TextButton.icon(
          onPressed: () => update(() => recipeShowPreparation = true),
          icon: const Icon(Icons.chevron_right),
          label: const Text('Zubereitung ansehen'),
        ),
      ] else ...[
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'So kommt es auf den Tisch',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              gap(12),
              for (var i = 0; i < recipe.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}',
                        style: const TextStyle(
                          color: AppColors.terracotta,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          renderRecipeStep(
                            recipe,
                            recipe.steps[i],
                            portions: detailServings,
                          ),
                          style: muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          color: AppColors.cream,
        ),
      ],
      gap(16),
      ExpansionTile(
        title: const Text('Notizen & weitere Aktionen'),
        tilePadding: EdgeInsets.zero,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              action(
                rememberedRecipes.contains(recipe.id) ? 'Gemerkt' : 'Merken',
                rememberedRecipes.contains(recipe.id)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
                () => toggleRecipePreference(rememberedRecipes, recipe),
                selected: rememberedRecipes.contains(recipe.id),
              ),
              action(
                'Favorit',
                favoriteRecipes.contains(recipe.id)
                    ? Icons.favorite
                    : Icons.favorite_border,
                () => toggleRecipePreference(favoriteRecipes, recipe),
                selected: favoriteRecipes.contains(recipe.id),
              ),
              action(
                'Einplanen',
                Icons.calendar_month_outlined,
                saving || loading || loadError != null
                    ? null
                    : () => addRecipe(recipe, portions: detailServings),
              ),
              action(
                'Ausblenden',
                Icons.visibility_off_outlined,
                () => stopSuggestingRecipe(recipe),
              ),
            ],
          ),
          gap(12),
          Text('Deine Bewertung', style: muted),
          Wrap(
            children: [
              for (var stars = 1; stars <= 5; stars++)
                IconButton(
                  tooltip: '$stars Sterne',
                  onPressed: cloudOffline
                      ? null
                      : () {
                          update(() => recipeRatings[recipe.id] = stars);
                          savePreferences();
                        },
                  icon: Icon(
                    (recipeRatings[recipe.id] ?? 0) >= stars
                        ? Icons.star
                        : Icons.star_border,
                  ),
                ),
              if (recipeRatings.containsKey(recipe.id))
                TextButton(
                  onPressed: cloudOffline
                      ? null
                      : () {
                          update(() => recipeRatings.remove(recipe.id));
                          savePreferences();
                        },
                  child: const Text('Zurücksetzen'),
                ),
            ],
          ),
          TextFormField(
            key: ValueKey('recipe-note-${recipe.id}'),
            enabled: !cloudOffline,
            initialValue: recipeNotes[recipe.id] ?? '',
            decoration: const InputDecoration(labelText: 'Private Notiz'),
            maxLines: 2,
            onChanged: (value) {
              recipeNotes[recipe.id] = value;
              savePreferences();
            },
          ),
          TextButton.icon(
            onPressed: readOnlyPlanning ? null : () => editRecipeCost(recipe),
            icon: const Icon(Icons.euro_outlined),
            label: Text(
              recipeCostEstimates.containsKey(recipe.id)
                  ? 'Eigene Kostenschätzung: ${euro(recipeCostEstimates[recipe.id]!)} pro Portion'
                  : 'Kosten pro Portion schätzen',
            ),
          ),
          if (canManageRecipe(recipe))
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => recipeMenu(recipe),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Admin-Aktionen'),
              ),
            ),
          if (personalRecipeRecord(recipe.id) != null) ...[
            gap(12),
            if ((personalRecipeRecord(recipe.id)!['source'] as String? ?? '')
                .isNotEmpty)
              SelectableText(
                'Quelle: ${personalRecipeRecord(recipe.id)!['source']}',
                style: muted,
              ),
            if ((personalRecipeRecord(recipe.id)!['notes'] as String? ?? '')
                .isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Private Notizen'),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(
                      personalRecipeRecord(recipe.id)!['notes'] as String,
                      style: muted,
                    ),
                  ),
                ],
              ),
          ],
          if (personalRecipes.any(
            (r) => (r['recipe'] as Map)['id'] == recipe.id,
          ))
            TextButton(
              onPressed: () => editPersonalRecipe(
                personalRecipes.firstWhere(
                  (r) => (r['recipe'] as Map)['id'] == recipe.id,
                ),
              ),
              child: const Text('Eigenes Rezept bearbeiten'),
            ),
        ],
      ),
    ];
  }

  Widget recipeDetailActionBar() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () =>
                    openCooking(openedRecipe!, portions: detailServings),
                icon: const Icon(Icons.restaurant_outlined, size: 18),
                label: const Text('Jetzt kochen'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    saving || loading || loadError != null || readOnlyPlanEdits
                    ? null
                    : () => addRecipe(openedRecipe!, portions: detailServings),
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Einplanen'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget budgetCard({bool compact = false}) {
    final remaining = budget - (expenses ?? 0);
    if (compact) {
      return InkWell(
        onTap: editBudget,
        borderRadius: BorderRadius.circular(18),
        child: panel(
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Deine Woche schmeckt nach mehr.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    gap(4),
                    Text(
                      expenses == null
                          ? '${euro(budget)} Wochenbudget · Ausgaben eintragen'
                          : '${euro(expenses!)} von ${euro(budget)} erfasst',
                      style: muted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                expenses == null ? euro(budget) : '${euro(remaining)}\nübrig',
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          color: AppColors.softGreen,
        ),
      );
    }
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'GUT GEPLANT. IM BUDGET.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          gap(14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  euro(expenses ?? budget),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                expenses == null ? 'Wochenbudget' : 'von ${euro(budget)}',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ],
          ),
          gap(14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: expenses == null || budget <= 0
                  ? 0
                  : (expenses! / budget).clamp(0, 1),
              backgroundColor: const Color(0xFF547F64),
              color: const Color(0xFFB9CEA1),
              minHeight: 6,
            ),
          ),
          gap(10),
          Text(
            expenses == null
                ? 'Trage deine Ausgaben ein, um dein Budget zu verfolgen.'
                : '${euro(remaining.abs())} ${remaining >= 0 ? 'übrig' : 'über Budget'} · selbst erfasste Ausgaben',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
      color: AppColors.sage,
      padding: const EdgeInsets.all(22),
    );
  }

  Future<void> pickPlanWeek() async {
    if (saving || loading) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: week,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Woche auswählen',
      confirmText: 'Woche öffnen',
      cancelText: 'Abbrechen',
    );
    if (picked == null || !mounted) return;
    final target = mondayOf(picked);
    final offset =
        DateTime.utc(
          target.year,
          target.month,
          target.day,
        ).difference(DateTime.utc(week.year, week.month, week.day)).inDays ~/
        7;
    if (offset != 0) await changeWeek(offset);
  }

  Widget weekPicker({bool compact = false}) {
    final current = mondayOf(pantryToday);
    final offset =
        DateTime.utc(week.year, week.month, week.day)
            .difference(DateTime.utc(current.year, current.month, current.day))
            .inDays ~/
        7;
    final label = offset == 0
        ? 'Diese Woche'
        : offset == 1
        ? 'Nächste Woche'
        : offset == -1
        ? 'Letzte Woche'
        : offset > 1
        ? 'In $offset Wochen'
        : 'Vor ${-offset} Wochen';
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Vorherige Woche',
              onPressed: saving || loading ? null : () => changeWeek(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Tooltip(
                message: 'Woche auswählen',
                child: TextButton(
                  style: compact
                      ? TextButton.styleFrom(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .primaryContainer,
                          shape: const StadiumBorder(),
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        )
                      : null,
                  onPressed: saving || loading ? null : pickPlanWeek,
                  child: Column(
                    children: [
                      if (compact)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                '${compactWeekDate(week)} – ${compactWeekDate(DateTime(week.year, week.month, week.day + 6))}${week.year != pantryToday.year ? ' ${week.year}' : ''}',
                                key: const ValueKey('week-range'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.calendar_today_outlined, size: 18),
                          ],
                        ),
                      if (!compact) ...[
                        Text(
                          label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${displayDate(week)} – ${displayDate(DateTime(week.year, week.month, week.day + 6))}',
                          textAlign: TextAlign.center,
                          style: muted,
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Woche auswählen',
                          style: TextStyle(fontSize: 11),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Nächste Woche',
              onPressed: saving || loading ? null : () => changeWeek(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        if (offset != 0)
          TextButton(
            onPressed: saving || loading ? null : () => changeWeek(-offset),
            child: const Text('Zur aktuellen Woche'),
          ),
      ],
    );
  }

  List<Widget> planView() => weekOverview(empty: false);

  List<Widget> selfShoppingView() =>
      shoppingExample ? demoSelfShoppingView() : shoppingListView();

  List<Widget> householdView() => [
    title('Zusammen isst’s besser.'),
    gap(12),
    recipeAction('Essenspräferenzen', false, () => editFoodPreferences()),
    gap(8),
    Text('Ein Haushalt. Ein Plan. Eure Ziele.', style: muted),
    gap(22),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  householdName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: editHousehold,
                child: const Text(
                  'Ändern',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
          Text(
            '$servings Personen',
            style: const TextStyle(color: Colors.white),
          ),
          gap(12),
          Text(
            '${euro(budget)} / Woche',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
      color: AppColors.sage,
    ),
    gap(24),
    section(
      'Euer Wochenbudget',
      action: TextButton(
        onPressed: editBudget,
        child: const Text('Bearbeiten'),
      ),
    ),
    budgetCard(compact: true),
    gap(24),
    section('So teilt ihr euch die Woche'),
    panel(
      Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Rezepte entdecken'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => selectTab(0),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_month_outlined),
            title: const Text('Die Woche planen'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => selectTab(1),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.shopping_cart_outlined),
            title: const Text('Einkauf prüfen'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => selectTab(3),
          ),
        ],
      ),
      color: AppColors.softGreen,
    ),
    gap(24),
    section(
      'Für alle passend',
      action: TextButton(onPressed: editHousehold, child: const Text('Ändern')),
    ),
    Text(preferences, style: muted),
    gap(6),
    Text(
      'Vorlieben sind eine persönliche Notiz. Eine automatische Allergieprüfung ist noch nicht verfügbar.',
      style: muted,
    ),
    gap(24),
    section('Haushalt gemeinsam verwalten'),
    recipeAction(
      'Mitglieder, Rollen & Einladungen',
      false,
      () => update(() => householdPage = 1),
    ),
    gap(12),
    recipeAction(
      'Gemeinsame & persönliche Vorlieben',
      false,
      () => update(() => householdPage = 5),
    ),
    gap(12),
    recipeAction('Gerichte & Portionen pro Person', false, openHouseholdMeals),
    gap(12),
    recipeAction(
      'Ausschlüsse & Abneigungen',
      false,
      () => update(() => householdPage = 7),
    ),
    gap(24),
    recipeAction(
      'Wochenrückblick · Plan & Ist',
      false,
      () => update(() => householdPage = 11),
    ),
    gap(24),
    section('Dein Konto'),
    if (widget.user?.email != null) Text(widget.user!.email!, style: muted),
    if (widget.client != null)
      primary(
        widget.user == null ? 'Anmelden oder registrieren' : 'Abmelden',
        () {
          if (widget.user == null) {
            account();
          } else {
            signOut();
          }
        },
        icon: Icons.person_outline,
      ),
    if (admin)
      TextButton.icon(
        onPressed: manageRecipes,
        icon: const Icon(Icons.admin_panel_settings_outlined),
        label: const Text('Rezepte verwalten'),
      ),
    gap(14),
    Text(
      'Haushaltseinstellungen und Vorräte gelten für diesen Browser. Gemeinsame Haushaltsfreigaben sind noch nicht eingerichtet.',
      style: muted,
    ),
  ];

  Widget storageStatus() {
    if (tab == 1 && draft != null) {
      return Text(
        'Entwurf auf diesem Gerät gespeichert · noch nicht übernommen',
        style: muted,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.store != null)
          Row(
            children: [
              Icon(
                saveError == null
                    ? Icons.cloud_done_outlined
                    : Icons.error_outline,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  saving
                      ? 'Wird gespeichert …'
                      : saveError != null
                      ? weekSaveUncertain
                            ? 'Speicherstand unklar'
                            : 'Nicht gespeichert'
                      : loading
                      ? 'Wird geladen …'
                      : loadError != null
                      ? 'Nicht geladen'
                      : cloudOffline
                      ? 'Offline auf diesem Gerät gespeichert'
                      : 'Gespeichert',
                  key: const ValueKey('save-status'),
                  style: muted,
                ),
              ),
              IconButton(
                tooltip: 'Gespeicherten Wochenplan neu laden',
                onPressed: saving ? null : loadWeek,
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
        if (saveError != null)
          Text(
            saveError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (sharedWeekConflict != null)
          TextButton.icon(
            key: const ValueKey('resolve-household-week-conflict'),
            onPressed: saving ? null : resolveHouseholdWeekConflict,
            icon: const Icon(Icons.compare_arrows),
            label: const Text('Änderungen vergleichen'),
          ),
        if (activeHouseholdId != null)
          Text(
            liveSyncError ??
                'Plan, Einkauf und Vorrat werden automatisch abgeglichen.',
            style: muted,
          ),
        if (widget.store == null)
          Text(
            widget.isDemo
                ? 'Demo · Auf diesem Gerät gespeichert'
                : widget.user == null
                ? 'Auf diesem Gerät gespeichert'
                : 'Dein Wochenplan und Einkaufsstatus werden in deinem Konto gespeichert.',
            style: muted,
          ),
      ],
    );
  }

  Future<void> editBudget() async {
    final target = TextEditingController(
      text: budget.toStringAsFixed(2).replaceAll('.', ','),
    );
    final spent = TextEditingController(
      text:
          weeklyExpenses[dateKey(week)]
              ?.toStringAsFixed(2)
              .replaceAll('.', ',') ??
          '',
    );
    final form = GlobalKey<FormState>();
    double? number(String? value) =>
        double.tryParse((value ?? '').replaceAll(',', '.'));
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Dein Wochenbudget'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: target,
                  decoration: const InputDecoration(
                    labelText: 'Wochenbudget in €',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) =>
                      number(v) == null ||
                          !number(v)!.isFinite ||
                          number(v)! <= 0
                      ? 'Bitte einen Betrag größer als 0 eingeben.'
                      : null,
                ),
                gap(12),
                TextFormField(
                  controller: spent,
                  decoration: const InputDecoration(
                    labelText: 'Zusätzliche Ausgaben in € (optional)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (v) => v == null || v.isEmpty
                      ? null
                      : number(v) == null ||
                            !number(v)!.isFinite ||
                            number(v)! < 0
                      ? 'Bitte einen gültigen Betrag eingeben.'
                      : null,
                ),
                if (receiptExpensesForWeek.isNotEmpty) ...[
                  gap(12),
                  Text(
                    'Bestätigte Bons: ${euro(receiptExpenseTotal)}',
                    style: muted,
                  ),
                  Text(
                    '${euro((budget - (expenses ?? 0)).abs())} ${budget >= (expenses ?? 0) ? 'aktuell übrig' : 'über dem Budget'}',
                    style: muted,
                  ),
                  for (final entry in receiptExpensesForWeek)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(entry['source'] as String),
                      subtitle: Text(
                        euro((entry['amountCents'] as num).toDouble() / 100),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (result == true && mounted) {
      update(() {
        budget = number(target.text)!;
        expenses = number(spent.text);
      });
      savePreferences();
    }
    // Controllers stay alive until the dialog's closing animation completes.
  }

  Future<void> editHousehold() async {
    final name = TextEditingController(text: householdName);
    final people = TextEditingController(text: '$servings');
    final notes = TextEditingController(text: preferences);
    final form = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unser Zuhause'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Haushaltsname'),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Bitte einen Namen eingeben.'
                      : null,
                ),
                gap(12),
                TextFormField(
                  controller: people,
                  decoration: const InputDecoration(labelText: 'Personen'),
                  keyboardType: TextInputType.number,
                  validator: (v) =>
                      int.tryParse(v ?? '') == null ||
                          int.parse(v!) < 1 ||
                          int.parse(v) > 30
                      ? 'Bitte 1 bis 30 Personen eingeben.'
                      : null,
                ),
                gap(12),
                TextFormField(
                  controller: notes,
                  decoration: const InputDecoration(
                    labelText: 'Vorlieben und Allergien',
                  ),
                  maxLines: 3,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (result == true && mounted) {
      update(() {
        householdName = name.text.trim();
        servings = int.parse(people.text);
        preferences = notes.text.trim();
      });
      savePreferences();
    }
  }

  Future<void> addPantryItem() => editPantryProduct();
}
