import '../../../core/quantities.dart';
import '../../meal_planning/domain/week_plan.dart';
import '../../recipes/domain/recipe.dart';
import 'shopping_pantry.dart';
import 'ingredient_dictionary.dart';

class RefillSuggestion {
  const RefillSuggestion(this.item, this.usualQuantity, this.stock, this.weeks);
  final IngredientAmount item;
  final double usualQuantity;
  final double stock;
  final int weeks;
}

const receiptLedgerPrefix = 'receipt-week:';

List<RefillSuggestion> suggestRefills({
  required Map<String, double> ledger,
  required Map<String, String> catalog,
  required List<Map<String, dynamic>> pantry,
  required Iterable<IngredientAmount> basket,
  required DateTime today,
}) {
  final excluded = basket.map((item) => item.ingredientId).toSet();
  final history = <(String, String), Map<String, double>>{};
  final currentMonday = mondayOf(today);
  final earliest = DateTime(
    currentMonday.year,
    currentMonday.month,
    currentMonday.day - 56,
  );
  for (final entry in ledger.entries) {
    final key = entry.key.startsWith(receiptLedgerPrefix)
        ? entry.key.substring(receiptLedgerPrefix.length)
        : entry.key;
    if (key.length < 14 || key[10] != ':' || key.endsWith(':required')) {
      continue;
    }
    final date = DateTime.tryParse(key.substring(0, 10));
    if (date == null || date.isBefore(earliest) || date.isAfter(today)) {
      continue;
    }
    final separator = key.lastIndexOf('|');
    if (separator <= 11) continue;
    final id = key.substring(11, separator);
    if (!catalog.containsKey(id) || excluded.contains(id)) continue;
    final normalized = normalizeQuantity(
      entry.value,
      key.substring(separator + 1),
      allowUnknown: false,
    );
    if (normalized == null) continue;
    final week = dateKey(mondayOf(date));
    final bucket = history.putIfAbsent((id, normalized.$2), () => {});
    // A till receipt and a pantry transfer can represent the same shopping trip.
    if (normalized.$1 > (bucket[week] ?? 0)) bucket[week] = normalized.$1;
  }
  final results = <RefillSuggestion>[];
  if (history.isEmpty) return results;
  // Resolve legacy entries against the whole catalog to preserve ambiguities.
  final dictionary = IngredientDictionary(catalog);
  final usable = <String, List<Map<String, dynamic>>>{};
  final day = DateTime(today.year, today.month, today.day);
  for (final row in pantry) {
    if (row['unlinked'] == true) continue;
    final expiry = row['expires'] as String?;
    if (expiry != null) {
      final date = DateTime.tryParse(expiry);
      if (date == null ||
          DateTime(date.year, date.month, date.day).isBefore(day)) {
        continue;
      }
    }
    final id =
        row['ingredientId'] as String? ??
        dictionary.resolve(row['name'] as String? ?? '');
    if (id != null) (usable[id] ??= []).add({...row, 'ingredientId': id});
  }
  for (final entry in history.entries) {
    final (id, unit) = entry.key;
    final values = entry.value.values.toList()..sort();
    if (values.length < 3) continue;
    final name = catalog[id]!;
    final usual = values[values.length ~/ 2];
    final item = IngredientAmount(id, name, usual, unit);
    // Unmeasured and incompatible stock should never trigger a low-stock claim.
    final rows = usable[id] ?? const <Map<String, dynamic>>[];
    if (rows.any(
      (row) => parseQuantity(row['amount'] as String?)?.$2 != unit,
    )) {
      continue;
    }
    final stock = compareShoppingPantry(
      [item],
      rows,
      today,
    ).single.availableQuantity;
    if (stock > usual / 4) continue;
    final quantity = usual - stock;
    results.add(
      RefillSuggestion(
        IngredientAmount(id, name, quantity, unit),
        usual,
        stock,
        values.length,
      ),
    );
  }
  results.sort((a, b) {
    final frequency = b.weeks.compareTo(a.weeks);
    return frequency != 0 ? frequency : a.item.name.compareTo(b.item.name);
  });
  final seen = <String>{};
  return results
      .where((result) => seen.add(result.item.ingredientId))
      .take(8)
      .toList();
}
