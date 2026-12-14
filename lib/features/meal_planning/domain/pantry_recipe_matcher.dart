import '../../shopping/domain/ingredient_dictionary.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/ingredient_amounts.dart';
import '../../../core/quantities.dart';

enum PantryIngredientState { full, partial, missing }

class PantryIngredientMatch {
  const PantryIngredientMatch({
    required this.ingredient,
    required this.requiredQuantity,
    required this.availableQuantity,
    required this.unit,
    required this.state,
    this.alternative,
  });

  final IngredientAmount ingredient;
  final double requiredQuantity;
  final double availableQuantity;
  final String unit;
  final PantryIngredientState state;
  final String? alternative;

  double get missingQuantity =>
      sameQuantity(requiredQuantity, availableQuantity)
      ? 0
      : ((requiredQuantity - availableQuantity).clamp(
          0,
          double.infinity,
        )).toDouble();
}

class PantryRecipeMatch {
  const PantryRecipeMatch({
    required this.recipe,
    required this.portions,
    required this.matches,
    this.stockNames = const {},
    this.dueSoon = const {},
  });

  final Recipe recipe;
  final int portions;
  final List<PantryIngredientMatch> matches;

  final Set<String> stockNames;
  final Map<String, int> dueSoon;
  int get firstDue => dueSoon.values.fold(4, (a, b) => a < b ? a : b);
  bool get withAlternatives =>
      missingCount > 0 &&
      matches.every(
        (i) => i.state == PantryIngredientState.full || i.alternative != null,
      );

  int get requiredCount => matches.length;
  int get availableCount =>
      matches.where((m) => m.state != PantryIngredientState.missing).length;
  int get missingCount =>
      matches.where((m) => m.state != PantryIngredientState.full).length;
  int get partialCount =>
      matches.where((m) => m.state == PantryIngredientState.partial).length;
  int get fullyMissingCount =>
      matches.where((m) => m.state == PantryIngredientState.missing).length;
  int get percentage => requiredCount == 0
      ? 0
      : ((availableCount * 100) / requiredCount).round().clamp(0, 100);
  bool get immediatelyCookable =>
      matches.every((m) => m.state == PantryIngredientState.full);

  PantryRecipeGroup get group {
    if (immediatelyCookable) return PantryRecipeGroup.cookable;
    if (missingCount <= 2) return PantryRecipeGroup.nearly;
    return PantryRecipeGroup.other;
  }
}

enum PantryRecipeGroup { cookable, nearly, other }

class PantryRecipeMatcher {
  const PantryRecipeMatcher();

  List<PantryRecipeMatch> match({
    required List<Recipe> recipes,
    required List<Map<String, dynamic>> pantry,
    required int portions,
    DateTime? today,
  }) {
    final stock = <String, Map<String, double>>{};
    final dictionary = IngredientDictionary({
      for (final recipe in recipes)
        for (final ingredient in recipe.ingredients)
          ingredient.ingredientId: ingredient.name,
    });
    final lots = <(String, String), Map<String, int>>{};
    final date = today == null
        ? null
        : DateTime.utc(today.year, today.month, today.day);
    final specific = <String, String>{};
    for (final item in pantry) {
      if (item['unlinked'] == true) continue;
      var due = 4;
      if (date != null && item['expires'] != null) {
        final expiry = DateTime.tryParse(item['expires'] as String);
        if (expiry == null) continue;
        due = DateTime.utc(
          expiry.year,
          expiry.month,
          expiry.day,
        ).difference(date).inDays;
        if (due < 0) continue;
      }
      final name = item['name'] as String? ?? '';
      final id = item['ingredientId'] as String? ?? dictionary.resolve(name);
      final label = dictionary.ingredients[id] ?? name;
      final source = id ?? 'product:${productKey(label)}';
      if (isSpecificMince(label)) {
        specific[source] = productFamily(label)!;
      } else if (id == null) {
        continue;
      }
      final parsed = parseQuantity(item['amount'] as String?);
      if (parsed == null) continue;
      final converted = normalizeQuantity(parsed.$1, parsed.$2);
      if (converted == null) continue;
      final names = lots.putIfAbsent((source, converted.$2), () => {});
      final display = name.isEmpty ? label : name;
      if (display.isNotEmpty && due < (names[display] ?? 0x7fffffff)) {
        names[display] = due;
      }
      final units = stock.putIfAbsent(source, () => <String, double>{});
      units[converted.$2] = (units[converted.$2] ?? 0) + converted.$1;
    }

    final results = <PantryRecipeMatch>[];
    for (final recipe in recipes) {
      final matches = <PantryIngredientMatch>[];
      final used = <String, int>{};
      void include(String id, String unit) {
        lots[(id, unit)]?.forEach((name, days) {
          if (days < (used[name] ?? 0x7fffffff)) used[name] = days;
        });
      }

      final required = mergeIngredientAmounts(recipe.ingredients);
      // A recipe requiring both generic and specific mince cannot count
      // the same stock twice. Reserve specific requirements first.
      final reserved = <String, double>{
        for (final i in required)
          if (specific.containsKey(i.ingredientId))
            i.ingredientId:
                normalizeQuantity(
                  i.quantity * portions / recipe.servings,
                  i.unit,
                )?.$1 ??
                0,
      };
      for (final ingredient in required) {
        final scaled = normalizeQuantity(
          ingredient.quantity * portions / recipe.servings,
          ingredient.unit,
        );
        if (scaled == null) {
          matches.add(
            PantryIngredientMatch(
              ingredient: ingredient,
              requiredQuantity:
                  ingredient.quantity * portions / recipe.servings,
              availableQuantity: 0,
              unit: ingredient.unit,
              state: PantryIngredientState.missing,
            ),
          );
          continue;
        }
        var available = stock[ingredient.ingredientId]?[scaled.$2] ?? 0.0;
        include(ingredient.ingredientId, scaled.$2);
        String? alternative;
        if (isGenericMince(ingredient.name)) {
          for (final id in specific.keys) {
            final remaining =
                (stock[id]?[scaled.$2] ?? 0) - (reserved[id] ?? 0);
            if (remaining > 0 && id != ingredient.ingredientId) {
              available += remaining;
              include(id, scaled.$2);
            }
          }
        } else if (productFamily(ingredient.name) ==
            'Hackfleisch aus Rind und Schwein, roh') {
          for (final entry in specific.entries) {
            if (entry.value == 'Rinderhackfleisch' &&
                (stock[entry.key]?[scaled.$2] ?? 0) -
                        (reserved[entry.key] ?? 0) >=
                    scaled.$1) {
              alternative = entry.value;
            }
          }
        }
        final state =
            available >= scaled.$1 || sameQuantity(available, scaled.$1)
            ? PantryIngredientState.full
            : available > 0
            ? PantryIngredientState.partial
            : PantryIngredientState.missing;
        matches.add(
          PantryIngredientMatch(
            ingredient: ingredient,
            requiredQuantity: scaled.$1,
            availableQuantity: available,
            unit: scaled.$2,
            state: state,
            alternative: alternative,
          ),
        );
      }
      results.add(
        PantryRecipeMatch(
          recipe: recipe,
          portions: portions,
          matches: matches,
          stockNames: used.keys.toSet(),
          dueSoon: {
            for (final e in used.entries)
              if (e.value <= 3) e.key: e.value,
          },
        ),
      );
    }

    results.sort((a, b) {
      final group = a.group.index.compareTo(b.group.index);
      if (group != 0) return group;
      final match = b.percentage.compareTo(a.percentage);
      return match != 0 ? match : a.recipe.name.compareTo(b.recipe.name);
    });
    return results;
  }
}
