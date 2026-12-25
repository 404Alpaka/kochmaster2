import '../../recipes/domain/recipe.dart';
import '../../shopping/domain/everyday_shopping.dart';
import 'receipt_history.dart';
import '../../../core/quantities.dart';

/// Quantities are comparable only within the same dimension. No density or
/// package-size assumptions are made for cans, bunches or free-text units.
(double, String)? planningQuantity(double quantity, String unit) {
  return normalizeQuantity(quantity, unit);
}

class PlanningStock {
  const PlanningStock({
    required this.ingredientId,
    required this.quantity,
    required this.unit,
    this.expires,
  });
  final String ingredientId, unit;
  final double quantity;
  final DateTime? expires;
}

class PlanningResources {
  const PlanningResources({
    this.stock = const [],
    this.stockKeys = const {},
    this.bonRates = const {},
    this.packSizes = const {},
    this.costPerServing = const {},
    this.budget,
    this.costClass,
  });
  final List<PlanningStock> stock;
  final Map<String, String> stockKeys;
  final Map<(String, String), MarketRate> bonRates;
  final Map<String, double> packSizes;

  static Map<(String, String), MarketRate> latestRates(
    List<ReceiptPrice> rows,
  ) => {
    for (final group in receiptRates(rows))
      (group.ingredient, group.unit == 'kg' ? 'g' : 'ml'): group.rates.reduce(
        (a, b) => a.day.compareTo(b.day) >= 0 ? a : b,
      ),
  };

  /// Pool outstanding needs before rounding to packs. Unpriced quantities
  /// remain unknown, including units which cannot be normalized.
  ({int cents, bool complete}) bonQuote(
    Map<int, Recipe> meals,
    Map<int, (DateTime, int)> schedule,
  ) {
    final missing = <(String, String), double>{};
    var complete =
        meals.isNotEmpty && meals.values.every((r) => r.ingredients.isNotEmpty);
    pantryScores(
      meals,
      schedule,
      onMissing: (key, amount) {
        if (key == null) {
          complete = false;
          return;
        }
        missing[key] = (missing[key] ?? 0) + amount;
      },
    );
    var cents = 0;
    for (final entry in missing.entries) {
      final rate = bonRates[entry.key];
      if (rate == null) {
        complete = false;
        continue;
      }
      final amount = packagedShoppingQuantity(
        entry.value,
        packSizes['${entry.key.$1}|${entry.key.$2}'],
      );
      final cost = amount * rate.cents / 1000;
      if (!cost.isFinite || cost < 0.5) {
        complete = false;
        continue;
      }
      cents += cost.round();
    }
    return (cents: cents, complete: complete);
  }

  /// Explicit user estimates; never live product prices.
  final Map<String, double> costPerServing;
  final double? budget;

  /// Optional ordinal preference: low, medium or high.
  final String? costClass;

  bool get hasStock =>
      stock.any((s) => planningQuantity(s.quantity, s.unit) != null);
  bool get hasBudget =>
      (budget != null && budget!.isFinite && budget! > 0) ||
      costRank(costClass) != null;
  static int? costRank(String? value) => switch (value?.trim().toLowerCase()) {
    'low' || 'günstig' => 0,
    'medium' || 'mittel' => 1,
    'high' || 'hoch' => 2,
    _ => null,
  };

  double? estimatedCost(Recipe recipe, int servings) {
    if (recipe.householdVariants.isNotEmpty) {
      var total = 0.0;
      for (final v in recipe.householdVariants) {
        // Adapted ingredients have no reviewed price adjustment.
        if (v.recipe.sourceRecipeId != null) return null;
        final cost = estimatedCost(v.recipe, v.portions);
        if (cost == null) return null;
        total += cost;
      }
      return total * servings / recipe.servings;
    }
    if (recipe.sourceRecipeId != null) return null;
    final price = costPerServing[recipe.id];
    if (price == null || !price.isFinite || price < 0 || servings <= 0) {
      return null;
    }
    final total = price * servings;
    return total.isFinite ? total : null;
  }

  double budgetScore(Recipe recipe, int servings, int plannedServings) {
    final price = estimatedCost(recipe, servings);
    if (price != null &&
        budget != null &&
        budget!.isFinite &&
        budget! > 0 &&
        plannedServings > 0) {
      final allowance = budget! * servings / plannedServings;
      return price <= allowance
          ? 75 + 25 * (1 - price / allowance)
          : (75 - 75 * (price / allowance - 1)).clamp(0, 75);
    }
    final target = costRank(costClass), actual = costRank(recipe.costClass);
    if (target == null || actual == null) return 50;
    return actual <= target ? 85 : (85 - 35 * (actual - target)).toDouble();
  }

  /// First-expiring lots are allocated once, in meal-date order. This is a
  /// hypothetical allocation only; generating a proposal never changes stock.
  Map<int, double> pantryScores(
    Map<int, Recipe> meals,
    Map<int, (DateTime, int)> schedule, {
    void Function((String, String)?, double)? onMissing,
    void Function(int day, String ingredientId)? onStockUsed,
  }) {
    final lots =
        stock
            .where((s) => planningQuantity(s.quantity, s.unit) != null)
            .toList()
          ..sort((a, b) {
            if (a.expires == null) return b.expires == null ? 0 : 1;
            if (b.expires == null) return -1;
            return a.expires!.compareTo(b.expires!);
          });
    final remaining = [
      for (final lot in lots) planningQuantity(lot.quantity, lot.unit)!.$1,
    ];
    final order = meals.keys.toList()
      ..sort((a, b) {
        final date = schedule[a]!.$1.compareTo(schedule[b]!.$1);
        return date == 0 ? a.compareTo(b) : date;
      });
    final scores = <int, double>{};
    for (final day in order) {
      final recipe = meals[day]!;
      final (date, servings) = schedule[day]!;
      final needed = <(String, String), double>{};
      for (final ingredient in recipe.ingredients) {
        final parsed = planningQuantity(
          ingredient.quantity * servings / recipe.servings,
          ingredient.unit,
        );
        if (parsed != null) {
          final key = (ingredient.ingredientId, parsed.$2);
          needed[key] = (needed[key] ?? 0) + parsed.$1;
        } else {
          onMissing?.call(null, 0);
        }
      }
      var covered = 0.0;
      for (final ingredient in needed.entries) {
        var wanted = ingredient.value;
        var used = 0.0;
        for (var i = 0; i < lots.length && wanted > 0; i++) {
          final lot = lots[i];
          if ((stockKeys[lot.ingredientId] ?? lot.ingredientId) !=
                  (stockKeys[ingredient.key.$1] ?? ingredient.key.$1) ||
              planningQuantity(lot.quantity, lot.unit)!.$2 !=
                  ingredient.key.$2) {
            continue;
          }
          if (lot.expires != null &&
              DateTime.utc(
                lot.expires!.year,
                lot.expires!.month,
                lot.expires!.day,
              ).isBefore(DateTime.utc(date.year, date.month, date.day))) {
            continue;
          }
          final amount = remaining[i] < wanted ? remaining[i] : wanted;
          remaining[i] -= amount;
          wanted -= amount;
          used += amount;
        }
        if (wanted > 0.000001) onMissing?.call(ingredient.key, wanted);
        if (used > 0) onStockUsed?.call(day, ingredient.key.$1);
        covered += used / ingredient.value;
      }
      // No usable metadata is neutral; a known usable stock match adds benefit.
      scores[day] = needed.isEmpty ? 50 : 50 + 50 * covered / needed.length;
    }
    return scores;
  }
}
