part of 'planning_page.dart';

extension _CookingAssistantViews on _PlanningPageState {
  String get cookingAssistantPrefix =>
      'mise-cooking-chat:${Uri.encodeComponent(widget.client?.rest.url ?? (widget.isDemo ? 'demo' : 'local'))}:${widget.user?.id ?? 'guest'}:';
  Map<String, dynamic> cookingAssistantExport() {
    final data = <String, dynamic>{};
    for (final key in LocalStore.instance.keys.where(
      (k) => k.startsWith(cookingAssistantPrefix),
    )) {
      try {
        data[key.substring(cookingAssistantPrefix.length)] = jsonDecode(
          LocalStore.instance.read(key)!,
        );
      } catch (_) {
        /* Keep other account data exportable when a local chat is damaged. */
      }
    }
    return data;
  }

  bool assistantAllowsCatalog(Recipe recipe) =>
      isDinnerRecipe(recipe) &&
      !hiddenRecipes.contains(recipe.id) &&
      recipeRatings[recipe.id] != 1 &&
      matchesVerifiedRestrictions(recipe, diet, {
        ...exclusions,
        ...personalExclusions,
      }) &&
      planningDiners
          .where((d) => d.participates)
          .every((d) => d.allows(recipe));
  bool assistantAllowsDraft(Recipe recipe) {
    if (!isDinnerRecipe(recipe) ||
        exclusions.isNotEmpty ||
        personalExclusions.isNotEmpty) {
      return false;
    }
    final diners = planningDiners.where((d) => d.participates);
    if (diners.any((d) => !d.rulesKnown || d.exclusions.isNotEmpty)) {
      return false;
    }
    final diets = {diet, ...diners.map((d) => d.diet)}
      ..remove('Ohne Einschränkung');
    if (diets.isEmpty) return true;
    // Only the closed plant-based templates can meet a dietary preference by
    // construction. Arbitrary variants never inherit reviewed catalog labels.
    return recipe.id.startsWith('assistant-template-') &&
        recipe.categories.contains('vegan') &&
        diets.every((d) => d == 'Vegetarisch' || d == 'Vegan');
  }

  Future<void> openCookingAssistant() async {
    if (promptGuest(AppSection.home)) return;
    final scope = offlineScope;
    final owner = widget.user?.id;
    final route = MaterialPageRoute<CookingAssistantSelection>(
      builder: (_) => CookingAssistantPage(
        catalog: dinnerRecipes,
        storageKey: '$cookingAssistantPrefix$scope',
        pantry: pantry
            .where((p) {
              final days = daysUntilDue(p);
              return days == null || days >= 0;
            })
            .map((p) => Map<String, dynamic>.from(p))
            .toList(),
        favorites: {...favoriteRecipes},
        portions: servings,
        allowCatalog: assistantAllowsCatalog,
        allowDraft: assistantAllowsDraft,
        rulesNotice:
            exclusions.isNotEmpty ||
                personalExclusions.isNotEmpty ||
                planningDiners
                    .where((d) => d.participates)
                    .any((d) => !d.rulesKnown || d.exclusions.isNotEmpty)
            ? 'Mit festen Ausschlüssen nutze ich nur passend geprüfte Katalogrezepte. Neue Entwürfe erhalten keine automatische Freigabe.'
            : null,
      ),
    );
    final subscription = widget.client?.auth.onAuthStateChange.listen((event) {
      if (event.session?.user.id != owner && route.isActive) {
        route.navigator?.removeRoute(route);
      }
    });
    CookingAssistantSelection? selection;
    try {
      selection = await Navigator.of(context).push(route);
    } finally {
      await subscription?.cancel();
    }
    if (selection == null ||
        !mounted ||
        owner != widget.user?.id ||
        scope != offlineScope) {
      return;
    }
    final suggestion = selection.suggestion;
    final chosenPortions = selection.portions;
    if (suggestion.isDraft) {
      if (cloudOffline) {
        offlineEditMessage();
        return;
      }
      if (!assistantAllowsDraft(suggestion.recipe)) return;
      editPersonalRecipe();
      final recipe = suggestion.recipe;
      final factor = chosenPortions / recipe.servings;
      updateUi(() {
        tab = AppSection.recipes;
        collectionPage = CollectionScreen.importPreview;
        importedPreview = true;
        personalRecipeDraft.addAll({
          'kind': 'assistant',
          'name': recipe.name,
          'servings': '$chosenPortions',
          'minutes': '${recipe.minutes}',
          'categories': recipe.categories.toList(),
          'source': 'Koch-Assistent',
          'notes':
              suggestion.source ??
              'Nach festen Kochregeln zusammengestellter Entwurf.',
          'ingredients': [
            for (var index = 0; index < recipe.ingredients.length; index++)
              {
                'key': 'assistant-$index',
                'id': recipe.ingredients[index].ingredientId,
                'name': recipe.ingredients[index].name,
                'quantity': '${recipe.ingredients[index].quantity * factor}',
                'unit': recipe.ingredients[index].unit,
              },
          ],
          'steps': [
            for (final entry in renderedRecipeSteps(
              recipe,
              portions: chosenPortions,
            ).asMap().entries)
              {'key': 'assistant-${entry.key}', 'text': entry.value},
          ],
        });
      });
    } else if (assistantAllowsCatalog(suggestion.recipe)) {
      details(suggestion.recipe);
      updateUi(() => detailServings = chosenPortions);
    }
  }

  Widget cookingAssistantButton() => IconButton.filledTonal(
    key: const ValueKey('home-cooking-assistant'),
    tooltip: 'Koch-Assistent öffnen',
    onPressed: openCookingAssistant,
    style: IconButton.styleFrom(
      minimumSize: const Size(44, 44),
      shape: const CircleBorder(),
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 21),
  );
}
