import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/recipe_quality.dart';
import 'planning_diner.dart';

enum HouseholdMealMode {
  together(
    'Ein Gericht für alle',
    'Alle angegebenen Abneigungen berücksichtigen.',
  ),
  adapt(
    'Gemeinsam mit Anpassungen',
    'Geprüfte kleine Änderungen je Portion erlauben.',
  ),
  twoMeals(
    'Zwei Gerichte erlauben',
    'Bei Bedarf zwei Gerichte mit passenden Portionen planen.',
  );

  const HouseholdMealMode(this.label, this.hint);
  final String label, hint;
  static HouseholdMealMode fromName(String? value) =>
      values.firstWhere((m) => m.name == value, orElse: () => adapt);
}

class HouseholdMealSettings {
  const HouseholdMealSettings({
    this.mode = HouseholdMealMode.adapt,
    this.dayDiners = const {},
  });
  final HouseholdMealMode mode;
  final Map<String, Set<String>> dayDiners;
  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'day_diners': {
      for (final e in dayDiners.entries) e.key: e.value.toList()..sort(),
    },
  };
  factory HouseholdMealSettings.fromJson(Map<String, dynamic> data) =>
      HouseholdMealSettings(
        mode: HouseholdMealMode.fromName(data['mode'] as String?),
        dayDiners: {
          for (final e in (data['day_diners'] as Map? ?? {}).entries)
            e.key as String: (e.value as List).cast<String>().toSet(),
        },
      );
}

String householdVariantPortions(
  Recipe recipe,
  HouseholdRecipeVariant variant,
  int portions,
) => (variant.portions * portions / recipe.servings)
    .toStringAsFixed(2)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');

String foodPreferenceFamily(String value) {
  final text = value
      .toLowerCase()
      .trim()
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue')
      .replaceAll('ß', 'ss');
  if (RegExp(r'tomate|tomato|passata|ketchup').hasMatch(text)) return 'tomate';
  if (RegExp(r'zwiebel|onion').hasMatch(text)) return 'zwiebel';
  if (RegExp(r'paprika|bell pepper').hasMatch(text)) return 'paprika';
  if (RegExp(r'pilz|champignon|mushroom|shiitake|pfifferling').hasMatch(text)) {
    return 'pilz';
  }
  if (RegExp(r'brokkoli|broccoli').hasMatch(text)) return 'brokkoli';
  if (RegExp(r'karotte|moehre|carrot').hasMatch(text)) return 'karotte';
  if (RegExp(r'spinat|spinach').hasMatch(text)) return 'spinat';
  if (RegExp(r'gurke|cucumber').hasMatch(text)) return 'gurke';
  if (RegExp(r'nuss|nuesse|mandel|schalenfruechte').hasMatch(text)) {
    return 'nuss';
  }
  return text.replaceAll(RegExp(r'\s+'), ' ');
}

bool ingredientMatchesPreference(
  IngredientAmount ingredient,
  String preference,
) {
  final family = foodPreferenceFamily(preference);
  return family == foodPreferenceFamily(ingredient.name) ||
      family == foodPreferenceFamily(ingredient.ingredientId);
}

bool dinerLikesRecipe(PlanningDiner diner, Recipe recipe) => !recipe.ingredients
    .any((i) => diner.dislikes.any((d) => ingredientMatchesPreference(i, d)));

/// A culinary rule is valid only for the exact reviewed food and instructions.
String recipeAdaptationBasis(Recipe r) {
  final items = [...r.ingredients]
    ..sort((a, b) => a.referenceKey.compareTo(b.referenceKey));
  return sha256
      .convert(
        utf8.encode(
          jsonEncode([
            r.servings,
            r.minutes,
            r.activeMinutes,
            r.steps,
            for (final i in items)
              [
                i.referenceKey,
                i.ingredientId,
                i.name,
                i.quantity.toStringAsFixed(6),
                i.unit,
              ],
          ]),
        ),
      )
      .toString();
}

