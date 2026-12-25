import '../../../core/quantities.dart';
import '../../recipes/domain/ingredient_amounts.dart';
import '../../recipes/domain/ingredient_substitutions.dart';
import '../../recipes/domain/recipe.dart';
import 'meal_plan.dart';
import '../../shopping/domain/ingredient_dictionary.dart';
import 'receipt_packs.dart';

typedef IngredientKey = (String, String);

IngredientKey _itemKey(IngredientAmount item, String unit) =>
    (stockIngredientKey(item.ingredientId, item.name), unit);

// Match explicit culinary measures only within the same unit, without
// converting spoons to ml or inferring the contents of packages or bunches.
(double, String)? _stockQuantity(double quantity, String unit) {
  final normalized = normalizeQuantity(quantity, unit);
  if (normalized != null) return normalized;
  if (!quantity.isFinite || quantity <= 0) return null;
  final measure = switch (unit.trim().toLowerCase()) {
    'el' => 'EL',
    'tl' => 'TL',
    'prise' || 'prisen' => 'Prise',
    'messerspitze' || 'messerspitzen' => 'Messerspitze',
    _ => null,
  };
  return measure == null ? null : (quantity, measure);
}

class MealAlternative {
  const MealAlternative(
    this.recipe,
    this.substitutions,
    this.reusedIngredients,
  );
  final Recipe recipe;
  final List<IngredientSubstitution> substitutions;
  final int reusedIngredients;

  PlannedMeal replace(PlannedMeal previous) => PlannedMeal(
    recipe,
    previous.servings,
    eatLeftoversNextDay: previous.eatLeftoversNextDay,
    shoppingSnapshot: List.unmodifiable(previous.shoppingIngredients),
  );
}

/// Actual, unreserved stock. The caller supplies only purchases that have not
/// been transferred to the pantry, so checked rows cannot double-count stock.
class MealStock {
  MealStock._(this.amounts, this.ingredients);
  final Map<IngredientKey, double> amounts;
  final List<IngredientAmount> ingredients;

  factory MealStock({
    required List<Map<String, dynamic>> pantry,
    required Iterable<IngredientAmount> purchases,
    required Iterable<IngredientAmount> reserved,
    required DateTime date,
    Iterable<IngredientAmount> knownIngredients = const [],
    Iterable<IngredientAmount> consumedPurchases = const [],
  }) {
    final amounts = <IngredientKey, double>{};
    final known = [...knownIngredients, ...purchases];
    final names = <String, Set<String>>{};
    for (final item in known) {
      names
          .putIfAbsent(substitutionName(item.name), () => {})
          .add(item.ingredientId);
    }
    void add(IngredientAmount item) {
      final parsed = _stockQuantity(item.quantity, item.unit);
      if (parsed == null) return;
      final key = _itemKey(item, parsed.$2);
      amounts[key] = (amounts[key] ?? 0) + parsed.$1;
      known.add(item);
    }

    for (final item in purchases) {
      add(item);
    }
    // The pantry is already reduced after cooking. Only unchecked-in purchases
    // still need consumed recipe quantities removed from the historical basket.
    void subtract(Iterable<IngredientAmount> items) {
      for (final item in mergeIngredientAmounts(items)) {
        final parsed = _stockQuantity(item.quantity, item.unit);
        if (parsed == null) continue;
        final key = _itemKey(item, parsed.$2);
        amounts[key] = ((amounts[key] ?? 0) - parsed.$1)
            .clamp(0, double.infinity)
            .toDouble();
      }
    }

    subtract(consumedPurchases);
    final day = DateTime(date.year, date.month, date.day);
    for (final item in pantry) {
      final rawExpiry = item['expires'];
      if (rawExpiry != null) {
        final expiry = DateTime.tryParse(rawExpiry as String);
        if (expiry == null ||
            DateTime(expiry.year, expiry.month, expiry.day).isBefore(day)) {
          continue;
        }
      }
      if (item['unlinked'] == true) continue;
      final parsed = stockQuantity(item);
      final name = item['name'] as String? ?? '';
      final candidates = names[substitutionName(name)];
      final id =
          item['ingredientId'] as String? ??
          (candidates?.length == 1
              ? candidates!.single
              : candidates == null
              ? 'substitute:${substitutionName(name)}'
              : null);
      if (parsed == null || id == null) continue;
      add(IngredientAmount(id, name, parsed.$1, parsed.$2));
    }
    subtract(reserved);
    return MealStock._(amounts, known);
  }

  double available(IngredientAmount item) {
    final value = _stockQuantity(item.quantity, item.unit);
    return value == null ? 0 : amounts[_itemKey(item, value.$2)] ?? 0;
  }

  bool covers(IngredientAmount item) {
    final needed = _stockQuantity(item.quantity, item.unit);
    return needed != null && available(item) + 1e-6 >= needed.$1;
  }
}

class MealAlternatives {
  const MealAlternatives();

  List<MealAlternative> suggest({
    required PlannedMeal current,
    required Iterable<Recipe> recipes,
    required MealStock stock,
    required bool Function(Recipe) allows,
  }) {
    final results = <MealAlternative>[];
    final currentIds = current.recipe.ingredients
        .map((i) => i.ingredientId)
        .toSet();
    const substitutions = IngredientSubstitutions();
    for (final candidate in recipes) {
      if (candidate.id == current.recipe.id ||
          candidate.ingredients.isEmpty ||
          candidate.servings <= 0 ||
          !allows(candidate)) {
        continue;
      }
      var adjusted = candidate;
      final remaining = Map<IngredientKey, double>.from(stock.amounts);
      final missing = <IngredientAmount>[];
      final changes = <IngredientSubstitution>[];
      bool take(IngredientAmount item) {
        final normalized = _stockQuantity(item.quantity, item.unit);
        if (normalized == null) return false;
        final key = _itemKey(item, normalized.$2);
        if ((remaining[key] ?? 0) + 1e-6 < normalized.$1) return false;
        remaining[key] = ((remaining[key] ?? 0) - normalized.$1)
            .clamp(0, double.infinity)
            .toDouble();
        return true;
      }

      // Direct demands have priority; one stock lot is allocated only once.
      final needed = mergeIngredientAmounts(
        PlannedMeal(candidate, current.servings).cookingIngredients,
      );
      for (final item in needed) {
        if (!take(item)) missing.add(item);
      }
      var complete = true;
      for (final item in missing) {
        final options = substitutions.suggestions(
          recipe: candidate,
          ingredient: item,
          knownIngredients: stock.ingredients,
        );
        IngredientSubstitution? chosen;
        for (final option in options) {
          if (!allows(
            substitutions.applyAll(candidate, [...changes, option]),
          )) {
            continue;
          }
          if (take(option.replacement)) {
            chosen = option;
            break;
          }
        }
        if (chosen == null) {
          complete = false;
          break;
        }
        changes.add(chosen);
        adjusted = substitutions.applyAll(candidate, changes);
      }
      if (!complete) continue;
      results.add(
        MealAlternative(
          adjusted,
          changes,
          adjusted.ingredients
              .where((i) => currentIds.contains(i.ingredientId))
              .length,
        ),
      );
    }
    results.sort((a, b) {
      var order = a.substitutions.length.compareTo(b.substitutions.length);
      if (order == 0) {
        order = b.reusedIngredients.compareTo(a.reusedIngredients);
      }
      if (order == 0) order = a.recipe.minutes.compareTo(b.recipe.minutes);
      return order == 0 ? a.recipe.name.compareTo(b.recipe.name) : order;
    });
    return results;
  }
}
