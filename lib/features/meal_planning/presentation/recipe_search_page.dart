part of 'planning_page.dart';

extension _RecipeSearchActions on _PlanningPageState {
  Widget discoveryRefresh(Widget list) {
    if (!recipeDiscoveryActive ||
        (widget.catalogRepository == null && widget.client == null)) {
      return list;
    }
    return RefreshIndicator(
      key: list.key,
      onRefresh: () async {
        final repository =
            widget.catalogRepository ??
            SupabaseRecipeRepository(widget.client!);
        try {
          final updated = repository is CachedRecipeRepository
              ? await repository.refresh()
              : await repository.getAll();
          if (!mounted ||
              (repository is CachedRecipeRepository &&
                  repository.snapshot.value?.offline == true))
            return;
          updateUi(() {
            // RecipeLoader follows the cache's snapshot, including later updates.
            refreshedCatalog = repository is CachedRecipeRepository
                ? null
                : updated;
            discoveryVisibleLimit = 12;
          });
        } catch (_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Aktualisierung fehlgeschlagen. Deine bisherigen Rezepte bleiben verfügbar.',
              ),
            ),
          );
        }
      },
      child: list,
    );
  }

  String get recipeSearchKey => 'recipe-search-v1:$marketOffersStorageKey';
  List<String> get recentRecipeSearches {
    final raw = LocalStore.instance.read(recipeSearchKey);
    if (raw != null) {
      try {
        final rows = jsonDecode(raw);
        if (rows is List) return rows.whereType<String>().take(5).toList();
      } on FormatException {
        return [];
      }
    }
    return [];
  }

  void scrollRecipesToTop() {
    if (recipeDiscoveryScrollController.positions.length == 1) {
      recipeDiscoveryScrollController.jumpTo(0);
    }
  }

  void openRecipeSearch({bool fromHome = false}) {
    if (fromHome) selectTab(AppSection.recipes);
    updateUi(() {
      if (fromHome) {
        collectionPage = CollectionScreen.discovery;
        recipeCategory = null;
        recipeFilter = 0;
        recipeSearchInput.clear();
      }
      recipeSearchOpen = true;
      discoveryVisibleLimit = 12;
    });
    scrollRecipesToTop();
    if (fromHome) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && recipeDiscoveryActive && recipeSearchOpen) {
          recipeSearchFocus.requestFocus();
        }
      });
    }
  }

  void clearRecipeSearch() {
    recipeSearchFocus.unfocus();
    updateUi(() {
      recipeSearchInput.clear();
      recipeSearchOpen = false;
      recipeCategory = null;
      recipeFilter = 0;
      discoveryVisibleLimit = 12;
    });
    scrollRecipesToTop();
  }

  void saveRecipeSearches(List<String> terms) => LocalStore.instance.writeLater(
    recipeSearchKey,
    terms.isEmpty ? null : jsonEncode(terms.take(5).toList()),
  );

  void rememberRecipeSearch(String value) {
    final term = value.trim();
    if (term.isEmpty) return;
    final recent = recentRecipeSearches
      ..removeWhere((s) => s.toLowerCase() == term.toLowerCase())
      ..insert(0, term);
    saveRecipeSearches(recent);
  }

  void submitRecipeSearch(String term) {
    if (term.trim().isEmpty) {
      clearRecipeSearch();
      return;
    }
    rememberRecipeSearch(term);
    recipeSearchFocus.unfocus();
    updateUi(() {
      recipeSearchInput.text = term.trim();
      recipeSearchOpen = true;
      discoveryVisibleLimit = 12;
    });
    scrollRecipesToTop();
  }

  List<Widget> recipeSearchSuggestions() {
    final recent = recentRecipeSearches;
    final counts = <String, int>{};
    final names = <String, String>{};
    final catalog = filterDiscovery('');
    for (final recipe in catalog) {
      final seen = <String>{};
      for (final ingredient in recipe.ingredients) {
        final name = ingredient.name.trim();
        final id = name.toLowerCase();
        if (name.isEmpty || !seen.add(id)) continue;
        names[id] = name;
        counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    final popular = counts.keys.toList()
      ..sort((a, b) {
        final order = counts[b]!.compareTo(counts[a]!);
        return order == 0 ? a.compareTo(b) : order;
      });
    return [
      if (recent.isNotEmpty) ...[
        section('Zuletzt von dir gesucht'),
        for (final term in recent)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.history, color: homeGreen),
            title: Text(term, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => submitRecipeSearch(term),
            trailing: IconButton(
              tooltip: '$term entfernen',
              icon: const Icon(Icons.close, size: 20),
              onPressed: () => updateUi(() {
                saveRecipeSearches(recent..remove(term));
              }),
            ),
          ),
        gap(14),
      ],
      if (popular.isNotEmpty) ...[
        section('Häufige Zutaten'),
        gap(8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final id in popular.take(12))
              ActionChip(
                label: Text(names[id]!, overflow: TextOverflow.ellipsis),
                onPressed: () => submitRecipeSearch(names[id]!),
              ),
          ],
        ),
      ] else if (recent.isEmpty)
        const Text('Keine Rezepte für diese Auswahl.'),
    ];
  }
}