(Recipe, String)? recipeForDiner(
  Recipe recipe,
  PlanningDiner diner,
  HouseholdMealMode mode,
) {
  // Removing a disliked ingredient never relaxes a fixed restriction.
  if (!diner.allows(recipe)) return null;
  if (dinerLikesRecipe(diner, recipe)) return (recipe, '');
  if (mode == HouseholdMealMode.together) return null;
  for (final rule in recipe.adaptationRules) {
    if (rule['basis'] != recipeAdaptationBasis(recipe) ||
        !const ['omit', 'separate', 'replace'].contains(rule['kind']) ||
        rule['ingredients'] is! List ||
        rule['steps'] is! List ||
        rule['added_allergens'] is! List ||
        rule['compatible_diets'] is! List) {
      continue;
    }
    final snapshot = recipeSnapshot(recipe)..remove('adaptation_rules');
    final extra = (rule['extra_minutes'] as num? ?? 5).toInt();
    if (extra < 0 || extra > 60) continue;
    snapshot.addAll({
      'id': '${recipe.id}~${rule['id']}',
      'source_recipe_id': recipe.id,
      'ingredients': rule['ingredients'],
      'steps': rule['steps'],
      'minutes': recipe.minutes + extra,
      'active_minutes': recipe.activeMinutes == null
          ? null
          : recipe.activeMinutes! + extra,
      'verified_allergens': recipe.verifiedAllergens == null
          ? null
          : {
              ...recipe.verifiedAllergens!,
              ...(rule['added_allergens'] as List).cast<String>(),
            }.toList(),
      'verified_diets': recipe.verifiedDiets
          ?.where((d) => (rule['compatible_diets'] as List).contains(d))
          .toList(),
      for (final key in recipeNutritionFields) key: null,
    });
    final adapted = recipeFromSnapshot(snapshot);
    if (!inspectRecipeQuality(adapted).hasBlockingIssues &&
        diner.allows(adapted) &&
        dinerLikesRecipe(diner, adapted)) {
      return (adapted, rule['note'] as String? ?? 'Geprüfte Rezeptanpassung');
    }
  }
  return null;
}

bool householdRecipeAllows(Recipe recipe, List<PlanningDiner> diners) {
  if (recipe.householdVariants.isEmpty) {
    return diners.every((d) => d.allows(recipe) && dinerLikesRecipe(d, recipe));
  }
  final assigned = recipe.householdVariants.expand((v) => v.dinerIds).toList();
  if (assigned.length != diners.length ||
      assigned.toSet().length != assigned.length ||
      !assigned.toSet().containsAll(diners.map((d) => d.id))) {
    return false;
  }
  return diners.every((d) {
    final group = recipe.householdVariants.singleWhere(
      (v) => v.dinerIds.contains(d.id),
    );
    return d.allows(group.recipe) && dinerLikesRecipe(d, group.recipe);
  });
}

Recipe combineHouseholdRecipes(List<HouseholdRecipeVariant> groups) {
  final count = groups.fold<int>(0, (n, g) => n + g.portions);
  if (count < 1 ||
      groups.length > 30 ||
      groups.any((g) => g.recipe.householdVariants.isNotEmpty)) {
    throw ArgumentError(
      'Ein oder zwei flache Haushaltsvarianten erforderlich.',
    );
  }
  final amounts = <(String, String), IngredientAmount>{};
  for (final g in groups) {
    for (final i in g.recipe.ingredients) {
      final key = (i.ingredientId, i.unit),
          previous = amounts[(i.ingredientId, i.unit)];
      amounts[key] = IngredientAmount(
        i.ingredientId,
        i.name,
        (previous?.quantity ?? 0) + i.quantity * g.portions / g.recipe.servings,
        i.unit,
      );
    }
  }
  final sources = {for (final g in groups) ...g.recipe.originIds};
  final different = sources.length > 1;
  final minutes = different
      ? groups.fold<int>(0, (n, g) => n + g.recipe.minutes)
      : groups.map((g) => g.recipe.minutes).reduce(math.max);
  final active = groups.any((g) => g.recipe.activeMinutes == null)
      ? null
      : different
      ? groups.fold<int>(0, (n, g) => n + g.recipe.activeMinutes!)
      : groups.map((g) => g.recipe.activeMinutes!).reduce(math.max);
  final first = groups.first.recipe;
  final snapshot = recipeSnapshot(first)..remove('adaptation_rules');
  final signature = jsonEncode([
    for (final g in groups) [g.recipe.id, g.portions, g.dinerIds],
  ]);
  snapshot.addAll({
    'id':
        'household:${sha256.convert(utf8.encode(signature)).toString().substring(0, 20)}',
    'source_recipe_id': null,
    'name': different
        ? groups.map((g) => g.recipe.name).join(' + ')
        : '${first.name}${groups.any((g) => g.note.isNotEmpty) ? ' · angepasst' : ''}',
    'servings': count,
    'minutes': minutes,
    'active_minutes': active,
    'categories': ['main'],
    'ingredients': [
      for (final i in amounts.values)
        {
          'ingredient_id': i.ingredientId,
          'name': i.name,
          'quantity': i.quantity,
          'unit': i.unit,
          'step_key': i.referenceKey,
        },
    ],
    'steps': [
      if (groups.length > 1) 'Die Portionen getrennt zubereiten und eindeutig zuordnen. Zutaten für unterschiedliche Gruppen nicht vermischen.',
      for (var n = 0; n < groups.length; n++) ...[
        '{{group_portions:$n}} Portionen für ${groups[n].dinerNames.join(', ')} · ${groups[n].recipe.name}',
        if (groups[n].note.isNotEmpty) groups[n].note,
        for (final step in groups[n].recipe.steps)
          step.replaceAllMapped(
            RegExp(r'\{\{ingredient:([^}]+)\}\}'),
            (m) => ingredientToken('group$n:${m[1]}'),
          ),
      ],
    ],
    'verified_allergens': groups.any((g) => g.recipe.verifiedAllergens == null)
        ? null
        : {for (final g in groups) ...g.recipe.verifiedAllergens!}.toList(),
    'verified_diets': groups.any((g) => g.recipe.verifiedDiets == null)
        ? null
        : first.verifiedDiets!
              .where(
                (d) => groups.every((g) => g.recipe.verifiedDiets!.contains(d)),
              )
              .toList(),
    for (var n = 0; n < recipeNutritionFields.length; n++)
      recipeNutritionFields[n]:
          groups.any(
            (g) => recipeSnapshot(g.recipe)[recipeNutritionFields[n]] == null,
          )
          ? null
          : groups.fold<double>(
                  0,
                  (sum, g) =>
                      sum +
                      (recipeSnapshot(g.recipe)[recipeNutritionFields[n]]
                              as num) *
                          g.portions,
                ) /
                count,
    'household_variants': [
      for (final g in groups)
        {
          'recipe': recipeSnapshot(g.recipe)..remove('adaptation_rules'),
          'portions': g.portions,
          'diner_ids': g.dinerIds,
          'diner_names': g.dinerNames,
          'note': g.note,
        },
    ],
  });
  return recipeFromSnapshot(snapshot);
}

