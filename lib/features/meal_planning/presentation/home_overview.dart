part of 'planning_page.dart';

extension _HomeOverview on _PlanningPageState {
  ColorScheme get homeColors => Theme.of(context).colorScheme;
  bool get homeDataUnavailable =>
      loading ||
      accountLoading ||
      (accountConnected && (!accountReady || accountError != null));
  TextStyle homeText(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
  }) => TextStyle(
    fontFamily: 'HankenGrotesk',
    fontSize: size,
    height: 1.3,
    fontWeight: weight,
    color:
        color ??
        (homeColors.brightness == Brightness.light
            ? const Color(0xff101010)
            : homeColors.onSurface),
  );
  Widget homeSection(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      label,
      style: homeText(21, weight: FontWeight.w700).copyWith(letterSpacing: -.5),
    ),
  );

  List<Recipe> get homeInspirationRecipes {
    final unique = {for (final recipe in eligibleRecipes) recipe.id: recipe};
    return [
      ...unique.values.where((recipe) => recipeImageSource(recipe) != null),
      ...unique.values.where((recipe) => recipeImageSource(recipe) == null),
    ];
  }

  void nextHomeInspiration() {
    final ideas = homeInspirationRecipes;
    if (homeDataUnavailable || ideas.length < 2) return;
    final current = ideas.indexWhere(
      (recipe) => recipe.id == homeInspirationRecipeId,
    );
    final next = ((current < 0 ? 0 : current) + 1) % ideas.length;
    updateUi(() => homeInspirationRecipeId = ideas[next].id);
  }

  Widget homeInspirationHeader({required bool canChange}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final title = Text(
          'Heute für dich',
          style: homeText(
            21,
            weight: FontWeight.w700,
          ).copyWith(letterSpacing: -.5),
        );
        final button = TextButton.icon(
          key: const ValueKey('home-next-inspiration'),
          onPressed: canChange ? nextHomeInspiration : null,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Andere Idee'),
          style: TextButton.styleFrom(
            foregroundColor: homeColors.primary,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        );
        if (constraints.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, button],
          );
        }
        return Row(
          children: [
            Expanded(child: title),
            button,
          ],
        );
      },
    ),
  );

  List<Widget> homeView() {
    final due =
        pantry
            .where(
              (item) => daysUntilDue(item) != null && daysUntilDue(item)! <= 3,
            )
            .toList()
          ..sort((a, b) => daysUntilDue(a)!.compareTo(daysUntilDue(b)!));
    final continuing =
        cookingSession.recipe != null &&
        !cookingSession.cookedEntries.contains(cookingSession.key);
    final todayMeal = dateKey(week) == dateKey(mondayOf(pantryToday))
        ? plan[pantryToday.weekday - 1]
        : null;
    final suggestions = homeDataUnavailable || pantry.isEmpty
        ? <HomeRecipeSuggestion>[]
        : homeRecipeSuggestions(
            recipes: eligibleRecipes,
            pantry: pantry,
            portions: servings,
            today: pantryToday,
          );
    final personal = homeDataUnavailable
        ? <PersonalRecipeRecommendation>[]
        : personalRecipeRecommendations(
            eligibleRecipes: recipes
                .where(
                  (recipe) =>
                      recipeMatchesPlanning(
                        recipe,
                        includeLowRatingsForTraining: true,
                      ) &&
                      dislikeScore(recipe) == 0,
                )
                .toList(),
            pantry: pantry,
            portions: servings,
            today: pantryToday,
            ratings: recipeRatings,
            favorites: favoriteRecipes,
            deferred: deferredRecipes,
            purchases: priceHistory,
            cooked: cookingHistory,
            rejections: dislikeFeedback,
            habits: KitchenHabits.fromRecords(
              today: pantryToday,
              ingredients: planningIngredientOptions,
              reviews: weeklyReviews,
              manual: weeklyExpenses,
              receipts: receiptExpenses.values,
              budget: budget,
            ),
          );
    final suggestion = suggestions.firstOrNull;
    final urgentItems = {
      for (final s in suggestions)
        for (final e in s.match.dueSoon.entries)
          if (e.value == suggestion?.match.firstDue) e.key,
    };
    final ideas = homeInspirationRecipes;
    final selected = ideas.indexWhere(
      (recipe) => recipe.id == homeInspirationRecipeId,
    );
    final inspiration = homeDataUnavailable || ideas.isEmpty
        ? null
        : ideas[selected < 0 ? 0 : selected];
    final summaries = homeStatusCards();
    final featuredId = continuing
        ? cookingSession.recipe!.id
        : todayMeal?.recipe.id ??
              suggestion?.match.recipe.id ??
              inspiration?.id;
    final alternatives = suggestions
        .map((s) => s.match.recipe)
        .where((r) => r.id != featuredId)
        .toList();
    final pantrySetup = pantry.isEmpty && !homeDataUnavailable;
    final stock = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (due.isNotEmpty && !homeDataUnavailable) ...[
          homeSection(
            due.any((item) => daysUntilDue(item)! < 0)
                ? 'Vorräte im Blick'
                : 'Zuerst verbrauchen',
          ),
          homePantryStrip(due.take(12).toList()),
        ] else if (pantrySetup)
          homePantryStarter()
        else if (!homeDataUnavailable)
          homePantryStatus(),
      ],
    );
    final meal = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (continuing || todayMeal != null) ...[
          homeSection(continuing ? 'Weiter am Herd' : 'Heute für dich'),
          homeMealCard(
            continuing ? cookingSession.recipe! : todayMeal!.recipe,
            portions: continuing
                ? cookingSession.portions
                : todayMeal!.servings,
            planned: true,
          ),
        ] else if (suggestion != null) ...[
          homeSection('Heute für dich'),
          homeMealCard(
            suggestion.match.recipe,
            portions: suggestion.match.portions,
            suggestion: suggestion,
          ),
        ] else if (inspiration != null) ...[
          homeInspirationHeader(canChange: ideas.length > 1),
          homeMealCard(
            inspiration,
            portions: inspiration.servings,
            inspiration: true,
          ),
        ] else if (!homeDataUnavailable && pantry.isNotEmpty)
          homeQuietState(
            key: const ValueKey('home-no-match'),
            icon: Icons.restaurant_outlined,
            title: 'Gerade keine passende Kochidee',
            body: 'Für deinen Vorrat und deine Essenspräferenzen ist aktuell kein passendes Gericht dabei.',
          ),
      ],
    );
    final kitchen = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summaries != null) ...[summaries, gap(14)],
        stock,
      ],
    );
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              AppConfig.appName,
              style: homeText(
                31,
                weight: FontWeight.w700,
              ).copyWith(letterSpacing: -1.6),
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
              backgroundColor: homeGreen,
              foregroundColor: homeColors.onPrimary,
            ),
            icon: const Icon(Icons.person_outline, size: 22),
          ),
        ],
      ),
      gap(10),
      if (pendingGuestPlan != null) ...[guestPlanNotice(), gap(16)],
      if (homeDataUnavailable || loadError != null) ...[
        storageStatus(),
        gap(18),
      ],
      homeHero(ideas, featuredId),
      gap(12),
      homeCategories(ideas),
      gap(16),
      LayoutBuilder(
        builder: (context, box) {
          final more = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (personal.isNotEmpty) ...[
                FilledButton.tonalIcon(
                  key: const ValueKey('home-personal-recipes'),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Persönliche Rezeptideen'),
                  onPressed: () => homeResults(
                    'Persönliche Rezeptideen',
                    'Dein Vorrat und deine Vorlieben zählen. Auch wiederholte Käufe und gekochte Gerichte der letzten 90 Tage fließen ein.',
                    [for (final entry in personal) entry.recipe],
                    reasons: {
                      for (final entry in personal)
                        entry.recipe.id: entry.reasons.join(' · '),
                    },
                  ),
                ),
                gap(16),
              ],
              if (alternatives.isNotEmpty) ...[
                homeMatches(alternatives),
                gap(16),
              ],
              if (pantry.isNotEmpty &&
                  !homeDataUnavailable &&
                  !readOnlyPlanEdits) ...[
                if (urgentItems.isNotEmpty) ...[
                  FilledButton.tonalIcon(
                    key: const ValueKey('home-use-leftovers'),
                    onPressed: () => openPantryRecipes(urgent: true),
                    icon: const Icon(Icons.eco_outlined),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Resteverwertung · ${urgentItems.take(2).join(", ")}${urgentItems.length > 2 ? " +${urgentItems.length - 2}" : ""}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  gap(8),
                ],
                homeSurface(
                  child: OutlinedButton.icon(
                    key: const ValueKey('home-pantry-cooking'),
                    onPressed: openPantryRecipes,
                    style: OutlinedButton.styleFrom(
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    icon: const Icon(Icons.restaurant_menu),
                    label: const Text('Kochen aus dem Vorrat'),
                  ),
                ),
                gap(12),
              ],
              homeOffers(),
            ],
          );
          if (box.maxWidth >= 760) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: meal),
                const SizedBox(width: 24),
                Expanded(child: more),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [meal, gap(16), more],
          );
        },
      ),
      gap(22),
      kitchen,
      if (widget.user == null &&
          widget.client != null &&
          !homeDataUnavailable) ...[
        gap(16),
        homeAccountInvite(),
      ],
    ];
  }

  Widget? homeStatusCards() {
    final portions = pantryState.preparedPortions;
    final open = currentShoppingPurchases
        .where(
          (entry) =>
              entry.quantity > 0 &&
              !checked.contains((entry.item.ingredientId, entry.item.unit)),
        )
        .length;
    final showPrepared = homeDataUnavailable || portions > 0;
    final showShopping = homeDataUnavailable || loadError != null || open > 0;
    if (!showPrepared && !showShopping) return null;
    final compact = widget.user != null || showPrepared != showShopping;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = [
          if (showPrepared)
            homeStatusCard(
              key: const ValueKey('home-prepared-summary'),
              icon: Icons.soup_kitchen_outlined,
              title: homeDataUnavailable
                  ? '– Portionen'
                  : '$portions ${portions == 1 ? 'Portion' : 'Portionen'}',
              subtitle: homeDataUnavailable ? 'werden geladen' : 'vorbereitet',
              color: homeColors.primaryContainer,
              compact: compact,
              onTap: homeDataUnavailable || readOnlyPlanning
                  ? null
                  : openPreparedMeals,
            ),
          if (showShopping)
            homeStatusCard(
              key: const ValueKey('home-open-shopping'),
              icon: Icons.shopping_basket_outlined,
              title: homeDataUnavailable || loadError != null
                  ? '– Artikel'
                  : '$open Artikel',
              subtitle: loadError != null
                  ? 'gerade nicht verfügbar'
                  : 'noch zu besorgen',
              note: dateKey(week) == dateKey(mondayOf(pantryToday))
                  ? null
                  : '${compactWeekDate(week)} – ${compactWeekDate(week.add(const Duration(days: 6)))}',
              color: homeColors.surfaceContainer,
              compact: compact,
              onTap: () => homeShopping(offers: false),
            ),
        ];
        if (cards.length == 1) return cards.single;
        if (constraints.maxWidth < 350 &&
            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [cards[0], gap(12), cards[1]],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 14),
              Expanded(child: cards[1]),
            ],
          ),
        );
      },
    );
  }

  Widget homeStatusCard({
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    String? note,
    VoidCallback? onTap,
    bool compact = false,
  }) => Material(
    key: key,
    color: color,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(widget.user != null && compact ? 14 : 18),
        child: compact
            ? Row(
                children: [
                  Icon(icon, size: 25, color: homeColors.primary),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: homeText(18, weight: FontWeight.w700),
                        ),
                        gap(3),
                        Text(
                          subtitle,
                          style: homeText(
                            14,
                            color: homeColors.onSurfaceVariant,
                          ),
                        ),
                        if (note != null) ...[
                          gap(4),
                          Text(
                            note,
                            style: homeText(
                              11,
                              color: homeColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 27, color: homeColors.primary),
                  gap(15),
                  Text(
                    title,
                    style: homeText(
                      21,
                      weight: FontWeight.w700,
                    ).copyWith(letterSpacing: -.4),
                  ),
                  gap(4),
                  Text(
                    subtitle,
                    style: homeText(14, color: homeColors.onSurfaceVariant),
                  ),
                  if (note != null) ...[
                    gap(5),
                    Text(
                      note,
                      style: homeText(11, color: homeColors.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
      ),
    ),
  );

  Widget homePantryStatus() => Container(
    key: const ValueKey('home-pantry-empty'),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: homeColors.surface,
      border: Border.all(color: homeColors.outlineVariant),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        Icon(Icons.eco_outlined, size: 23, color: homeColors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Im Vorrat ist gerade nichts fällig',
            style: homeText(14, color: homeColors.onSurfaceVariant),
          ),
        ),
      ],
    ),
  );

  Widget homePantryStarter() => Container(
    key: const ValueKey('home-pantry-setup'),
    padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
    decoration: BoxDecoration(
      color: homeColors.surface,
      border: Border.all(color: homeColors.outlineVariant),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.eco_outlined, size: 25, color: homeColors.primary),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mit deinen Zutaten',
                style: homeText(17, weight: FontWeight.w700),
              ),
              gap(5),
              Text(
                'Erfasse Lebensmittel für passende Kochideen.',
                style: homeText(14, color: homeColors.onSurfaceVariant),
              ),
              gap(4),
              TextButton.icon(
                key: const ValueKey('home-add-first-ingredient'),
                onPressed: pantryActionsBlocked ? null : addPantryItem,
                style: TextButton.styleFrom(
                  foregroundColor: homeColors.primary,
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Zutaten erfassen'),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget homeAccountInvite() => Container(
    key: const ValueKey('home-account-invite'),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: homeColors.primaryContainer,
      borderRadius: BorderRadius.circular(18),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final message = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Auf allen Geräten nutzen',
              style: homeText(16, weight: FontWeight.w700),
            ),
            gap(4),
            Text(
              'Mit Konto Vorrat und Pläne speichern.',
              style: homeText(13, color: homeColors.onSurfaceVariant),
            ),
          ],
        );
        final button = OutlinedButton(
          key: const ValueKey('home-sign-in'),
          onPressed: account,
          style: OutlinedButton.styleFrom(
            foregroundColor: homeColors.primary,
            side: BorderSide(color: homeColors.primary.withValues(alpha: .4)),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: const Text('Anmelden'),
        );
        if (constraints.maxWidth < 310 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [message, gap(10), button],
          );
        }
        return Row(
          children: [
            Expanded(child: message),
            const SizedBox(width: 12),
            button,
          ],
        );
      },
    ),
  );

  String homeExpiryLabel(Map<String, dynamic> item) {
    final days = daysUntilDue(item)!;
    return days < 0
        ? 'Datum überschritten'
        : days == 0
        ? 'MHD heute'
        : days == 1
        ? 'MHD morgen'
        : 'MHD in $days Tagen';
  }

  String? homePantryPhoto(Map<String, dynamic> item) {
    final product = PantryItem.fromJson(item);
    final id = (product.ingredientId ?? '').toLowerCase();
    final name = product.name.toLowerCase().trim();
    if (['spinach', 'spinat'].contains(id) ||
        ['spinat', 'babyspinat', 'blattspinat', 'tk-spinat'].contains(name)) {
      return 'assets/images/pantry-spinach.png';
    }
    if (['yogurt', 'yoghurt', 'joghurt', 'natural_yogurt'].contains(id) ||
        ['joghurt', 'naturjoghurt', 'naturjogurt', 'jogurt'].contains(name)) {
      return 'assets/images/pantry-yogurt.png';
    }
    if (['mushroom', 'mushrooms', 'champignons'].contains(id) ||
        ['champignons', 'champignon', 'pilze'].contains(name)) {
      return 'assets/images/pantry-mushrooms.png';
    }
    return null;
  }

  Widget homePantryStrip(List<Map<String, dynamic>> items) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final width = ((constraints.maxWidth - 24) / 3)
          .clamp(scale > 1.2 ? 140.0 : 100.0, 150.0)
          .toDouble();
      return SingleChildScrollView(
        key: const ValueKey('home-urgent-pantry'),
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0) const SizedBox(width: 12),
              SizedBox(
                width: width,
                child: homePantryTile(items[index], width),
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget homePantryTile(Map<String, dynamic> item, double width) {
    final name = item['name'] as String? ?? 'Lebensmittel';
    final photo = homePantryPhoto(item);
    return Tooltip(
      message: 'Vorrat bearbeiten: $name',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: pantryActionsBlocked
              ? null
              : () => editPantryProduct(item: item),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: photo != null
                    ? Image.asset(
                        photo,
                        width: width,
                        height: width * .72,
                        fit: BoxFit.cover,
                        cacheWidth: 360,
                        excludeFromSemantics: true,
                      )
                    : Container(
                        width: width,
                        height: width * .72,
                        color: homeColors.primaryContainer,
                        child: Icon(
                          shoppingCategoryIcon(suggestedShoppingCategory(name)),
                          size: 34,
                          color: homeColors.primary,
                        ),
                      ),
              ),
              gap(7),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: homeText(15, weight: FontWeight.w700),
              ),
              gap(3),
              Text(
                homeExpiryLabel(item),
                style: homeText(
                  12,
                  color: daysUntilDue(item)! <= 0
                      ? homeColors.secondary
                      : homeColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget homeMealCard(
    Recipe recipe, {
    required int portions,
    bool planned = false,
    bool inspiration = false,
    HomeRecipeSuggestion? suggestion,
  }) {
    final continuing =
        cookingSession.recipe != null &&
        !cookingSession.cookedEntries.contains(cookingSession.key);
    final meal = plan[pantryToday.weekday - 1];
    final cooked =
        planned &&
        !continuing &&
        meal != null &&
        mealWasCooked(pantryToday.weekday - 1, meal);
    final prepared = planned && !continuing && meal?.preparedMealId != null;
    final needsIngredients =
        !planned && suggestion != null && !suggestion.match.immediatelyCookable;
    void viewRecipe() {
      details(recipe);
      updateUi(() => detailServings = portions);
    }

    final action = continuing && planned
        ? 'Kochvorgang fortsetzen'
        : cooked
        ? 'Rezept ansehen'
        : prepared
        ? 'Zum Gericht'
        : 'Kochen starten';
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                key: inspiration
                    ? const ValueKey('home-open-inspiration')
                    : null,
                onTap: viewRecipe,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    recipe.name,
                    style: homeText(
                      16,
                      weight: FontWeight.w700,
                    ).copyWith(height: 1.13, letterSpacing: -.35),
                  ),
                ),
              ),
            ),
            recipeHeartButton(recipe),
          ],
        ),
        Text(
          '${recipe.minutes} Min.  ·  $portions ${portions == 1 ? "Portion" : "Portionen"}',
          style: homeText(13, color: homeColors.onSurfaceVariant),
        ),
        if (needsIngredients)
          TextButton(
            onPressed: viewRecipe,
            child: Text(
              suggestion.match.missingCount == 1
                  ? 'Zutaten prüfen · 1 fehlt'
                  : 'Zutaten prüfen · ${suggestion.match.missingCount} fehlen',
            ),
          ),
        gap(6),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const ValueKey('home-start-cooking'),
            onPressed: loading || saving
                ? null
                : planned
                ? openTodayCooking
                : () => openCooking(recipe, portions: portions),
            style: FilledButton.styleFrom(
              backgroundColor: homeGreen,
              foregroundColor: homeColors.onPrimary,
              minimumSize: const Size(168, 34),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              shape: const StadiumBorder(),
              textStyle: homeText(14, weight: FontWeight.w700),
            ),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward, size: 19),
            label: Text(action, textAlign: TextAlign.center),
          ),
        ),
      ],
    );
    return homeSurface(
      key: inspiration
          ? ValueKey('home-inspiration-${recipe.id}')
          : planned
          ? const ValueKey('home-today-card')
          : ValueKey('home-idea-${recipe.id}'),
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow =
                box.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final photo = InkWell(
              onTap: viewRecipe,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: recipePhoto(
                  recipe,
                  height: narrow
                      ? 148
                      : (box.maxWidth * .29).clamp(108, 158).toDouble(),
                ),
              ),
            );
            if (narrow) return Column(children: [photo, gap(6), info]);
            return Row(
              children: [
                SizedBox(width: box.maxWidth * .375, child: photo),
                const SizedBox(width: 12),
                Expanded(child: info),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget homeQuietState({
    required Key key,
    required IconData icon,
    required String title,
    required String body,
    String? action,
    VoidCallback? onPressed,
  }) => Container(
    key: key,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      border: Border.all(color: homeColors.outlineVariant),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: homeColors.primary, size: 26),
        gap(14),
        Text(title, style: homeText(18, weight: FontWeight.w600)),
        gap(7),
        Text(body, style: homeText(14, color: homeColors.onSurfaceVariant)),
        if (action != null) ...[
          gap(12),
          TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(foregroundColor: homeColors.primary),
            child: Text(action),
          ),
        ],
      ],
    ),
  );
}
