part of 'planning_page.dart';

extension _MiseViews on _PlanningPageState {
  String euro(double value) => formatEuro(value);
  TextStyle get muted => TextStyle(
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    fontSize: 13,
    height: 1.5,
  );
  Widget gap([double size = 20]) => SizedBox(height: size);

  /// Seitentitel: groß in Serif, überall gleich.
  Widget title(String text) => Text(
    text,
    style: Theme.of(context).textTheme.headlineMedium
        ?.copyWith(fontSize: 32, height: 1.15, letterSpacing: -0.7),
  );
  Widget section(String text, {Widget? action}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final heading = Text(
          text,
          style: Theme.of(context).textTheme.titleLarge,
        );
        if (action != null &&
            constraints.maxWidth < 360 &&
            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: 6),
              Align(alignment: Alignment.centerLeft, child: action),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            ?action,
          ],
        );
      },
    ),
  );

  /// Kleines Versal-Label über Titeln (Redesign „Warm & editorial“).
  Widget eyebrow(String text, {Color? color}) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 11,
      height: 1.3,
      letterSpacing: 1.3,
      fontWeight: FontWeight.w600,
      color: color ?? Theme.of(context).colorScheme.secondary,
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
      border: color == null
          ? Border.all(color: Theme.of(context).colorScheme.outlineVariant)
          : null,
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
  void selectTab(AppSection value) {
    if (recipeDiscoveryActive) {
      recipeSearchFocus.unfocus();
      if (query.trim().isEmpty) recipeSearchOpen = false;
    }
    final leavingCooking = cookingSession.page > 0;
    updateUi(() {
      if (value == AppSection.shopping && tab != AppSection.shopping) {
        shoppingExample = false;
        shoppingPage = ShoppingScreen.basket;
      }
      if (tab == AppSection.pantry && tab != value) {
        selectedStock.clear();
        FocusScope.of(context).unfocus();
      }
      tab = value;
      cookingSession.page = 0;
      openedRecipe = null;
      _recipeReturnTab = null;
      _recipeReturnCollectionPage = null;
      _recipeDiscoveryReturnOffset = null;
      _weekOverviewReturnOffset = null;
    });
    if (leavingCooking) unawaited(CookingRuntime.disableKeepScreenOn());
  }

  bool get profileOverviewActive =>
      tab == AppSection.profile && householdPage == HouseholdScreen.profile;

  Key get _pageKey {
    if (openedRecipe == null &&
        cookingSession.page == 0 &&
        (tab == AppSection.home ||
            recipeDiscoveryActive ||
            weekOverviewActive ||
            realShoppingActive ||
            pantryOverviewActive ||
            profileOverviewActive)) {
      final period = weekOverviewActive || realShoppingActive
          ? dateKey(week)
          : '';
      return PageStorageKey('mise-$offlineScope-${tab.index}-$period');
    }
    return ValueKey(
      'mise-page-$offlineScope-${tab.index}-${dateKey(week)}-$surveyStep-${draft != null}-$swappingDay-${shoppingPage.index}-$shoppingExample-$shoppingOffersVisible-${pantryPage.index}-${householdPage.index}-${cookingSession.page}-${cookingSession.step}-${collectionPage.index}-$openRecipeFolder',
    );
  }

  Widget misePageList({
    required Key key,
    required ScrollController? controller,
    required EdgeInsets padding,
    required List<Widget> children,
  }) {
    if (receiptReviewActive) {
      final compact =
          MediaQuery.sizeOf(context).height < 550 ||
          MediaQuery.textScalerOf(context).scale(16) > 23;
      final header = receiptHeader();
      return KeyedSubtree(
        key: key,
        child: CustomScrollView(
          key: ValueKey(receiptFilter),
          slivers: [
            if (compact)
              SliverToBoxAdapter(child: header)
            else
              PinnedHeaderSliver(child: header),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
              sliver: SliverList.list(children: children),
            ),
          ],
        ),
      );
    }
    if (!recipeDiscoveryActive) {
      return ListView(
        key: key,
        controller: controller,
        padding: padding,
        children: children,
      );
    }
    return discoveryRefresh(
      CustomScrollView(
        key: key,
        controller: controller,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          PinnedHeaderSliver(child: recipePinnedHeader()),
          SliverPadding(
            padding: padding,
            sliver: SliverList.list(children: children),
          ),
        ],
      ),
    );
  }

  Widget kitchenHeading(String label) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      label,
      style: homeText(
        31,
        weight: FontWeight.w700,
      ).copyWith(letterSpacing: -1.6),
    ),
  );

  Widget emptyKitchenView({
    required String image,
    required String heading,
    required String description,
    required String action,
    required IconData icon,
    required VoidCallback? onAction,
    required String secondary,
    required VoidCallback? onSecondary,
  }) {
    final size = (MediaQuery.sizeOf(context).height * .2)
        .clamp(112.0, 184.0)
        .toDouble();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset(
                image,
                height: size,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
              gap(14),
              Text(
                heading,
                textAlign: TextAlign.center,
                style: homeText(
                  23,
                  weight: FontWeight.w700,
                ).copyWith(letterSpacing: -.6),
              ),
              gap(6),
              Text(
                description,
                textAlign: TextAlign.center,
                style: muted.copyWith(fontSize: 15, height: 1.4),
              ),
              gap(22),
              FilledButton.icon(
                onPressed: onAction,
                icon: Icon(icon, size: 20),
                label: Text(action, textAlign: TextAlign.center),
              ),
              gap(4),
              TextButton(
                onPressed: onSecondary,
                child: Text(secondary, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget miseScaffold() => Scaffold(
    backgroundColor:
        (tab == AppSection.home ||
                profileOverviewActive ||
                realShoppingActive ||
                (tab == AppSection.pantry &&
                    pantryPage == PantryScreen.overview)) &&
            openedRecipe == null &&
            cookingSession.page == 0 &&
            homeColors.brightness == Brightness.light
        ? const Color(0xfff8f7f5)
        : null,
    floatingActionButton: recipeDiscoveryActive
        ? recipeDiscoveryControls()
        : null,
    // The list reserves the dock height via MediaQuery padding.
    extendBody: !receiptReviewActive,
    body: SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            children: [
              if (tab == AppSection.profile &&
                  householdPage.isSettings &&
                  !householdPage.isConnected)
                AppBar(
                  title: Text(switch (householdPage) {
                    HouseholdScreen.rules => 'Ausschlüsse & Abneigungen',
                    HouseholdScreen.ruleEditor => 'Fester Ausschluss',
                    HouseholdScreen.hiddenRecipes => 'Ausgeblendete Rezepte',
                    HouseholdScreen.dislikeEditor => 'Abneigung',
                    HouseholdScreen.review => 'Wochenrückblick',
                    HouseholdScreen.reviewEditor => 'Woche vervollständigen',
                    HouseholdScreen.nextWeek => 'Nächste Woche',
                    _ => 'Einstellungen',
                  }),
                  leading: BackButton(
                    onPressed: () => householdGo(
                      householdPage == HouseholdScreen.rules ||
                              householdPage == HouseholdScreen.review
                          ? HouseholdScreen.profile
                          : householdPage == HouseholdScreen.reviewEditor ||
                                householdPage == HouseholdScreen.nextWeek
                          ? HouseholdScreen.review
                          : HouseholdScreen.rules,
                    ),
                  ),
                ),
              Expanded(
                child: Builder(
                  builder: (contentContext) => AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    reverseDuration: const Duration(milliseconds: 75),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      fit: StackFit.expand,
                      alignment: Alignment.topCenter,
                      children: [...previousChildren, ?currentChild],
                    ),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.015),
                          end: Offset.zero,
                        ).animate(animation),
                        child: RepaintBoundary(child: child),
                      ),
                    ),
                    child: misePageList(
                      controller: weekOverviewActive
                          ? weekOverviewScrollController
                          : tab == AppSection.recipes
                          ? recipeDiscoveryScrollController
                          : null,
                      key: _pageKey,
                      padding: EdgeInsets.fromLTRB(
                        weekOverviewActive ||
                                realShoppingActive ||
                                pantryOverviewActive ||
                                tab == AppSection.home ||
                                profileOverviewActive
                            ? 16
                            : 22,
                        recipeDiscoveryActive ||
                                tab == AppSection.home ||
                                profileOverviewActive
                            ? 10
                            : 18,
                        weekOverviewActive ||
                                realShoppingActive ||
                                pantryOverviewActive ||
                                tab == AppSection.home ||
                                profileOverviewActive
                            ? 16
                            : 22,
                        28 + MediaQuery.paddingOf(contentContext).bottom,
                      ),
                      children: [
                        if (accountConnected &&
                            tab != AppSection.home &&
                            tab != AppSection.recipes &&
                            !(tab == AppSection.plan &&
                                draft != null &&
                                (!editingPlan || swappingDay != null)) &&
                            !weekOverviewActive &&
                            !pantryOverviewActive &&
                            !receiptReviewActive &&
                            !realShoppingActive)
                          Align(
                            alignment: Alignment.centerRight,
                            child: householdNoticesButton(),
                          ),
                        if (cookingSession.page > 0)
                          AnimatedBuilder(
                            animation: cookingSession,
                            builder: (context, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: cookingFlow(),
                            ),
                          ),
                        if (cookingSession.page == 0) ...[
                          if (tab == AppSection.home)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: homeView(),
                            ),
                          if (tab == AppSection.recipes)
                            ...openedRecipe == null
                                ? collectionPage == CollectionScreen.discovery
                                      ? recipeView()
                                      : recipeCollectionFlow()
                                : recipeDetail(openedRecipe!),
                          if (readOnlyShared && tab.isSharedArea)
                            ...sharedReadOnlyFlow(),
                          if (!readOnlyShared &&
                              cloudOffline &&
                              !offlineEditsAvailable &&
                              tab.isPlanningOrPantry)
                            ...offlinePlanningFlow(),
                          if (!readOnlyPlanEdits && tab == AppSection.plan) ...[
                            if (!weekOverviewActive && draft == null) ...[
                              weekPicker(),
                              gap(16),
                            ],
                            ...planningFlow(),
                          ],
                          if (tab == AppSection.pantry &&
                              (!readOnlyPlanning ||
                                  (offlineEditsAvailable &&
                                      (pantryPage == PantryScreen.overview ||
                                          pantryPage ==
                                              PantryScreen.suggestions))))
                            ...pantryFlow(),
                          if (!readOnlyShared && tab == AppSection.shopping)
                            ...shoppingFlow(),
                          if (tab == AppSection.profile) ...householdFlow(),
                        ],
                        gap(24),
                        if (tab != AppSection.recipes &&
                            tab != AppSection.home &&
                            !weekOverviewActive &&
                            !(tab == AppSection.plan &&
                                plan.isNotEmpty &&
                                draft == null &&
                                surveyStep == 0) &&
                            !(tab == AppSection.pantry &&
                                pantryPage == PantryScreen.overview) &&
                            !(tab == AppSection.shopping &&
                                (shoppingPage == ShoppingScreen.basket ||
                                    showingShoppingList)) &&
                            !(tab == AppSection.profile &&
                                householdPage == HouseholdScreen.profile))
                          storageStatus(),
                        if (saving) const LinearProgressIndicator(),
                        if (loadError != null) ...[
                          Text(
                            loadError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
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
      padding: recipeDiscoveryActive && recipeSearchOpen
          ? EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom)
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SizeTransition(
                sizeFactor: animation,
                alignment: Alignment.bottomCenter,
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey(
                'bottom-action-${tab.index}-${collectionPage.index}-$surveyStep-${draft != null}-${pantryPage.index}-${shoppingPage.index}-${householdPage.index}-${cookingSession.page}-${openedRecipe?.id}',
              ),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cookingSession.page > 0) cookingActionBar(),
                if (cookingSession.page == 0) ...[
                  if (pantryOverviewActive &&
                      (pantry.isNotEmpty || preparedMeals.isNotEmpty))
                    selectedStock.isEmpty
                        ? pantryListDock()
                        : stockSelectionDock(),
                  if (realShoppingActive && !readOnlyPlanning)
                    shoppingListDock(),
                  if (openedRecipe != null) recipeDetailActionBar(),
                  if (tab == AppSection.recipes &&
                      collectionPage != CollectionScreen.discovery &&
                      openedRecipe == null)
                    recipeCollectionActionBar(),
                  if (!readOnlyPlanEdits && showPlanningAction)
                    planningActionBar(),
                  if (!readOnlyPlanEdits && showProposalAction)
                    proposalActionBar(),
                  if (!readOnlyShared &&
                      tab == AppSection.shopping &&
                      showShoppingAction)
                    shoppingActionBar(),
                  if (!readOnlyPlanning &&
                      tab == AppSection.pantry &&
                      pantryPage != PantryScreen.overview)
                    pantryActionBar(),
                  if (tab == AppSection.profile &&
                      householdPage != HouseholdScreen.profile &&
                      !householdPage.isConnected &&
                      (householdDemoJoined ||
                          householdPage.availableWithoutDemo))
                    householdActionBar(),
                ],
              ],
            ),
          ),
          if (widget.catalogRepository case CachedRecipeRepository repository)
            ValueListenableBuilder<CatalogSnapshot?>(
              valueListenable: repository.snapshot,
              builder: (context, snapshot, _) => snapshot?.offline == true
                  ? _OfflineCatalogNotice(repository: repository)
                  : const SizedBox.shrink(),
            ),
          AppBottomNavigation(
            selectedTab: tab.index,
            onSelect: (index) => index == AppSection.profile.index
                ? openHomeHousehold()
                : selectTab(AppSection.values[index]),
          ),
        ],
      ),
    ),
  );

  List<Widget> recipeView() => recipeDiscoveryView();

  void showRecipeCollection() {
    if (promptGuest(AppSection.recipes)) return;
    updatePlanning(() {
      collectionPage = CollectionScreen.folders;
      openRecipeFolder = null;
      openedRecipe = null;
    });
  }

  void stopSuggestingRecipe(Recipe recipe) {
    if (promptGuest(AppSection.recipes)) return;
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    updatePlanning(() {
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
            updatePlanning(() => hiddenRecipes.remove(recipe.id));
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

  /// Gespeichert = gemerkt, Favorit oder in einem eigenen Ordner.
  bool recipeIsSaved(String id) =>
      rememberedRecipes.contains(id) ||
      favoriteRecipes.contains(id) ||
      recipeFolders.any((f) => (f['recipes'] as List).contains(id));

  /// Ein Tipp merkt das Rezept sofort; ein Tipp auf ein gemerktes Rezept
  /// öffnet die Ordnerauswahl.
  void toggleRecipeSaved(Recipe recipe) {
    if (promptGuest(AppSection.recipes)) return;
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    if (recipeIsSaved(recipe.id)) {
      chooseRecipeFolders(recipe);
      return;
    }
    updatePlanning(() => rememberedRecipes.add(recipe.id));
    savePreferences();
    // Fällt oben aus der Notch herunter und verschwindet von selbst.
    showTopToast(
      context,
      icon: Icons.bookmark,
      title: 'Gemerkt',
      subtitle: recipe.name,
      actionLabel: 'In Ordner',
      onAction: () => chooseRecipeFolders(recipe),
    );
  }

  /// Lesezeichen auf Rezeptkarten und Rezeptseite. (Name aus Kompatibilität.)
  Widget recipeHeartButton(Recipe recipe) {
    final saved = recipeIsSaved(recipe.id);
    return IconButton(
      key: ValueKey('recipe-save-${recipe.id}'),
      tooltip: saved ? 'Gemerkt: ${recipe.name}' : 'Merken: ${recipe.name}',
      style: IconButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.primary,
        fixedSize: const Size(40, 40),
        shape: const CircleBorder(),
      ),
      onPressed: () => toggleRecipeSaved(recipe),
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: Icon(
          saved ? Icons.bookmark : Icons.bookmark_border,
          key: ValueKey(saved),
          size: 20,
        ),
      ),
    );
  }

  /// Weitere Aktionen per langem Druck auf eine Rezeptkarte.
  Widget recipeLongPressTarget(Recipe recipe, Widget child) => Tooltip(
    message: 'Rezeptaktionen für ${recipe.name}',
    triggerMode: TooltipTriggerMode.manual,
    child: child,
  );

  Widget recipeCard(Recipe recipe, {bool featured = false}) {
    final titleStyle = featured
        ? TextStyle(
            fontFamily: AppTheme.displayFont,
            fontSize: 24,
            height: 1.2,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.3,
            color: Theme.of(context).colorScheme.onSurface,
          )
        : const TextStyle(
            fontSize: 14,
            height: 1.3,
            fontWeight: FontWeight.w600,
          );
    final metadataStyle = muted.copyWith(fontSize: 12, height: 1.4);
    return Card(
      key: ValueKey(
        '${featured ? 'featured' : 'compact'}-recipe-card-${recipe.id}',
      ),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          featured ? AppTheme.cardRadius : 20,
        ),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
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
                  onLongPress: () => recipeMenu(recipe),
                  child: recipePhoto(recipe, height: featured ? 210 : 120),
                ),
              ),
              if (featured)
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: ShapeDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'REZEPT DES TAGES',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.secondary,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                ),
              Positioned(top: 6, right: 6, child: recipeHeartButton(recipe)),
            ],
          ),
          recipeLongPressTarget(
            recipe,
            InkWell(
              onTap: () => details(recipe),
              onLongPress: () => recipeMenu(recipe),
              child: Padding(
                padding: featured
                    ? const EdgeInsets.fromLTRB(18, 16, 18, 18)
                    : const EdgeInsets.fromLTRB(12, 12, 12, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RecipeSummary(
                      recipe: recipe,
                      titleStyle: titleStyle,
                      metadataStyle: metadataStyle,
                      maxLines: 2,
                      reserveTwoLines: !featured,
                    ),
                    if (featured) ...[
                      gap(14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () => details(recipe),
                          child: const Text('Rezept ansehen'),
                        ),
                      ),
                    ],
                  ],
                ),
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
          backgroundColor: selected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.primaryContainer,
          foregroundColor: selected
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).colorScheme.onPrimaryContainer,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          shape: const StadiumBorder(),
        ),
        child: Text(label, style: const TextStyle(fontSize: 14)),
      );

  Widget recipePhoto(Recipe recipe, {required double height}) => RecipeImage(
    recipeImageSource(recipe),
    height: height,
    semanticLabel: 'Rezeptbild für ${recipe.name}',
  );

  Widget sideDishPicker(Recipe recipe) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final options = recipe.sideOptions!;
    final selected = recipe.sideDishIds!.toSet();
    void toggle(RecipeSide side) {
      final next = {...selected};
      if (!next.remove(side.id)) next.add(side.id);
      updateUi(() => openedRecipe = options.compose(next));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            homeIconBadge(
              recipe.categories.contains('christmas')
                  ? Icons.park_outlined
                  : Icons.dinner_dining_outlined,
              size: 32,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Deine Beilagen', style: theme.textTheme.titleLarge),
            ),
          ],
        ),
        gap(4),
        Text('Kombiniere deine Beilagen oder wähle alle ab.', style: muted),
        for (final side in options.sides) ...[
          gap(8),
          Material(
            color: selected.contains(side.id)
                ? colors.primaryContainer
                : colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.controlRadius),
              side: BorderSide(
                color: selected.contains(side.id)
                    ? colors.primary.withValues(alpha: .35)
                    : colors.outlineVariant,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              key: ValueKey('recipe-side-${side.id}'),
              value: selected.contains(side.id),
              onChanged: (_) => toggle(side),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
              checkboxShape: const CircleBorder(),
              title: Text(side.label, style: theme.textTheme.titleMedium),
              subtitle: Text(
                '${amountLabel(side.ingredients.first.quantity * detailServings / recipe.servings, side.ingredients.first.unit)}'
                '${side.activeMinutes > 0 ? ' · +${side.activeMinutes} Min. aktiv' : ''}',
                style: muted,
              ),
            ),
          ),
        ],
        if (options.hint?.isNotEmpty == true) ...[
          gap(10),
          Text(options.hint!, style: muted),
        ],
      ],
    );
  }

  List<Widget> recipeDetail(Recipe recipe) {
    Widget action(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      bool selected = false,
    }) => Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
          minimumSize: const Size(0, 64),
          foregroundColor: selected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurface,
          backgroundColor: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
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
    );
    final colors = Theme.of(context).colorScheme;
    final hasPhoto = recipeImageSource(recipe) != null;
    return [
      // Bild als Bühne: Zurück und Favorit liegen als runde Flächen darauf.
      Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            child: hasPhoto
                ? recipePhoto(recipe, height: 260)
                : Container(
                    height: 120,
                    color: colors.primaryContainer,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.restaurant_outlined,
                      color: colors.primary,
                      size: 32,
                    ),
                  ),
          ),
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: closeRecipeDetails,
                      style: TextButton.styleFrom(
                        backgroundColor: colors.surface.withValues(alpha: .92),
                        foregroundColor: colors.onSurface,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: const Icon(Icons.arrow_back, size: 18),
                      label: Text(
                        recipeReturnLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                recipeHeartButton(recipe),
              ],
            ),
          ),
        ],
      ),
      if (hasPhoto) ...[
        gap(6),
        Text(recipeImageCaption(recipe), style: muted.copyWith(fontSize: 10)),
      ],
      gap(16),
      if (recipe.categories.any(recipeCategoryLabels.containsKey)) ...[
        eyebrow(
          recipe.categories
              .where(recipeCategoryLabels.containsKey)
              .take(2)
              .map((key) => recipeCategoryLabels[key]!)
              .join(' · '),
        ),
        gap(6),
      ],
      Text(
        recipe.sideOptions?.base.name ?? recipe.name,
        style: Theme.of(context).textTheme.headlineMedium
            ?.copyWith(fontSize: 30, height: 1.15, letterSpacing: -0.6),
      ),
      if (recipe.mealTypes?.isNotEmpty == true) ...[
        gap(6),
        Text(
          recipe.mealTypes!
              .map((t) => recipeMealTypeLabels[t] ?? t)
              .join(' · '),
          style: muted,
        ),
      ],
      for (final v in recipe.householdVariants) ...[
        gap(8),
        Text(
          '${householdVariantPortions(recipe, v, detailServings)} Portionen für ${v.dinerNames.join(', ')} · ${v.recipe.name}',
          style: muted,
        ),
        if (v.note.isNotEmpty) Text(v.note, style: muted),
      ],
      gap(6),
      gap(8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          recipeDetailFact(Icons.schedule, '${recipe.minutes} Min.'),
          if (recipe.activeMinutes != null)
            recipeDetailFact(
              Icons.timelapse_outlined,
              'ca. ${recipe.activeMinutes} Min. aktiv',
            ),
          if (const {'low', 'medium', 'high'}.contains(recipe.costClass))
            recipeDetailFact(Icons.euro_outlined, switch (recipe.costClass) {
              'low' => 'Günstig',
              'medium' => 'Mittlere Kosten',
              _ => 'Höhere Kosten',
            }),
          recipeDetailFact(
            Icons.restaurant_outlined,
            '${recipe.ingredients.length} Zutaten',
          ),
        ],
      ),
      gap(18),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border.symmetric(
            horizontal: BorderSide(color: colors.outlineVariant),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Portionen',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton.outlined(
              tooltip: 'Weniger Portionen',
              onPressed: detailServings > 1
                  ? () => updatePlanning(() => detailServings--)
                  : null,
              style: IconButton.styleFrom(
                side: BorderSide(color: colors.outlineVariant),
              ),
              icon: const Icon(Icons.remove, size: 16),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$detailServings',
                semanticsLabel: '$detailServings Portionen',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTheme.displayFont,
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface,
                ),
              ),
            ),
            IconButton.outlined(
              tooltip: 'Mehr Portionen',
              onPressed: detailServings < 30
                  ? () => updatePlanning(() => detailServings++)
                  : null,
              style: IconButton.styleFrom(
                side: BorderSide(color: colors.outlineVariant),
              ),
              icon: const Icon(Icons.add, size: 16),
            ),
          ],
        ),
      ),
      gap(20),
      if (recipe.sideOptions != null && recipe.sideDishIds != null) ...[
        sideDishPicker(recipe),
        gap(20),
      ],
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('Zutaten')),
          ButtonSegment(value: true, label: Text('Zubereitung')),
        ],
        selected: {recipeShowPreparation},
        onSelectionChanged: (value) =>
            updatePlanning(() => recipeShowPreparation = value.single),
      ),
      gap(14),
      if (!recipeShowPreparation &&
          widget.client != null &&
          !widget.isDemo &&
          !cloudOffline &&
          recipe.servings > 0)
        FutureBuilder<_OpenEstimates>(
          future: _tabs.regional.estimates(widget.client!),
          builder: (context, snapshot) {
            final prices = snapshot.data;
            if (prices == null) return const SizedBox.shrink();
            var cents = 0.0;
            final missing = <String>[];
            final sources = <String>{};
            for (final item in recipe.ingredients) {
              final quote = prices.quote(item, shopping: false);
              if (quote == null) {
                missing.add(item.name);
                continue;
              }
              cents += quote.cents;
              sources.add(quote.pack.source);
            }
            if (sources.isEmpty) return const SizedBox.shrink();
            final per = cents / recipe.servings;
            return ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                '${missing.isEmpty ? 'Geschätzt' : 'Teilsumme'} ≈ ${formatEuroCents(per.round())} pro Portion',
              ),
              subtitle: Text(
                '${recipe.ingredients.length - missing.length}/${recipe.ingredients.length} Zutaten · ≈ ${formatEuroCents((per * detailServings).round())} für $detailServings Pers.',
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (missing.isNotEmpty)
                  Text('Ohne Preis für ${missing.join(', ')}', style: muted),
                Text(
                  'Anteilige Zutatenkosten · ${sources.join(', ')}',
                  style: muted,
                ),
                Text(_openCredit, style: muted),
              ],
            );
          },
        ),
      if (!recipeShowPreparation) RecipeNutritionFacts(recipe: recipe),
      if (!recipeShowPreparation) ...[
        OutlinedButton.icon(
          key: const ValueKey('replace-recipe-ingredient'),
          onPressed: isGuest
              ? () => loginFor(AppSection.recipes)
              : () => replaceMealIngredient(recipe: recipe),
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
                  for (final (index, ingredientMatch) in match.matches.indexed)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        border: index == 0
                            ? null
                            : Border(
                                top: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                ),
                              ),
                      ),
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
                                if (ingredientMatch.pendingPack != null)
                                  checkRecipePack(ingredientMatch)
                                else if (ingredientMatch.otherStock != null)
                                  Text(
                                    '${ingredientMatch.otherStock} im Vorrat · Rezept benötigt ${ingredientMatch.unit}. Bitte die Einheit prüfen.',
                                    style: muted,
                                  )
                                else if (ingredientMatch.availableQuantity > 0)
                                  Text(
                                    ingredientMatch.missingQuantity <= 0
                                        ? 'Im Vorrat vorhanden'
                                        : '${amountLabel(ingredientMatch.availableQuantity, ingredientMatch.unit)} vorhanden · ${amountLabel(ingredientMatch.missingQuantity, ingredientMatch.unit)} fehlen',
                                    style: muted,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Align(
                              alignment: Alignment.topRight,
                              child: Text(
                                amountLabel(
                                  ingredientMatch.requiredQuantity,
                                  ingredientMatch.unit,
                                ),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (match.matches.any(
                    (i) =>
                        i.state != PantryIngredientState.full &&
                        i.pendingPack == null,
                  )) ...[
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
      ] else ...[
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'So kommt es auf den Tisch',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              gap(14),
              for (var i = 0; i < recipe.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.secondary,
                          ),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            color: Theme.of(context).colorScheme.secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            renderRecipeStep(
                              recipe,
                              recipe.steps[i],
                              portions: detailServings,
                            ),
                            style: muted.copyWith(
                              fontSize: 15,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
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
          if (isGuest)
            TextButton.icon(
              onPressed: () => loginFor(AppSection.recipes),
              icon: const Icon(Icons.login),
              label: const Text('Für Notizen und Bewertungen anmelden'),
            )
          else ...[
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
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
                            updatePlanning(
                              () => recipeRatings[recipe.id] = stars,
                            );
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
                            updatePlanning(
                              () => recipeRatings.remove(recipe.id),
                            );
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
        ],
      ),
    ];
  }

  Widget recipeDetailFact(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: ShapeDecoration(
      shape: StadiumBorder(
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.secondary),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: muted.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.3,
            ),
          ),
        ),
      ],
    ),
  );

  Widget recipeDetailActionBar() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final actions = <Widget>[
              FilledButton.icon(
                key: const ValueKey('recipe-start-cooking'),
                onPressed: () =>
                    openCooking(openedRecipe!, portions: detailServings),
                icon: const Icon(Icons.restaurant_outlined, size: 18),
                label: const Text('Jetzt kochen'),
              ),
              OutlinedButton.icon(
                onPressed:
                    saving || loading || loadError != null || readOnlyPlanEdits
                    ? null
                    : () => addRecipe(openedRecipe!, portions: detailServings),
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Einplanen'),
              ),
            ];
            if (constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(14) > 20) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [actions[0], const SizedBox(height: 8), actions[1]],
              );
            }
            return Row(
              children: [
                Expanded(child: actions[0]),
                const SizedBox(width: 10),
                Expanded(child: actions[1]),
              ],
            );
          },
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
                style: const TextStyle(fontWeight: FontWeight.w600),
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
                    fontWeight: FontWeight.w600,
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
              backgroundColor: AppColors.avatarBackground,
              color: AppColors.avatarForeground,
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

  Widget weekPicker({bool compact = false, bool borderless = false}) {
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
                          foregroundColor: Theme.of(context)
                              .colorScheme
                              .onSurface,
                          shape: StadiumBorder(
                            side: borderless
                                ? BorderSide.none
                                : BorderSide(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                  ),
                          ),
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
            onTap: () => selectTab(AppSection.recipes),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_month_outlined),
            title: const Text('Die Woche planen'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => selectTab(AppSection.plan),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.shopping_cart_outlined),
            title: const Text('Einkauf prüfen'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => selectTab(AppSection.shopping),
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
      () => updatePlanning(() => householdPage = HouseholdScreen.members),
    ),
    gap(12),
    recipeAction(
      'Gemeinsame & persönliche Vorlieben',
      false,
      () => updatePlanning(() => householdPage = HouseholdScreen.preferences),
    ),
    gap(12),
    recipeAction('Gerichte & Portionen pro Person', false, openHouseholdMeals),
    gap(12),
    recipeAction(
      'Ausschlüsse & Abneigungen',
      false,
      () => updatePlanning(() => householdPage = HouseholdScreen.rules),
    ),
    gap(24),
    recipeAction(
      'Wochenrückblick · Plan & Ist',
      false,
      () => updatePlanning(() => householdPage = HouseholdScreen.review),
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
    if (tab == AppSection.plan && draft != null) {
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
    if (promptGuest(AppSection.plan)) return;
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
      updatePlanning(() {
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
      updatePlanning(() {
        householdName = name.text.trim();
        servings = int.parse(people.text);
        preferences = notes.text.trim();
      });
      savePreferences();
    }
  }

  Future<void> addPantryItem() => editPantryProduct();
}