List<Recipe> householdMealOptions({
  required List<Recipe> catalog,
  required List<PlanningDiner> diners,
  required HouseholdMealMode mode,
  required bool Function(Recipe) canUse,
}) {
  if (diners.isEmpty || diners.any((d) => !d.rulesKnown)) return [];
  catalog = catalog.where(isDinnerRecipe).toList();
  List<HouseholdRecipeVariant> group(
    List<(PlanningDiner, Recipe, String)> assignments,
  ) {
    final grouped = <String, List<(PlanningDiner, Recipe, String)>>{};
    for (final a in assignments) {
      (grouped[a.$2.id] ??= []).add(a);
    }
    return [
      for (final list in grouped.values)
        HouseholdRecipeVariant(
          recipe: list.first.$2,
          portions: list.length,
          dinerIds: [for (final a in list) a.$1.id],
          dinerNames: [for (final a in list) a.$1.name],
          note: list.first.$3,
        ),
    ];
  }

  final common = <Recipe>[];
  for (final recipe in catalog) {
    final assignments = <(PlanningDiner, Recipe, String)>[];
    for (final d in diners) {
      final option = recipeForDiner(recipe, d, mode);
      if (option != null) assignments.add((d, option.$1, option.$2));
    }
    if (assignments.length == diners.length) {
      final groups = group(assignments);
      final combined = groups.length == 1 && groups.single.note.isEmpty
          ? recipe
          : combineHouseholdRecipes(groups);
      if (canUse(combined)) common.add(combined);
    }
  }
  if (common.isNotEmpty || mode != HouseholdMealMode.twoMeals) return common;
  final options = <Recipe>[];
  for (var a = 0; a < catalog.length; a++) {
    for (var b = a + 1; b < catalog.length; b++) {
      final assignments = <(PlanningDiner, Recipe, String)>[];
      for (final d in diners) {
        var option = recipeForDiner(catalog[a], d, mode);
        option ??= recipeForDiner(catalog[b], d, mode);
        if (option != null) assignments.add((d, option.$1, option.$2));
      }
      if (assignments.length != diners.length) continue;
      final groups = group(assignments);
      if (groups.length < 2 ||
          {for (final g in groups) ...g.recipe.originIds}.length != 2) {
        continue;
      }
      final combined = combineHouseholdRecipes(groups);
      if (canUse(combined)) options.add(combined);
      if (options.length >= 40) return options;
    }
  }
  return options;
}
