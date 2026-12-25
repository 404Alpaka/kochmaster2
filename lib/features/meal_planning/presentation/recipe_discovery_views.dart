part of 'planning_page.dart';

extension _RecipeDiscovery on _PlanningPageState {
  bool get recipeDiscoveryActive =>
      tab == AppSection.recipes &&
      collectionPage == CollectionScreen.discovery &&
      openedRecipe == null &&
      cookingSession.page == 0;

  List<Recipe> get discoveryCatalog {
    if (recipeCategory == null) return recipes;
    if (recipeCategory != 'dessert' && recipeCategory != 'cake') {
      return dinnerRecipes;
    }
    return recipes
        .where(
          (recipe) =>
              recipe.categories.any(const {'dessert', 'cake'}.contains) ||
              recipe.mealTypes?.contains('dessert') == true,
        )
        .toList();
  }

  List<Recipe> get discoveryFilteredRecipes => filterDiscovery(query);

  List<Recipe> filterDiscovery(String term) {
    final search = term.trim().toLowerCase();
    final normalizedSearch = productKey(search);
    final dictionary = search.isNotEmpty || recipeFilter == 3
        ? IngredientDictionary(planningIngredientOptions)
        : null;
    final searchId = search.isEmpty ? null : dictionary?.resolve(search);
    final stock = <String>{};
    var hasMince = false;
    if (recipeFilter == 3) {
      for (final item in pantry) {
        if (item['unlinked'] == true ||
            (item['expires'] != null && (daysUntilDue(item) ?? -1) < 0)) {
          continue;
        }
        final name = item['name'] as String? ?? '';
        final id = item['ingredientId'] as String? ?? dictionary!.resolve(name);
        if (id != null) {
          stock.add(
            stockIngredientKey(id, dictionary!.ingredients[id] ?? name),
          );
        }
        hasMince =
            hasMince || isSpecificMince(dictionary!.ingredients[id] ?? name);
      }
    }
    return discoveryCatalog.where((recipe) {
      final inStock =
          recipeFilter == 3 &&
          recipe.ingredients.any(
            (i) =>
                stock.contains(stockIngredientKey(i.ingredientId, i.name)) ||
                (hasMince && isGenericMince(i.name)),
          );
      return !hiddenRecipes.contains(recipe.id) &&
          (search.isEmpty ||
              recipe.name.toLowerCase().contains(search) ||
              (normalizedSearch.isNotEmpty &&
                  recipe.searchTerms.any(
                    (term) => productKey(term).contains(normalizedSearch),
                  )) ||
              recipe.ingredients.any(
                (ingredient) =>
                    ingredient.ingredientId == searchId ||
                    foodSearchMatch(ingredient.name, search) ||
                    ingredient.name.toLowerCase().contains(search),
              )) &&
          (recipeCategory == null ||
              recipe.categories.contains(recipeCategory) ||
              (recipeCategory == 'vegetarian' &&
                  recipe.categories.contains('vegan'))) &&
          (recipeFilter != 1 || rememberedRecipes.contains(recipe.id)) &&
          (recipeFilter != 2 || favoriteRecipes.contains(recipe.id)) &&
          (recipeFilter != 3 || inStock);
    }).toList();
  }

