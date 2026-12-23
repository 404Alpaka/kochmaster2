import '../../recipes/domain/recipe.dart';
import 'pantry_recipe_matcher.dart';
import 'recipe_preference_model.dart';
import 'receipt_history.dart';
import '../../shopping/domain/ingredient_dictionary.dart';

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
  return rankHomeMatches(matches);
}

List<HomeRecipeSuggestion> rankHomeMatches(List<PantryRecipeMatch> matches) {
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

/// Count distinct calendar days so duplicate receipt lines and reviews
/// cannot turn a single event into a habit.
Map<String, int> _recentDays(
  Iterable<(String?, String?)> events,
  DateTime today,
) {
  final end = DateTime.utc(today.year, today.month, today.day);
  final days = <String, Set<String>>{};
  for (final (id, day) in events) {
    if (id == null || id.isEmpty || day == null || day.length != 10) continue;
    final date = DateTime.tryParse('${day}T00:00:00Z');
    if (date == null || !date.toIso8601String().startsWith(day)) continue;
    final age = end.difference(date).inDays;
    if (age >= 0 && age < 90) days.putIfAbsent(id, () => {}).add(day);
  }
  return {
    for (final entry in days.entries)
      if (entry.value.length >= 2) entry.key: entry.value.length,
  };
}

class KitchenHabits {
  const KitchenHabits({
    this.waste = const {},
    this.tightBudget = false,
    this.repeatedOverrun = false,
  });
  final Set<String> waste;
  final bool tightBudget, repeatedOverrun;

  factory KitchenHabits.fromRecords({
    required DateTime today,
    required Map<String, String> ingredients,
    required Map<String, Map<String, dynamic>> reviews,
    required Map<String, double> manual,
    required Iterable<Map<String, dynamic>> receipts,
    required double budget,
  }) {
    final now = DateTime.utc(today.year, today.month, today.day);
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final dictionary = IngredientDictionary(ingredients);
    final waste = <String>{};
    final totals = <String, double>{};
    for (final row in receipts) {
      if (row case {'week': String week, 'amountCents': int amount}) {
        if (amount > 0) totals[week] = (totals[week] ?? 0) + amount / 100;
      }
    }
    var tight = false;
    var over = 0;
    for (var i = 0; i < 14; i++) {
      final week = monday
          .subtract(Duration(days: 7 * i))
          .toIso8601String()
          .substring(0, 10);
      final review = reviews[week];
      if (review?['noWaste'] != true && review?['waste'] is List) {
        for (final row in review!['waste'] as List) {
          if (row is! Map || row['name'] is! String) continue;
          final qty = double.tryParse(
            '${row['quantity']}'.replaceAll(',', '.'),
          );
          if (qty == null || !qty.isFinite || qty <= 0) continue;
          final date = DateTime.tryParse('${row['date'] ?? week}T00:00:00Z');
          if (date == null ||
              date.isAfter(now) ||
              now.difference(date).inDays >= 90) {
            continue;
          }
          final id = dictionary.resolve(row['name'] as String);
          if (id != null) waste.add(id);
        }
      }
      if (i > 4 || !budget.isFinite || budget <= 0) continue;
      // The weekly review and manual weekly total can describe the same
      // purchases. Prefer the confirmed review, then add receipts once.
      var extra = manual[week] ?? 0;
      if (review?['expensesComplete'] == true &&
          review?['expenses'] is List &&
          (review!['expenses'] as List).isNotEmpty) {
        extra = 0;
        for (final row in review['expenses'] as List) {
          if (row is! Map) continue;
          final value = double.tryParse(
            '${row['amount']}'.replaceAll(',', '.'),
          );
          if (value != null && value.isFinite && value > 0) extra += value;
        }
      }
      final spent = (totals[week] ?? 0) + extra;
      if (i == 0) {
        tight = spent >= budget * .8;
      } else if (spent > budget) {
        over++;
      }
    }
    return KitchenHabits(
      waste: waste,
      tightBudget: tight,
      repeatedOverrun: over >= 2,
    );
  }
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
  List<ReceiptPrice> purchases = const [],
  List<Map<String, dynamic>> cooked = const [],
  Map<String, int> rejections = const {},
  KitchenHabits habits = const KitchenHabits(),
}) {
  final purchaseDays = _recentDays(
    purchases.map((r) => (r.ingredient, r.day)),
    today,
  );
  final cookingDays = _recentDays([
    for (final row in cooked)
      if (row case {'recipeId': String id, 'date': String date}) (id, date),
  ], today);
  final candidates = {
    for (final recipe in eligibleRecipes)
      if (!deferred.contains(recipe.id)) recipe.id: recipe,
  }.values;
  final model = RecipePreferenceModel.fit(candidates, ratings, favorites);
  final eligible = candidates
      .where((recipe) => (ratings[recipe.id] ?? 3) > 2)
      .toList();
  final matches = const PantryRecipeMatcher().match(
    recipes: eligible,
    pantry: pantry,
    portions: portions,
    today: today,
  );
  final ranked = <({PersonalRecipeRecommendation result, int score})>[];
  for (final match in matches) {
    final recipe = match.recipe;
    final learned = model.adjustment(recipe);
    final favorite = favorites.contains(recipe.id);
    final rated = (ratings[recipe.id] ?? 0) >= 4;
    final fullCount = match.requiredCount - match.missingCount;
    final rejected = (rejections[recipe.id] ?? 0).clamp(0, 3);
    final times = rejected == 0 ? cookingDays[recipe.id] ?? 0 : 0;
    final familiar = <String, String>{
      if (rejected == 0)
        for (final i in recipe.ingredients)
          if (purchaseDays.containsKey(i.ingredientId)) i.ingredientId: i.name,
    };
    final rescue = {
      for (final m in match.matches)
        if (m.availableQuantity > 0 &&
            habits.waste.contains(m.ingredient.ingredientId))
          m.ingredient.name,
    };
    final saves =
        match.requiredCount > 0 &&
        match.immediatelyCookable &&
        (habits.tightBudget || habits.repeatedOverrun);
    final reasons = <String>[
      if (rescue.isNotEmpty)
        'Nutze ${rescue.take(2).join(', ')} aus dem Vorrat – früher im Wochenrückblick als weggeworfen erfasst',
      if (saves)
        habits.tightBudget
            ? 'Mindestens 80 % des Wochenbudgets ausgegeben · alle Zutaten da'
            : 'In mindestens zwei der letzten vier Wochen über dem heutigen Budget · alle Zutaten da',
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
      else if (learned >= 3)
        'Ähnlich wie Gerichte, die dir gefallen',
      if (times > 0) 'In den letzten 90 Tagen an $times Tagen gekocht',
      if (familiar.isNotEmpty)
        'Häufig gekauft: ${familiar.values.take(2).join(', ')}',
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
          (rescue.isEmpty ? 0 : 14) +
          (saves ? 18 : 0) +
          times.clamp(0, 4) * 3 +
          familiar.length.clamp(0, 2) * 4 -
          rejected * 10 +
          (match.dueSoon.isNotEmpty ? 45 : 0) +
          (favorite
              ? 25
              : rated
              ? 20
              : learned),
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
