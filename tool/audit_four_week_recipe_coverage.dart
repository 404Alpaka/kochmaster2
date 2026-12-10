import 'dart:convert';
import 'dart:io';

import 'package:kochmaster/features/meal_planning/domain/weekly_planner.dart';
import 'package:kochmaster/features/recipes/data/supabase_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/recipes/domain/recipe_quality.dart';

String recipeNameKey(Recipe recipe) =>
    recipe.name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Reads a public catalog snapshot; never changes recipes or saved plans.
void main(List<String> args) {
  final source = args.isEmpty ? 'build/recipe-audit-source.json' : args[0];
  final output = args.length < 2
      ? 'build/four-week-recipe-coverage.json'
      : args[1];
  final rows = jsonDecode(
    File(source).readAsStringSync().replaceFirst('\uFEFF', ''),
  ) as List;
  final catalog = rows
      .map((row) => recipeFromRow(Map<String, dynamic>.from(row as Map)))
      .toList();
  const planner = WeeklyPlanner();
  final firstMonday = DateTime(2026, 12, 14);
  const timeLimits = [15, 30, 45, 60, 0];
  final profiles = <Map<String, dynamic>>[];
  for (final diet in ['Ohne Einschränkung', ...planningDiets]) {
    for (final minutes in timeLimits) {
      for (var mask = 0; mask < 1 << planningAllergens.length; mask++) {
        final exclusions = {
          for (var i = 0; i < planningAllergens.length; i++)
            if (mask & (1 << i) != 0) planningAllergens[i],
        };
        final profile = PlannerProfile(diet: diet, exclusions: exclusions);
        final eligible = catalog
            .where(
              (r) => planner.eligible(
                r,
                PlannerDay(firstMonday, maxMinutes: minutes),
                profile,
                const [],
              ),
            )
            .toList();
        final uniqueIds = eligible.map((r) => r.id).toSet();
        final uniqueNames = eligible.map(recipeNameKey).toSet();
        profiles.add({
          'diet': diet,
          'max_minutes': minutes,
          'exclusions': exclusions.toList(),
          'eligible_recipe_records': uniqueIds.length,
          'eligible_recipes': uniqueNames.length,
          'four_weeks_daily': uniqueNames.length >= 28,
          'missing_for_28': (28 - uniqueNames.length).clamp(0, 28),
          'max_days_per_week_for_four_weeks': (uniqueNames.length ~/ 4).clamp(
            0,
            7,
          ),
          'eligible_recipe_ids': uniqueIds.toList()..sort(),
        });
      }
    }
  }

  final baseline = profiles.where((p) => (p['exclusions'] as List).isEmpty);
  final minima = <Map<String, dynamic>>[];
  for (final base in baseline) {
    final matching =
        profiles
            .where(
              (p) =>
                  p['diet'] == base['diet'] &&
                  p['max_minutes'] == base['max_minutes'],
            )
            .toList()
          ..sort((a, b) {
            final count = (a['eligible_recipes'] as int).compareTo(
              b['eligible_recipes'] as int,
            );
            return count != 0
                ? count
                : (b['exclusions'] as List).length.compareTo(
                    (a['exclusions'] as List).length,
                  );
          });
    minima.add({
      'diet': base['diet'],
      'max_minutes': base['max_minutes'],
      'without_exclusions': base['eligible_recipes'],
      'minimum_with_exclusions': matching.first['eligible_recipes'],
      'worst_exclusions': matching.first['exclusions'],
      'passing_combinations': matching
          .where((p) => p['four_weeks_daily'] == true)
          .length,
      'total_combinations': matching.length,
    });
  }
  final simulations = <Map<String, dynamic>>[];
  final cases = [
    ...baseline,
    ...profiles.where(
      (p) =>
          p['max_minutes'] == 0 &&
          (p['exclusions'] as List).length == planningAllergens.length,
    ),
  ];
  for (final entry in cases) {
    final history = <PlanningOccurrence>[];
    final selected = <String>{};
    final selectedNames = <String>{};
    final weekly = <Map<String, dynamic>>[];
    final diet = entry['diet'] as String;
    final minutes = entry['max_minutes'] as int;
    final exclusions = (entry['exclusions'] as List).cast<String>().toSet();
    var restrictionsRespected = true;
    var repeatFound = false;
    var sameNameRepeated = false;
    for (var week = 0; week < 4; week++) {
      final days = {
        for (var day = 0; day < 7; day++)
          day: PlannerDay(
            firstMonday.add(Duration(days: week * 7 + day)),
            maxMinutes: minutes,
          ),
      };
      final profile = PlannerProfile(diet: diet, exclusions: exclusions);
      final result = planner.generate(
        catalog: catalog,
        days: days,
        profile: profile,
        history: history,
        seed: 42 + week,
      );
      for (final meal in result.recipes.entries) {
        restrictionsRespected &= planner.eligible(
          meal.value,
          days[meal.key]!,
          profile,
          history,
        );
        if (!selected.add(meal.value.id)) {
          repeatFound = true;
        }
        if (!selectedNames.add(recipeNameKey(meal.value))) {
          sameNameRepeated = true;
        }
      }
      for (final meal in result.recipes.entries) {
        history.add(PlanningOccurrence(meal.value.id, days[meal.key]!.date));
      }
      weekly.add({
        'week': week + 1,
        'filled_days': result.recipes.length,
        'meals': [
          for (final meal in result.recipes.entries)
            {'day': meal.key, 'id': meal.value.id, 'name': meal.value.name},
        ],
        'warnings': result.warnings,
      });
    }
    simulations.add({
      'diet': diet,
      'max_minutes': minutes,
      'exclusions': exclusions.toList(),
      'unique_recipes_planned': selected.length,
      'unique_recipe_names_planned': selectedNames.length,
      'all_days_filled': weekly.every((w) => w['filled_days'] == 7),
      'restrictions_respected': restrictionsRespected,
      'repeat_found': repeatFound,
      'same_name_repeated': sameNameRepeated,
      'weeks': weekly,
    });
    stdout.writeln(
      jsonEncode({
        'diet': diet,
        'max_minutes': minutes,
        'exclusions': exclusions.toList(),
        'planned': selected.length,
        'distinct_names': selectedNames.length,
        'weekly_counts': weekly.map((w) => w['filled_days']).toList(),
      }),
    );
  }
  final names = <String, List<Recipe>>{};
  for (final recipe in catalog) {
    names.putIfAbsent(recipeNameKey(recipe), () => []).add(recipe);
  }
  final result = {
    'checked_at_utc': DateTime.now().toUtc().toIso8601String(),
    'source': source,
    'published_recipes': catalog.length,
    'dinners': catalog.where(isDinnerRecipe).length,
    'distinct_dinner_names': catalog
        .where(isDinnerRecipe)
        .map(recipeNameKey)
        .toSet()
        .length,
    'weeks': 4,
    'days_per_week': 7,
    'required_distinct_recipes': 28,
    'simulation_start': firstMonday.toIso8601String().substring(0, 10),
    'profile_count': profiles.length,
    'passing_profiles': profiles
        .where((p) => p['four_weeks_daily'] == true)
        .length,
    'failing_profiles': profiles
        .where((p) => p['four_weeks_daily'] == false)
        .length,
    'blocking_recipes': [
      for (final r in catalog)
        if (inspectRecipeQuality(r).hasBlockingIssues)
          {'id': r.id, 'name': r.name},
    ],
    'duplicate_names': [
      for (final entry in names.entries)
        if (entry.value.length > 1)
          {'name': entry.key, 'ids': entry.value.map((r) => r.id).toList()},
    ],
    'summary': minima,
    'profiles': profiles,
    'simulations': simulations,
    'scope': {
      'distinctness': 'Same normalized recipe name counts once, including variants with different IDs.',
      'time_limits': timeLimits,
      'diets': ['Ohne Einschränkung', ...planningDiets],
      'allergens': planningAllergens,
      'allow_repeats': false,
      'existing_history':
          'Empty at start; every simulated week becomes history.',
      'personal_hidden_recipes_and_dislikes':
          'Not included; arbitrary preferences can reduce coverage.',
      'budget': 'No price guarantee; live prices and individual portion counts not evaluated.',
      'custom_exclusions':
          'Unsupported by matchesVerifiedRestrictions; never assumed safe.',
      'verification': 'Uses stored reviewed flags and planner validation, not a new ingredient or allergen review.',
    },
  };
  File(output)
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(result));
  stdout.writeln(
    jsonEncode({
      'profiles': profiles.length,
      'passing': result['passing_profiles'],
      'failing': result['failing_profiles'],
      'summary': minima,
      'report': output,
    }),
  );
  if (simulations.any(
    (s) => s['restrictions_respected'] != true || s['repeat_found'] != false,
  )) {
    exitCode = 2;
  }
}
