import '../../../core/quantities.dart';
import 'recipe.dart';

String substitutionName(String value) => value
    .toLowerCase()
    .trim()
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('ß', 'ss')
    .replaceAll(RegExp(r'\s+'), ' ');

class IngredientSubstitution {
  const IngredientSubstitution(this.original, this.replacement, this.hint);
  final IngredientAmount original, replacement;
  final String hint;
}

class _SubstitutionGroup {
  const _SubstitutionGroup(
    this.names,
    this.hint, {
    this.units = const {'g'},
    this.allergens = const {},
    this.diets = const {'Vegetarisch', 'Vegan'},
    this.onlySavory = true,
    this.requiresHeat = false,
  });
  final List<String> names;
  final String hint;
  final Set<String> units, allergens, diets;
  final bool onlySavory, requiresHeat;
}

/// Deliberately narrow culinary groups. No inferred package sizes, densities,
/// generic dairy/egg replacements or automatic removal of allergen metadata.
const _groups = [
  _SubstitutionGroup(
    ['Nudeln', 'Pasta', 'Penne', 'Fusilli', 'Spaghetti', 'Farfalle'],
    'Gleiche Trockenmenge verwenden; die Garzeit auf der Packung beachten.',
    allergens: {'Gluten', 'Eier'},
    diets: {'Vegetarisch'},
    onlySavory: false,
  ),
  _SubstitutionGroup(
    ['Brokkoli', 'Blumenkohl'],
    'In ähnlich große Röschen teilen und die Garzeit bis zur gewünschten Bissfestigkeit anpassen.',
  ),
  _SubstitutionGroup(
    ['Zucchini', 'Aubergine'],
    'Gleich groß schneiden. Aubergine gut durchgaren und bei Bedarf etwas mehr Öl verwenden.',
    requiresHeat: true,
  ),
  _SubstitutionGroup(
    ['Spinat', 'Blattspinat', 'Mangold'],
    'Blätter verwenden; feste Mangoldstiele klein schneiden und zuerst garen.',
  ),
  _SubstitutionGroup(
    ['Zwiebeln', 'Rote Zwiebeln', 'Weiße Zwiebeln'],
    'Gleiche Menge verwenden; rote Zwiebeln schmecken etwas milder.',
    units: {'g', 'Stück'},
  ),
  _SubstitutionGroup(
    ['Paprika', 'Rote Paprika', 'Gelbe Paprika', 'Grüne Paprika'],
    'Gleiche Menge verwenden; grüne Paprika schmeckt herber.',
    units: {'g', 'Stück'},
  ),
  _SubstitutionGroup([
    'Champignons',
    'Braune Champignons',
    'Weiße Champignons',
  ], 'Gleich groß schneiden und wie im Rezept zubereiten.'),
  _SubstitutionGroup(
    ['Olivenöl', 'Rapsöl', 'Sonnenblumenöl'],
    'Gleiche Menge verwenden; der Geschmack verändert sich etwas. Zum Braten ein dafür geeignetes Öl verwenden.',
    units: {'ml', 'EL', 'TL'},
  ),
];

class IngredientSubstitutions {
  const IngredientSubstitutions();

  List<IngredientSubstitution> suggestions({
    required Recipe recipe,
    required IngredientAmount ingredient,
    Iterable<IngredientAmount> knownIngredients = const [],
  }) {
    if (recipe.householdVariants.isNotEmpty) return [];
    final normalized = normalizeQuantity(
      ingredient.quantity,
      ingredient.unit,
      allowUnknown: true,
    );
    if (normalized == null) return [];
    final key = substitutionName(ingredient.name);
    final results = <IngredientSubstitution>[];
    final seen = <String>{ingredient.ingredientId};
    for (final group in _groups) {
      if (!group.names.map(substitutionName).contains(key) ||
          !group.units.contains(normalized.$2)) {
        continue;
      }
      if (group.onlySavory &&
          (recipe.categories.any(
                const {'baking', 'cake', 'dessert', 'bread'}.contains,
              ) ||
              RegExp(
                r'kuchen|muffin|brownie|brot|dessert',
                caseSensitive: false,
              ).hasMatch(recipe.name))) {
        continue;
      }
      if (group.requiresHeat &&
          (recipe.categories.contains('salad') ||
              RegExp(
                r'salat|salad|roh',
                caseSensitive: false,
              ).hasMatch(recipe.name))) {
        continue;
      }
      for (final name in group.names) {
        if (substitutionName(name) == key) continue;
        final known = knownIngredients
            .where((i) => substitutionName(i.name) == substitutionName(name))
            .toList();
        // Never invent an ID if the ingredient is already in the catalogue.
        final targets = known.isEmpty
            ? [
                IngredientAmount(
                  'substitute:${substitutionName(name)}',
                  name,
                  1,
                  normalized.$2,
                ),
              ]
            : known;
        for (final target in targets) {
          if (!seen.add(target.ingredientId)) continue;
          results.add(
            IngredientSubstitution(
              ingredient,
              IngredientAmount(
                target.ingredientId,
                target.name,
                ingredient.quantity,
                ingredient.unit,
                stepKey: ingredient.referenceKey,
              ),
              group.hint,
            ),
          );
        }
      }
    }
    return results;
  }