  void loadMoreDiscoveryRecipes() {
    if (!recipeDiscoveryActive ||
        _discoveryAutoLoadPending ||
        recipeDiscoveryScrollController.positions.length != 1) {
      return;
    }
    if (recipeDiscoveryScrollController.position.extentAfter > 500 ||
        discoveryFilteredRecipes.length <= discoveryVisibleLimit) {
      return;
    }
    _discoveryAutoLoadPending = true;
    revealMoreDiscoveryRecipes();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _discoveryAutoLoadPending = false;
    });
  }

  Widget recipePinnedHeader() => AnimatedBuilder(
    animation: recipeDiscoveryScrollController,
    builder: (context, child) {
      final scrolled = recipeDiscoveryScrollController.positions.any(
        (position) => position.hasPixels && position.pixels > 0,
      );
      return ClipRect(
        child: BackdropFilter(
          enabled: scrolled,
          filter: ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5),
          child: ColoredBox(
            color: scrolled
                ? Colors.transparent
                : Theme.of(context).scaffoldBackgroundColor,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
              child: child,
            ),
          ),
        ),
      );
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Rezepte entdecken',
                style: homeText(
                  31,
                  weight: FontWeight.w700,
                ).copyWith(letterSpacing: -1.6),
              ),
            ),
            const SizedBox(width: 8),
            // Gemerkt: Favoriten, gemerkte Rezepte und eigene Ordner.
            IconButton.outlined(
              key: const ValueKey('open-saved-recipes'),
              tooltip: 'Gemerkt',
              onPressed: showRecipeCollection,
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              icon: Icon(
                rememberedRecipes.isEmpty && favoriteRecipes.isEmpty
                    ? Icons.bookmark_border
                    : Icons.bookmark,
                size: 21,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
        gap(6),
        TextField(
          key: const ValueKey('open-recipe-search'),
          controller: recipeSearchInput,
          focusNode: recipeSearchFocus,
          textInputAction: TextInputAction.search,
          onTap: () {
            if (!recipeSearchOpen) openRecipeSearch();
          },
          onChanged: (_) {
            updateUi(() {
              recipeSearchOpen = true;
              discoveryVisibleLimit = 12;
            });
            scrollRecipesToTop();
          },
          onSubmitted: submitRecipeSearch,
          decoration: InputDecoration(
            hintText: 'Rezept oder Zutat suchen',
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            prefixIcon: const Icon(Icons.search_rounded, size: 21),
            suffixIcon: !recipeSearchOpen && query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Suche löschen',
                    onPressed: clearRecipeSearch,
                    icon: const Icon(Icons.close),
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 2,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 13,
            ),
          ),
        ),
      ],
    ),
  );

  /// „+“-Schnellmenü: Stift (eigenes Rezept) gleitet nach oben, Link
  /// (Import) nach links. Die Filter liegen als Pillen in der Kategorie-Leiste.
  Widget recipeDiscoveryControls() {
    if (cloudOffline) return const SizedBox.shrink();
    return RecipeSpeedDial(
      createTooltip: admin ? 'Rezept erstellen' : 'Eigenes Rezept schreiben',
      onCreate: admin
          ? (adminActionBusy ? null : () => adminRecipeAction('create'))
          : () => editPersonalRecipe(),
      onImport: isGuest
          ? () => loginFor(AppSection.recipes)
          : () => updateUi(() {
              collectionImportReturnPage = CollectionScreen.discovery;
              collectionPage = CollectionScreen.importRecipe;
              personalRecipeError = null;
            }),
    );
  }

  IconData categoryIcon(String key) => switch (key) {
    'christmas' => Icons.park_outlined,
    'meat' => Icons.outdoor_grill_outlined,
    'fish' => Icons.set_meal_outlined,
    'vegetarian' => Icons.eco_outlined,
    'vegan' => Icons.spa_outlined,
    'starter' => Icons.tapas_outlined,
    'main' => Icons.restaurant_outlined,
    'soup' => Icons.soup_kitchen_outlined,
    'salad' => Icons.grass_outlined,
    'dessert' => Icons.cake_outlined,
    'breakfast' => Icons.free_breakfast_outlined,
    'stew' => Icons.soup_kitchen_outlined,
    'casserole' => Icons.kitchen_outlined,
    'baking' => Icons.bakery_dining_outlined,
    'pasta' => Icons.ramen_dining_outlined,
    'rice' => Icons.rice_bowl_outlined,
    'potato' => Icons.dinner_dining_outlined,
    'bread' => Icons.bakery_dining_outlined,
    'cake' => Icons.cake_outlined,
    'grilling' => Icons.outdoor_grill_outlined,
    'sauce' => Icons.tapas_outlined,
    _ => Icons.bakery_dining_outlined,
  };

  Map<String, String> get discoveryCategories => {
    'all': 'Alle',
    if (recipes.any((r) => r.categories.contains('christmas')))
      'christmas': 'Weihnachten',
    for (final entry in recipeCategoryLabels.entries)
      if (entry.key != 'breakfast') entry.key: entry.value,
  };

  Color categoryAccent(String key) => switch (key) {
    'meat' || 'grilling' => AppColors.categoryMeat,
    'fish' => AppColors.categoryFish,
    'vegetarian' || 'vegan' || 'salad' => AppColors.categoryVegetables,
    'dessert' || 'cake' || 'baking' => AppColors.categoryDessert,
    'pasta' || 'rice' || 'potato' || 'bread' => AppColors.categoryStarch,
    _ => AppColors.sage,
  };

  Widget recipeCategoryTile(String key, String label) {
    // Filter-Pillen ersetzen das frühere Herz-Menü.
    const filters = {'remembered': 1, 'favorites': 2, 'pantry': 3};
    const filterIcons = {
      'christmas': Icons.park_outlined,
      'remembered': Icons.bookmark_border,
      'favorites': Icons.favorite_border,
      'pantry': Icons.kitchen_outlined,
    };
    final filter = filters[key];
    final selected = filter != null
        ? recipeFilter == filter && recipeCategory == null
        : recipeFilter == 0 && (recipeCategory ?? 'all') == key;
    final colors = Theme.of(context).colorScheme;
    void select() {
      if (filter != null &&
          promptGuest(filter == 3 ? AppSection.pantry : AppSection.recipes)) {
        return;
      }
      updateUi(() {
        recipeFilter = filter == null || selected ? 0 : filter;
        discoveryVisibleLimit = 12;
        recipeCategory = filter != null || key == 'all' || recipeCategory == key
            ? null
            : key;
      });
    }

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: select,
      child: Material(
        key: selected ? recipeCategoryAnchor : null,
        color: selected ? colors.onSurface : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected
                ? colors.onSurface
                : colors.outline.withValues(alpha: .55),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: select,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              filterIcons[key] == null ? 16 : 12,
              10,
              16,
              10,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (filterIcons[key] != null) ...[
                  Icon(
                    filterIcons[key],
                    size: 15,
                    color: selected ? colors.surface : colors.secondary,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? colors.surface : colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> showRecipeCategories() async {
    var categorySearch = '';
    final selection = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              22,
              8,
              22,
              22 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SizedBox(
              height: (MediaQuery.sizeOf(context).height * .65).clamp(200, 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Was möchtest du kochen?',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Kategorien schließen',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  gap(14),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Kategorie suchen',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (value) => setSheetState(
                      () => categorySearch = value.trim().toLowerCase(),
                    ),
                  ),
                  gap(18),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final entry in discoveryCategories.entries.where(
                            (entry) => entry.value.toLowerCase().contains(
                              categorySearch,
                            ),
                          ))
                            ChoiceChip(
                              avatar: RecipeCategoryIcon(
                                entry.key,
                                color: (recipeCategory ?? 'all') == entry.key
                                    ? Theme.of(context).colorScheme.primary
                                    : categoryAccent(entry.key),
                                size: 22,
                                fallback: categoryIcon(entry.key),
                              ),
                              label: Text(entry.value),
                              selected: (recipeCategory ?? 'all') == entry.key,
                              showCheckmark: false,
                              onSelected: (_) =>
                                  Navigator.pop(context, entry.key),
                            ),
                          if (!discoveryCategories.values.any(
                            (value) =>
                                value.toLowerCase().contains(categorySearch),
                          ))
                            Text('Keine Kategorie gefunden.', style: muted),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (selection != null && mounted) {
      updateUi(() {
        recipeFilter = 0;
        discoveryVisibleLimit = 12;
        recipeCategory = selection == 'all' ? null : selection;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final anchor = recipeCategoryAnchor.currentContext;
        if (mounted && anchor != null) {
          Scrollable.ensureVisible(
            anchor,
            alignment: .5,
            duration: const Duration(milliseconds: 180),
          );
        }
      });
    }
  }

  List<Widget> recipeDiscoveryView() {
    if (recipeSearchOpen && query.trim().isEmpty) {
      return recipeSearchSuggestions();
    }
    final filtered = discoveryFilteredRecipes;
    final searching =
        query.trim().isNotEmpty || recipeCategory != null || recipeFilter != 0;
    final now = DateTime.now();
    final dayIndex = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(2026)).inDays;
    final featured = filtered.isEmpty
        ? null
        : filtered[searching ? 0 : dayIndex % filtered.length];
    final remainingRecipes = filtered
        .where((recipe) => recipeFilter != 0 || recipe.id != featured?.id)
        .toList();
    return [
      Row(
        children: [
          IconButton(
            tooltip: 'Kategorien durchsuchen',
            onPressed: showRecipeCategories,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              shape: const CircleBorder(),
              side: BorderSide(
                color: Theme.of(context).colorScheme.outline
                    .withValues(alpha: .55),
              ),
            ),
            icon: const Icon(Icons.tune_rounded, size: 20),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in {
                    'all': 'Alle',
                    'pantry': 'Aus Vorrat',
                    ...Map.of(discoveryCategories)..remove('all'),
                  }.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: recipeCategoryTile(entry.key, entry.value),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      gap(14),
      if (searching)
        section(
          switch (recipeFilter) {
            1 => 'Gemerkte Rezepte',
            2 => 'Favoriten',
            3 => 'Aus deinem Vorrat',
            _ => 'Suchergebnisse',
          },
          action: TextButton(
            onPressed: clearRecipeSearch,
            child: const Text('Zurücksetzen'),
          ),
        )
      else
        section('Rezept des Tages'),
      if (filtered.isEmpty)
        panel(
          Text(
            discoveryCatalog.isEmpty
                ? 'Noch keine veröffentlichten Rezepte vorhanden.'
                : recipeFilter == 2
                ? 'Noch keine Favoriten für diese Auswahl. Markiere ein Rezept mit „Favorit“.'
                : recipeFilter == 1
                ? 'Noch keine gemerkten Rezepte für diese Auswahl. Speichere ein Rezept mit „Merken“.'
                : recipeFilter == 3
                ? 'Keine passenden Rezepte zu deinem Vorrat. Ergänze Zutaten im Vorrat oder ändere deine Suche.'
                : 'Keine passenden Rezepte. Probiere einen anderen Suchbegriff oder eine andere Kategorie.',
            style: muted,
          ),
        ),
      if (featured != null && recipeFilter == 0)
        recipeCard(featured, featured: true),
      if ((recipeFilter != 0 && filtered.isNotEmpty) ||
          filtered.length > 1) ...[
        gap(20),
        if (recipeFilter == 0)
          section(searching ? 'Weitere Treffer' : 'Weitere Rezepte'),
        recipeGrid(remainingRecipes.take(discoveryVisibleLimit).toList()),
      ],
      gap(22),
      Center(
        child: Text(
          '${filtered.length} von ${discoveryCatalog.length} Rezepten',
          style: muted,
        ),
      ),
    ];
  }

  Widget recipeGrid(List<Recipe> items) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 700
          ? 3
          : constraints.maxWidth >= 260
          ? 2
          : 1;
      final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 14,
        children: [
          for (final recipe in items)
            SizedBox(width: width, child: recipeCard(recipe)),
        ],
      );
    },
  );
}
