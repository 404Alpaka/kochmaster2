import '../../recipes/domain/recipe.dart';
import '../../../core/quantities.dart';
import 'pantry_recipe_matcher.dart';

class HomeRecipeSuggestion {
  const HomeRecipeSuggestion(this.match, this.urgentIngredients);

  final PantryRecipeMatch match;
  final List<String> urgentIngredients;
}

/// Rank already eligible recipes by usable stock, prioritizing food due soon.
/// Expired or invalid dated stock never contributes to a recommendation.
HomeRecipeSuggestion? homeRecipeSuggestion({
  required List<Recipe> recipes,
  required List<Map<String, dynamic>> pantry,
  required int portions,
  required DateTime today,
}) {
  final date = DateTime.utc(today.year, today.month, today.day);
  int? daysLeft(Map<String, dynamic> item) {
    final raw = item['expires'];
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw as String? ?? '');
    return parsed == null
        ? -1
        : DateTime.utc(
            parsed.year,
            parsed.month,
            parsed.day,
          ).difference(date).inDays;
  }

  final usable = pantry
      .where(
        (item) =>
            (daysLeft(item) ?? 0) >= 0 &&
            parseQuantity(item['amount'] as String?) != null,
      )
      .toList();
  final matches = const PantryRecipeMatcher()
      .match(recipes: recipes, pantry: usable, portions: portions)
      .where((match) => match.availableCount > 0);
  String nameKey(String value) => value
      .toLowerCase()
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue')
      .replaceAll('ß', 'ss')
      .replaceAll(RegExp(r'[^a-z0-9]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final ranked = <({HomeRecipeSuggestion suggestion, int days})>[];
  for (final match in matches) {
    final urgent = <String>{};
    var firstDue = 4;
    for (final item in usable) {
      final days = daysLeft(item);
      if (days == null || days > 3) continue;
      final used = match.matches.any(
        (ingredient) =>
            ingredient.state != PantryIngredientState.missing &&
            (item['ingredientId'] != null
                ? item['ingredientId'] == ingredient.ingredient.ingredientId
                : nameKey(item['name'] as String? ?? '') ==
                      nameKey(ingredient.ingredient.name)),
      );
      if (!used) continue;
      urgent.add(item['name'] as String? ?? '');
      if (days < firstDue) firstDue = days;
    }
    ranked.add((
      suggestion: HomeRecipeSuggestion(match, urgent.toList()),
      days: firstDue,
    ));
  }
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
  return ranked.isEmpty ? null : ranked.first.suggestion;
}
