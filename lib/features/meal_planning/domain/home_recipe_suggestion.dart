import '../../recipes/domain/recipe.dart';
import 'pantry_recipe_matcher.dart';

class HomeRecipeSuggestion {
  const HomeRecipeSuggestion(this.match, this.urgentIngredients);

  final PantryRecipeMatch match;
  final List<String> urgentIngredients;
}

HomeRecipeSuggestion? homeRecipeSuggestion({
  required List<Recipe> recipes,
  required List<Map<String, dynamic>> pantry,
  required int portions,
  required DateTime today,
}) => homeRecipeSuggestions(
  recipes: recipes,
  pantry: pantry,
  portions: portions,
  today: today,
).firstOrNull;

/// Rank already eligible recipes by usable stock, prioritizing food due soon.
/// Expired or invalid dated stock never contributes to a recommendation.
List<HomeRecipeSuggestion> homeRecipeSuggestions({
  required List<Recipe> recipes,
  required List<Map<String, dynamic>> pantry,
  required int portions,
  required DateTime today,
}) {
  final matches = const PantryRecipeMatcher().match(
    recipes: recipes,
    pantry: pantry,
    portions: portions,
    today: today,
  );
  final ranked = [
    for (final match in matches)
      if (match.availableCount > 0)
        (
          suggestion: HomeRecipeSuggestion(match, match.dueSoon.keys.toList()),
          days: match.firstDue,
        ),
  ];
  ranked.sort((a, b) {
    final due = a.days.compareTo(b.days);
    if (due != 0) return due;
    final urgent = b.suggestion.urgentIngredients.length.compareTo(
      a.suggestion.urgentIngredients.length,
    );
    if (urgent != 0) return urgent;
    final coverage = b.suggestion.match.percentage.compareTo(
      a.suggestion.match.percentage,
    );
    if (coverage != 0) return coverage;
    final missing = a.suggestion.match.missingCount.compareTo(
      b.suggestion.match.missingCount,
    );
    if (missing != 0) return missing;
    final time = a.suggestion.match.recipe.minutes.compareTo(
      b.suggestion.match.recipe.minutes,
    );
    return time != 0
        ? time
        : a.suggestion.match.recipe.name.compareTo(
            b.suggestion.match.recipe.name,
          );
  });
  return [for (final entry in ranked) entry.suggestion];
}

class PersonalRecipeRecommendation {
  const PersonalRecipeRecommendation(this.recipe, this.reasons);
  final Recipe recipe;
  final List<String> reasons;
}

/// Locally rank recipes that already passed all dietary and household filters.
/// Feedback never relaxes those filters or replaces the actual pantry amounts.
List<PersonalRecipeRecommendation> personalRecipeRecommendations({
  required List<Recipe> eligibleRecipes,
  required List<Map<String, dynamic>> pantry,
  required int portions,
  required DateTime today,
  required Map<String, int> ratings,
  required Set<String> favorites,
  Set<String> deferred = const {},
}) {
  final eligible = {
    for (final recipe in eligibleRecipes)
      if (!deferred.contains(recipe.id) && (ratings[recipe.id] ?? 3) > 2)
        recipe.id: recipe,
  }.values.toList();
  final affinity = <String, int>{};
  for (final recipe in eligible) {
    final weight = favorites.contains(recipe.id)
        ? 2
        : ((ratings[recipe.id] ?? 0) >= 4 ? 1 : 0);
    if (weight == 0) continue;
    for (final category in recipe.categories) {
      affinity[category] = (affinity[category] ?? 0) + weight;
    }
  }

  final matches = const PantryRecipeMatcher().match(
    recipes: eligible,
    pantry: pantry,
    portions: portions,
    today: today,
  );
  final ranked = <({PersonalRecipeRecommendation result, int score})>[];
  for (final match in matches) {
    final recipe = match.recipe;
    final preferred = recipe.categories.any((c) => (affinity[c] ?? 0) > 0);
    final favorite = favorites.contains(recipe.id);
    final rated = (ratings[recipe.id] ?? 0) >= 4;
    final fullCount = match.requiredCount - match.missingCount;
    final reasons = <String>[
      if (match.dueSoon.keys.isNotEmpty)
        'Bald verbrauchen: ${match.dueSoon.keys.take(2).join(', ')}',
      if (fullCount > 0) '$fullCount von ${match.requiredCount} Zutaten da',
      if (fullCount == 0 && match.partialCount > 0)
        match.partialCount == 1
            ? '1 Zutat teilweise vorrätig'
            : '${match.partialCount} Zutaten teilweise vorrätig',
      if (favorite)
        'Dein Favorit'
      else if (rated)
        'Von dir gut bewertet'
      else if (preferred)
        'Ähnlich wie Gerichte, die dir gefallen',
    ];
    if (reasons.isEmpty) continue;
    final coverage = match.requiredCount == 0
        ? 0
        : ((fullCount * 75 + match.partialCount * 25) / match.requiredCount)
              .round();
    ranked.add((
      result: PersonalRecipeRecommendation(recipe, List.unmodifiable(reasons)),
      score:
          coverage +
          (match.dueSoon.isNotEmpty ? 45 : 0) +
          (favorite
              ? 25
              : rated
              ? 20
              : preferred
              ? 12
              : 0),
    ));
  }
  ranked.sort((a, b) {
    final score = b.score.compareTo(a.score);
    if (score != 0) return score;
    final time = a.result.recipe.minutes.compareTo(b.result.recipe.minutes);
    return time != 0 ? time : a.result.recipe.id.compareTo(b.result.recipe.id);
  });
  return ranked.map((entry) => entry.result).toList(growable: false);
}