  Recipe apply(Recipe recipe, IngredientSubstitution substitution) =>
      applyAll(recipe, [substitution]);

  /// Apply against the original rows in one pass. A -> B and B -> C must not
  /// turn the first replacement into C or allocate its stock twice.
  Recipe applyAll(Recipe recipe, List<IngredientSubstitution> substitutions) {
    if (substitutions.isEmpty) return recipe;
    final groups = [
      for (final substitution in substitutions)
        _groups.firstWhere(
          (g) =>
              g.names
                  .map(substitutionName)
                  .contains(substitutionName(substitution.original.name)) &&
              g.names
                  .map(substitutionName)
                  .contains(substitutionName(substitution.replacement.name)),
        ),
    ];
    final byKey = {
      for (final change in substitutions)
        (
          change.original.ingredientId,
          canonicalQuantityUnit(change.original.unit),
        ): change,
    };
    final snapshot = recipeSnapshot(recipe);
    // A substitution freezes the configured meal. Rebuilding it from the
    // unmodified catalog base would silently undo the user's replacement.
    snapshot.remove('side_options');
    for (final field in recipeNutritionFields) {
      snapshot[field] = null;
    }
    snapshot['nutrition_is_estimated'] = true;
    final adjusted = recipe.ingredients.map((item) {
      final change =
          byKey[(item.ingredientId, canonicalQuantityUnit(item.unit))];
      return change == null
          ? item
          : IngredientAmount(
              change.replacement.ingredientId,
              change.replacement.name,
              item.quantity,
              item.unit,
              stepKey: item.referenceKey,
            );
    }).toList();
    final ingredientNames =
        recipe.ingredients.map((i) => i.name).toSet().toList()
          ..sort((a, b) => b.length.compareTo(a.length));
    final replacements = {
      for (final change in substitutions)
        substitutionName(change.original.name): change.replacement.name,
    };
    final names = RegExp(
      '(?<![a-zäöüß])(?:${ingredientNames.map(RegExp.escape).join('|')})(?![a-zäöüß])',
      caseSensitive: false,
    );
    // Ingredient tokens keep their reference keys. Free-text instructions get
    // the same name change; the explicit note covers preparation differences.
    snapshot['steps'] = [
      for (final step in recipe.steps)
        step.contains(' ersetzt: ')
            ? step
            : step.splitMapJoin(
                RegExp(r'\{\{ingredient:[^}]+\}\}'),
                onMatch: (m) => m[0]!,
                onNonMatch: (text) => text.replaceAllMapped(
                  names,
                  (m) => replacements[substitutionName(m[0]!)] ?? m[0]!,
                ),
              ),
      for (final change in substitutions)
        '${change.original.name} durch ${change.replacement.name} ersetzt: ${change.hint}',
    ];
    snapshot['ingredients'] = [
      for (final item in adjusted)
        {
          'ingredient_id': item.ingredientId,
          'name': item.name,
          'quantity': item.quantity,
          'unit': item.unit,
          'step_key': item.stepKey,
        },
    ];
    if (recipe.verifiedAllergens != null) {
      snapshot['verified_allergens'] = {
        ...recipe.verifiedAllergens!,
        for (final group in groups) ...group.allergens,
      }.toList();
    }
    if (recipe.verifiedDiets != null) {
      snapshot['verified_diets'] = recipe.verifiedDiets!
          .where((diet) => groups.every((group) => group.diets.contains(diet)))
          .toList();
    }
    if (groups.any((group) => !group.diets.contains('Vegan'))) {
      snapshot['categories'] = recipe.categories
          .where((c) => c != 'vegan')
          .toList();
    }
    return recipeFromSnapshot(snapshot);
  }
}
