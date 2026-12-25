import 'dart:async';

part 'recipe_sides.dart';

class IngredientAmount {
  const IngredientAmount(
    this.ingredientId,
    this.name,
    this.quantity,
    this.unit, {
    this.stepKey,
  });
  final String ingredientId;
  final String name;
  final double quantity;
  final String unit;
  final String? stepKey;
  String get referenceKey =>
      stepKey ?? Uri.encodeComponent('$ingredientId|$unit');
}

const planningAllergens = [
  'Milch',
  'Eier',
  'Erdnüsse',
  'Schalenfrüchte',
  'Gluten',
  'Soja',
];
const planningDiets = ['Vegetarisch', 'Vegan'];
const recipeNutritionFields = [
  'calories_kcal_per_serving',
  'protein_g_per_serving',
  'carbs_g_per_serving',
  'fat_g_per_serving',
];
const recipeMealTypeLabels = {
  'breakfast': 'Frühstück',
  'lunch': 'Mittagessen',
  'dinner': 'Abendessen / Abendbrot',
  'snack': 'Snack',
  'dessert': 'Dessert',
};
const recipePlanningFields = [
  'primary_side',
  'dish_type',
  'main_ingredient',
  'active_minutes',
  'preparation_method',
  'flavors',
  'cost_class',
];

String? validateActiveMinutes(String? value, int? totalMinutes) {
  if (value == null || value.trim().isEmpty) return null;
  final active = int.tryParse(value.trim());
  if (active == null || active < 0 || active > 10080) {
    return 'Bitte gültige ganze Minuten von 0 bis 10.080 eingeben.';
  }
  if (totalMinutes != null && active > totalMinutes) {
    return 'Die aktive Arbeitszeit darf die Gesamtzeit nicht überschreiten.';
  }
  return null;
}

const recipeCategoryLabels = {
  'meat': 'Fleisch',
  'fish': 'Fisch',
  'vegetarian': 'Vegetarisch',
  'vegan': 'Vegan',
  'starter': 'Vorspeisen',
  'main': 'Hauptgerichte',
  'soup': 'Suppen',
  'salad': 'Salate',
  'dessert': 'Desserts',
  'breakfast': 'Frühstück',
  'snack': 'Snacks',
  'stew': 'Eintöpfe',
  'casserole': 'Aufläufe',
  'baking': 'Backen',
  'pasta': 'Pasta',
  'rice': 'Reisgerichte',
  'potato': 'Kartoffelgerichte',
  'bread': 'Brot & Brötchen',
  'cake': 'Kuchen & Gebäck',
  'grilling': 'Grillen',
  'sauce': 'Soßen & Dips',
};

class Recipe {
  const Recipe({
    required this.id,
    required this.name,
    required this.minutes,
    required this.servings,
    required this.ingredients,
    required this.steps,
    this.imageUrl,
    this.verifiedAllergens,
    this.verifiedDiets,
    this.categories = const {},
    this.sideDishIds,
    this.sideOptions,
    this.searchTerms = const [],
    this.favoriteCount = 0,
    this.primarySide,
    this.dishType,
    this.mainIngredient,
    this.activeMinutes,
    this.preparationMethod,
    this.flavors = const {},
    this.costClass,
    this.caloriesPerServing,
    this.proteinPerServing,
    this.carbsPerServing,
    this.fatPerServing,
    this.nutritionIsEstimated = true,
    this.adaptationRules = const [],
    this.householdVariants = const [],
    this.sourceRecipeId,
    this.mealTypes,
  });
  final String id;
  final String name;
  final String? imageUrl;
  final int minutes;
  final int servings;
  final List<IngredientAmount> ingredients;
  final List<String> steps;

  /// Null means the recipe has not been reviewed for planning restrictions.
  final Set<String>? verifiedAllergens;
  final Set<String>? verifiedDiets;
  final Set<String> categories;

  /// Null for fixed recipes, empty when all optional sides were removed.
  final List<String>? sideDishIds;
  final RecipeSideOptions? sideOptions;
  final List<String> searchTerms;
  final int favoriteCount;
  final String? primarySide,
      dishType,
      mainIngredient,
      preparationMethod,
      costClass;
  final int? activeMinutes;
  final double? caloriesPerServing,
      proteinPerServing,
      carbsPerServing,
      fatPerServing;
  final bool nutritionIsEstimated;
  final Set<String> flavors;
  final List<Map<String, dynamic>> adaptationRules;
  final List<HouseholdRecipeVariant> householdVariants;
  final String? sourceRecipeId;
  final Set<String>? mealTypes;

  Set<String> get originIds => householdVariants.isEmpty
      ? {sourceRecipeId ?? id}
      : {for (final v in householdVariants) ...v.recipe.originIds};

