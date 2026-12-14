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
