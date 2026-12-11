import 'dart:convert';
import 'dart:io';

import 'package:kochmaster/core/quantities.dart';
import 'package:kochmaster/features/meal_planning/domain/cooking_step_context.dart';
import 'package:kochmaster/features/recipes/data/supabase_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/recipes/domain/recipe_quality.dart';

void main(List<String> args) {
  final source = args.isEmpty ? 'build/recipe-audit-source.json' : args.first;
  final rows = jsonDecode(File(source).readAsStringSync()) as List;
  final counts = <String, int>{};
  final entries = <Map<String, dynamic>>[];
  for (final row in rows) {
    final recipe = recipeFromRow(Map<String, dynamic>.from(row as Map));
    final report = inspectRecipeQuality(recipe, includeFeatureHints: true);
    final fields = <String, bool>{
      'structurally_valid': !report.hasBlockingIssues,
      'categories': recipe.categories.isNotEmpty,
      'image': recipe.imageUrl?.trim().isNotEmpty == true,
      'primary_side': recipe.primarySide?.trim().isNotEmpty == true,
      'dish_type': recipe.dishType?.trim().isNotEmpty == true,
      'main_ingredient': recipe.mainIngredient?.trim().isNotEmpty == true,
      'active_minutes': recipe.activeMinutes != null,
      'preparation_method': recipe.preparationMethod?.trim().isNotEmpty == true,
      'flavors': recipe.flavors.isNotEmpty,
      'cost_class': !report.issues.any((i) => i.code == 'cost_class_missing'),
      'reviewed_allergens': recipe.verifiedAllergens != null,
      'reviewed_diets': recipe.verifiedDiets != null,
      'nutrition': [
        recipe.caloriesPerServing,
        recipe.proteinPerServing,
        recipe.carbsPerServing,
        recipe.fatPerServing,
      ].every((value) => value != null && value.isFinite && value >= 0),
      'stock_comparable':
          recipe.ingredients.isNotEmpty &&
          recipe.ingredients.every(
            (i) => normalizeQuantity(i.quantity, i.unit) != null,
          ),
      'step_links': recipe.steps.any((s) => s.contains('{{ingredient:')),
      'timer_suggestions': recipe.steps.any(
        (s) => suggestedCookingSeconds(s) != null,
      ),
    };
    for (final field in fields.entries) {
      counts[field.key] = (counts[field.key] ?? 0) + (field.value ? 1 : 0);
    }
    entries.add({
      'id': recipe.id,
      'name': recipe.name,
      'dinner': isDinnerRecipe(recipe),
      'fields': fields,
      'issues': [
        for (final issue in report.issues)
          {
            'code': issue.code,
            'blocking': issue.blocking,
            'message': issue.message,
          },
      ],
    });
  }
  final result = {
    'checked_at_utc': DateTime.now().toUtc().toIso8601String(),
    'source': source,
    'recipes': rows.length,
    'coverage': counts,
    'details': entries,
  };
  final output = args.length > 1
      ? args[1]
      : 'build/recipe-parameter-audit.json';
  File(output)
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(result));
  stdout.writeln(
    const JsonEncoder.withIndent('  ').convert({
      'recipes': rows.length,
      'coverage': counts,
      'blocking': entries
          .where(
            (r) => (r['issues'] as List).any(
              (i) => (i as Map)['blocking'] == true,
            ),
          )
          .map((r) => {'id': r['id'], 'name': r['name'], 'issues': r['issues']})
          .toList(),
      'report': output,
    }),
  );
}