  /// Variant references describe that group's share of the aggregate recipe.
  Iterable<IngredientAmount> get instructionIngredients sync* {
    if (householdVariants.isEmpty) {
      yield* ingredients;
      return;
    }
    for (var n = 0; n < householdVariants.length; n++) {
      final v = householdVariants[n];
      for (final i in v.recipe.ingredients) {
        yield IngredientAmount(
          i.ingredientId,
          i.name,
          i.quantity * v.portions / v.recipe.servings,
          i.unit,
          stepKey: 'group$n:${i.referenceKey}',
        );
      }
    }
  }
}

/// The current product plans dinners. Keep breakfast recipes in the catalog
/// for administration and future meal slots, but omit them from dinner discovery.
bool isDinnerRecipe(Recipe recipe) {
  if (recipe.householdVariants.any((v) => !isDinnerRecipe(v.recipe))) {
    return false;
  }
  if (recipe.mealTypes != null) return recipe.mealTypes!.contains('dinner');
  if (recipe.categories.any(const {'dessert', 'cake'}.contains)) return false;
  if (recipe.categories.contains('breakfast')) return false;
  // Older/imported recipes can lack categories. Recognize explicit breakfast
  // dish names, never ingredient names (oats can also be used in dinner dishes).
  return !RegExp(
    r'\b(porridge|proddige|haferbrei|oatmeal|overnight[ -]+oats|müsli|muesli|granola|brownies?|tiramisu|crumble)\b|(?:pancakes?|pfannkuchen).*\b(beeren|banane|suess|süß|schoko)',
    caseSensitive: false,
  ).hasMatch(recipe.name);
}

abstract interface class RecipeRepository {
  FutureOr<List<Recipe>> getAll();
}

class HouseholdRecipeVariant {
  const HouseholdRecipeVariant({
    required this.recipe,
    required this.portions,
    required this.dinerNames,
    required this.dinerIds,
    this.note = '',
  });
  final Recipe recipe;
  final int portions;
  final List<String> dinerNames, dinerIds;
  final String note;
}

