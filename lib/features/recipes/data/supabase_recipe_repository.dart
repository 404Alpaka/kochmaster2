import 'package:supabase/supabase.dart';

import '../domain/recipe.dart';

class SupabaseRecipeRepository implements RecipeRepository {
  SupabaseRecipeRepository(this.client);
  final SupabaseClient client;

  @override
  Future<List<Recipe>> getAll() async {
    final rowsFuture = _loadAllRows();
    final counts = <String, int>{};
    final popularityFuture = client
        .rpc('recipe_popularity')
        .timeout(const Duration(seconds: 2));
    final results = await Future.wait<dynamic>([
      rowsFuture,
      popularityFuture
          .then((values) {
            for (final value in values as List) {
              counts[value['recipe_id'] as String] =
                  (value['favorite_count'] as num).toInt();
            }
          })
          .catchError((Object _) {}),
    ]);
    final rows = results.first as List;
    return rows
        .map((row) => recipeFromRow(row, favoriteCount: counts[row['id']] ?? 0))
        .toList();
  }

  Future<List<Map<String, dynamic>>> _loadAllRows() async {
    const mainDish = '*,recipe_ingredients(*,ingredients(name))';
    try {
      return await _loadPages(
        '$mainDish,recipe_side_dishes(*,recipe_side_ingredients(*,ingredients(name)))',
      );
    } on PostgrestException catch (error) {
      // Older project schemas still have a complete standalone main dish.
      if (error.code != 'PGRST200' || !error.message.contains('recipe_side_')) {
        rethrow;
      }
      return _loadPages(mainDish);
    }
  }

  Future<List<Map<String, dynamic>>> _loadPages(String columns) async {
    const pageSize = 100;
    final rows = <Map<String, dynamic>>[];
    for (var offset = 0; ; offset += pageSize) {
      final page = await client
          .from('recipes')
          .select(columns)
          .eq('is_published', true)
          .isFilter('deleted_at', null)
          .order('name', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1)
          .timeout(const Duration(seconds: 15));
      rows.addAll(page);
      if (page.length < pageSize) return rows;
    }
  }
}

List<Map> _ordered(List rows) => rows.cast<Map>().toList()
  ..sort((a, b) {
    final order = (a['sort_order'] as int).compareTo(b['sort_order'] as int);
    if (order != 0) return order;
    return (a['id'] ?? a['ingredient_id']).toString().compareTo(
      (b['id'] ?? b['ingredient_id']).toString(),
    );
  });

Recipe recipeFromRow(Map<String, dynamic> row, {int favoriteCount = 0}) {
  final sideRows = _ordered(row['recipe_side_dishes'] as List? ?? const []);
  final base = Recipe(
    mealTypes: row.containsKey('meal_types')
        ? (row['meal_types'] as List? ?? []).cast<String>().toSet()
        : null,
    adaptationRules: (row['adaptation_rules'] as List? ?? [])
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList(),
    caloriesPerServing: (row['calories_kcal_per_serving'] as num?)?.toDouble(),
    proteinPerServing: (row['protein_g_per_serving'] as num?)?.toDouble(),
    carbsPerServing: (row['carbs_g_per_serving'] as num?)?.toDouble(),
    fatPerServing: (row['fat_g_per_serving'] as num?)?.toDouble(),
    nutritionIsEstimated: row['nutrition_is_estimated'] != false,
    primarySide: row['primary_side'] as String?,
    dishType: row['dish_type'] as String?,
    mainIngredient: row['main_ingredient'] as String?,
    activeMinutes: row['active_minutes'] as int?,
    preparationMethod: row['preparation_method'] as String?,
    flavors: (row['flavors'] as List?)?.cast<String>().toSet() ?? {},
    costClass: row['cost_class'] as String?,
    id: row['id'] as String,
    name: row['name'] as String,
    minutes: row['prep_minutes'] as int,
    servings: row['servings'] as int,
    steps: List<String>.from(row['steps'] as List),
    imageUrl: row['image_url'] as String?,
    verifiedAllergens: (row['verified_allergens'] as List?)
        ?.cast<String>()
        .toSet(),
    verifiedDiets: (row['verified_diets'] as List?)?.cast<String>().toSet(),
    categories: {
      ...?(row['categories'] as List?)?.cast<String>(),
      if (row.containsKey('recipe_side_dishes')) ?row['occasion'] as String?,
    },
    searchTerms: [
      ...?(row['search_terms'] as List?)?.cast<String>(),
      for (final side in sideRows) side['label'] as String,
    ],
    favoriteCount: favoriteCount,
    ingredients: (row['recipe_ingredients'] as List).map((value) {
      final item = value as Map<String, dynamic>;
      final ingredient = item['ingredients'] as Map<String, dynamic>;
      return IngredientAmount(
        item['ingredient_id'] as String,
        ingredient['name'] as String,
        (item['quantity'] as num).toDouble(),
        item['unit'] as String,
        stepKey: item['step_key'] as String?,
      );
    }).toList(),
  );
  if (sideRows.isEmpty) return base;
  final sides = <RecipeSide>[];
  for (final side in sideRows) {
    final items = _ordered(side['recipe_side_ingredients'] as List);
    if (items.isEmpty || items.any((i) => i['ingredients'] == null)) continue;
    sides.add(
      RecipeSide.fromJson({
        ...side,
        'ingredients': [
          for (final item in items)
            {...item, 'name': item['ingredients']['name']},
        ],
      }),
    );
  }
  if (sides.isEmpty) return base;
  return RecipeSideOptions(
    base,
    sides,
    hint: row['side_dish_hint'] as String?,
  ).compose();
}
