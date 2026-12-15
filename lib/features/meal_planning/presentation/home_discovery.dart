part of 'planning_page.dart';

extension _HomeDiscovery on _PlanningPageState {
  Color get homeGreen => homeColors.brightness == Brightness.dark
      ? homeColors.primary
      : const Color(0xff205d3b);

  Widget homeSurface({Key? key, required Widget child, double radius = 18}) =>
      Container(
        key: key,
        decoration: BoxDecoration(
          color: homeColors.surface,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );

  void homeSearch() {
    selectTab(AppSection.recipes);
    updateUi(() {
      collectionPage = CollectionScreen.discovery;
      recipeCategory = null;
      recipeFilter = 0;
      discoveryVisibleLimit = 12;
      query = '';
      searchController.clear();
    });
    discoveryFocus.requestFocus();
  }

  Widget homeHero(List<Recipe> ideas, String? featuredId) {
    final photos = ideas.where((r) => recipeImageSource(r) != null);
    final cover =
        photos
            .where((r) => r.name.toLowerCase().contains('lachs'))
            .firstOrNull ??
        photos.where((r) => r.id != featuredId).firstOrNull ??
        photos.firstOrNull;
    return ClipRRect(
      borderRadius: BorderRadius.circular(23),
      child: Stack(
        children: [
          Positioned.fill(
            child: cover == null
                ? const ColoredBox(color: Color(0xff205d3b))
                : recipePhoto(cover, height: 200),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xd9000000),
                    Color(0x88000000),
                    Color(0x10000000),
                  ],
                  stops: [0, .48, 1],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 23, 16, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Inspiration &\nEntdecken',
                  style: homeText(
                    26,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ).copyWith(height: 1.04, letterSpacing: -.75),
                ),
                gap(8),
                Text(
                  'Neue Rezepte, saisonale Ideen\nund smarte Meal-Pläne.',
                  style: homeText(14, color: Colors.white),
                ),
                gap(12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    child: InkWell(
                      key: const ValueKey('home-search'),
                      borderRadius: BorderRadius.circular(28),
                      onTap: homeSearch,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.search,
                              color: Colors.black,
                              size: 19,
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                'Rezepte, Zutaten oder Ideen suchen',
                                style: homeText(12, color: Colors.black87),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> homeResults(
    String title,
    String description,
    List<Recipe> results, {
    Map<String, String> reasons = const {},
  }) async {
    final recipe = await showModalBottomSheet<Recipe>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .8,
        child: SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.all(18),
            itemCount: results.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: homeSection(title)),
                        IconButton(
                          tooltip: 'Schließen',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    Text(description),
                    gap(16),
                    if (results.isEmpty)
                      const Text('Aktuell keine passenden Rezepte.'),
                  ],
                );
              }
              final r = results[index - 1];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(
                  width: 64,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: recipePhoto(r, height: 54),
                  ),
                ),
                title: Text(r.name),
                subtitle: Text(
                  reasons.containsKey(r.id)
                      ? '${r.minutes} Min. · ${reasons[r.id]}'
                      : '${r.minutes} Min.',
                ),
                onTap: () => Navigator.pop(context, r),
              );
            },
          ),
        ),
      ),
    );
    if (mounted && recipe != null) details(recipe);
  }

  void homeCategory(String label, List<Recipe> ideas) {
    switch (label) {
      case 'Menüs':
        openMenus();
      case 'Beliebt':
        final sorted = ideas.where((r) => r.favoriteCount > 0).toList()
          ..sort((a, b) => b.favoriteCount.compareTo(a.favoriteCount));
        homeResults(
          label,
          'Nach Anzahl der Favoriten in Zutio sortiert.',
          sorted,
        );
      case 'Saisonal':
        final ingredients = switch (pantryToday.month) {
          3 || 4 || 5 => ['Spargel', 'Spinat', 'Radieschen', 'Bärlauch'],
          6 || 7 || 8 => ['Tomate', 'Zucchini', 'Gurke', 'Paprika'],
          9 || 10 || 11 => ['Kürbis', 'Pilz', 'Birne', 'Rote Bete'],
          _ => ['Grünkohl', 'Rosenkohl', 'Lauch', 'Pastinake', 'Rotkohl'],
        };
        homeResults(
          label,
          'Saisonideen mit ${ingredients.join(', ')}.',
          ideas
              .where(
                (r) => r.ingredients.any(
                  (i) => ingredients.any(
                    (name) => RegExp(
                      '(?:^|[ -])$name',
                      caseSensitive: false,
                    ).hasMatch(i.name),
                  ),
                ),
              )
              .toList(),
        );
      case 'Für Gäste':
        homeResults(
          label,
          'Gerichte für mindestens vier Personen.',
          ideas.where((r) => r.servings >= 4).toList(),
        );
      case 'Gesund':
        homeResults(
          label,
          'Salate und vegetarische oder vegane Suppen.',
          ideas
              .where(
                (r) =>
                    r.categories.contains('salad') ||
                    (r.categories.contains('soup') &&
                        r.categories.any(
                          const {'vegetarian', 'vegan'}.contains,
                        )),
              )
              .toList(),
        );
    }
  }

  Widget homeCategories(List<Recipe> ideas) => LayoutBuilder(
    builder: (context, box) {
      const tiles = [
        ('Beliebt', Icons.local_fire_department_outlined),
        ('Saisonal', Icons.eco_outlined),
        ('Für Gäste', Icons.soup_kitchen_outlined),
        ('Menüs', Icons.layers_outlined),
        ('Gesund', Icons.favorite_border),
      ];
      final columns =
          box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 340
          ? 5
          : 3;
      return Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          for (final (label, icon) in tiles)
            SizedBox(
              width: (box.maxWidth - 7 * (columns - 1)) / columns,
              child: homeSurface(
                radius: 14,
                child: InkWell(
                  onTap:
                      homeDataUnavailable ||
                          (label == 'Menüs' && (menuBusy || saving))
                      ? null
                      : () => homeCategory(label, ideas),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      children: [
                        Icon(icon, size: 24, color: homeGreen),
                        gap(4),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: homeText(11.5, weight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget homeMatches(List<Recipe> matches) {
    final count = matches.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.shopping_basket_outlined, color: homeGreen, size: 28),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: Text(
                'Aus deinem Vorrat',
                style: homeText(18, weight: FontWeight.w700),
              ),
            ),
            Flexible(
              flex: 2,
              fit: FlexFit.loose,
              child: TextButton(
                onPressed: () => homeResults(
                  'Aus deinem Vorrat',
                  'Weitere Rezepte mit deinen Zutaten.',
                  matches,
                ),
                style: TextButton.styleFrom(
                  foregroundColor: homeGreen,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: const Text('Alle anzeigen ›'),
              ),
            ),
          ],
        ),
        Text(
          count == 1
              ? '1 passendes Rezept mit deinen Zutaten.'
              : '$count passende Rezepte mit deinen Zutaten.',
          style: homeText(12, color: homeColors.onSurfaceVariant),
        ),
        gap(10),
        Row(
          children: [
            for (final r in matches.take(3))
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: homeSurface(
                    child: Stack(
                      children: [
                        InkWell(
                          onTap: () => details(r),
                          child: recipePhoto(r, height: 112),
                        ),
                        Positioned(
                          right: 2,
                          top: 2,
                          child: recipeHeartButton(r),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  void homeShopping({required bool offers}) {
    selectTab(AppSection.shopping);
    updateUi(() => shoppingOffersVisible = offers);
  }

  Widget homeOffers() => homeSurface(
    child: Semantics(
      button: true,
      label: 'Aktuelle Angebote',
      excludeSemantics: true,
      onTap: () => homeShopping(offers: true),
      child: InkWell(
        key: const ValueKey('home-offers'),
        onTap: () => homeShopping(offers: true),
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: 96,
                  height: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/images/recipes/editorial-20261207-zutio-20261207-bruschetta-mit-tomaten-und-basilikum.webp',
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              homeColors.surface,
                              homeColors.surface.withValues(alpha: .92),
                              homeColors.surface.withValues(alpha: .08),
                            ],
                            stops: const [0, .48, 1],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
              child: Row(
                children: [
                  Image.asset(
                    'assets/images/rewe_logo.png',
                    width: 44,
                    semanticLabel: 'REWE',
                  ),
                  const SizedBox(width: 6),
                  const ColoredBox(
                    color: Color(0xffffdf00),
                    child: Padding(
                      padding: EdgeInsets.all(3),
                      child: Text(
                        'EDEKA',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: Color(0xff0055a4),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Aktuelle Angebote',
                          style: homeText(17, weight: FontWeight.w700),
                        ),
                        Text(
                          'Passende Deals zu deinen Rezepten.',
                          style: homeText(
                            12,
                            color: homeColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: homeColors.surface.withValues(alpha: .85),
                    child: Icon(
                      Icons.chevron_right,
                      color: homeGreen,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