Map<String, dynamic> recipeSnapshot(Recipe recipe) => {
  if (recipe.mealTypes != null)
    'meal_types': recipe.mealTypes!.toList()..sort(),
  if (recipe.adaptationRules.isNotEmpty)
    'adaptation_rules': recipe.adaptationRules,
  if (recipe.sourceRecipeId != null) 'source_recipe_id': recipe.sourceRecipeId,
  if (recipe.householdVariants.isNotEmpty)
    'household_variants': [
      for (final v in recipe.householdVariants)
        {
          'recipe': recipeSnapshot(v.recipe),
          'portions': v.portions,
          'diner_names': v.dinerNames,
          'diner_ids': v.dinerIds,
          'note': v.note,
        },
    ],
  'calories_kcal_per_serving': recipe.caloriesPerServing,
  'protein_g_per_serving': recipe.proteinPerServing,
  'carbs_g_per_serving': recipe.carbsPerServing,
  'fat_g_per_serving': recipe.fatPerServing,
  'nutrition_is_estimated': recipe.nutritionIsEstimated,
  'primary_side': recipe.primarySide,
  'dish_type': recipe.dishType,
  'main_ingredient': recipe.mainIngredient,
  'active_minutes': recipe.activeMinutes,
  'preparation_method': recipe.preparationMethod,
  'flavors': recipe.flavors.toList(),
  'cost_class': recipe.costClass,
  'id': recipe.id,
  'name': recipe.name,
  'minutes': recipe.minutes,
  'servings': recipe.servings,
  'steps': recipe.steps,
  'image_url': recipe.imageUrl,
  'verified_allergens': recipe.verifiedAllergens?.toList(),
  'verified_diets': recipe.verifiedDiets?.toList(),
  'categories': recipe.categories.toList(),
  if (recipe.sideDishIds != null) 'side_dish_ids': recipe.sideDishIds,
  if (recipe.sideOptions != null) 'side_options': recipe.sideOptions!.toJson(),
  if (recipe.searchTerms.isNotEmpty) 'search_terms': recipe.searchTerms,
  if (recipe.favoriteCount > 0) 'favorite_count': recipe.favoriteCount,
  'ingredients': [
    for (final item in recipe.ingredients)
      {
        'ingredient_id': item.ingredientId,
        'name': item.name,
        'quantity': item.quantity,
        'unit': item.unit,
        'step_key': item.stepKey,
      },
  ],
};
Recipe recipeFromSnapshot(Map<String, dynamic> data) => Recipe(
  mealTypes: (data['meal_types'] as List?)?.cast<String>().toSet(),
  adaptationRules: (data['adaptation_rules'] as List? ?? [])
      .map((r) => Map<String, dynamic>.from(r as Map))
      .toList(),
  sourceRecipeId: data['source_recipe_id'] as String?,
  householdVariants: (data['household_variants'] as List? ?? []).map((value) {
    final v = value as Map;
    final child = Map<String, dynamic>.from(v['recipe'] as Map);
    if ((child['household_variants'] as List? ?? []).isNotEmpty ||
        v['portions'] is! int ||
        (v['portions'] as int) <= 0 ||
        (v['diner_ids'] as List).isEmpty ||
        (v['diner_ids'] as List).length != (v['diner_names'] as List).length) {
      throw const FormatException('Ungültige Haushaltsvariante');
    }
    return HouseholdRecipeVariant(
      recipe: recipeFromSnapshot(child),
      portions: (v['portions'] as num).toInt(),
      dinerNames: (v['diner_names'] as List).cast<String>(),
      dinerIds: (v['diner_ids'] as List).cast<String>(),
      note: v['note'] as String? ?? '',
    );
  }).toList(),
  caloriesPerServing: (data['calories_kcal_per_serving'] as num?)?.toDouble(),
  proteinPerServing: (data['protein_g_per_serving'] as num?)?.toDouble(),
  carbsPerServing: (data['carbs_g_per_serving'] as num?)?.toDouble(),
  fatPerServing: (data['fat_g_per_serving'] as num?)?.toDouble(),
  nutritionIsEstimated: data['nutrition_is_estimated'] != false,
  primarySide: data['primary_side'] as String?,
  dishType: data['dish_type'] as String?,
  mainIngredient: data['main_ingredient'] as String?,
  activeMinutes: data['active_minutes'] as int?,
  preparationMethod: data['preparation_method'] as String?,
  flavors: (data['flavors'] as List?)?.cast<String>().toSet() ?? {},
  costClass: data['cost_class'] as String?,
  id: data['id'] as String,
  name: data['name'] as String,
  minutes: data['minutes'] as int,
  servings: data['servings'] as int,
  steps: List<String>.from(data['steps'] as List),
  imageUrl: data['image_url'] as String?,
  verifiedAllergens: (data['verified_allergens'] as List?)
      ?.cast<String>()
      .toSet(),
  verifiedDiets: (data['verified_diets'] as List?)?.cast<String>().toSet(),
  categories: (data['categories'] as List?)?.cast<String>().toSet() ?? {},
  sideDishIds: (data['side_dish_ids'] as List?)?.cast<String>(),
  sideOptions: data['side_options'] == null
      ? null
      : RecipeSideOptions.fromJson(data['side_options'] as Map),
  searchTerms: (data['search_terms'] as List?)?.cast<String>() ?? const [],
  favoriteCount: (data['favorite_count'] as num?)?.toInt() ?? 0,
  ingredients: (data['ingredients'] as List)
      .map(
        (item) => IngredientAmount(
          item['ingredient_id'] as String,
          item['name'] as String,
          (item['quantity'] as num).toDouble(),
          item['unit'] as String,
          stepKey: item['step_key'] as String?,
        ),
      )
      .toList(),
);

/// Unknown or free-form restrictions never imply a reviewed match.
bool matchesVerifiedRestrictions(
  Recipe recipe,
  String diet,
  Set<String> exclusions,
) {
  if (diet != 'Ohne Einschränkung' &&
      !(recipe.verifiedDiets?.contains(diet) ?? false)) {
    return false;
  }
  if (exclusions.isEmpty) return true;
  return planningAllergens.toSet().containsAll(exclusions) &&
      recipe.verifiedAllergens != null &&
      recipe.verifiedAllergens!.intersection(exclusions).isEmpty;
}

String ingredientToken(String key) => '{{ingredient:$key}}';
String ingredientText(IngredientAmount item, double factor) =>
    '${(item.quantity * factor).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',')} ${item.unit} ${item.name}';
String renderRecipeStep(Recipe recipe, String step, {int? portions}) => step
    .replaceAllMapped(RegExp(r'\{\{group_portions:(\d+)\}\}'), (m) {
      final n = int.parse(m[1]!);
      if (n >= recipe.householdVariants.length) return '[Gruppe fehlt]';
      final value =
          recipe.householdVariants[n].portions *
          (portions ?? recipe.servings) /
          recipe.servings;
      return value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'\.?0+$'), '')
          .replaceAll('.', ',');
    })
    .replaceAllMapped(RegExp(r'\{\{ingredient:([^}]+)\}\}'), (match) {
      for (final item in recipe.instructionIngredients) {
        if (item.referenceKey == match[1]) {
          return ingredientText(
            item,
            (portions ?? recipe.servings) / recipe.servings,
          );
        }
      }
      return '[Zutat entfernt]';
    });
List<String> renderedRecipeSteps(Recipe recipe, {int? portions}) => recipe.steps
    .map((s) => renderRecipeStep(recipe, s, portions: portions))
    .toList();
