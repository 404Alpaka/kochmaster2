import '../../shopping/domain/ingredient_dictionary.dart';
import 'pantry_item.dart';
import 'receipt_archive.dart';

enum StockOrder {
  original('Wie hinzugefügt'),
  name('Name A–Z'),
  expiry('Haltbarkeit'),
  quantity('Menge je Einheit'),
  purchase('Einkaufsdatum');

  const StockOrder(this.label);
  final String label;
}

typedef StockRow = Map<String, dynamic>;

/// The archive belongs to the current account. A merged stock row can
/// reference multiple purchases, so only its latest known date is shown.
class PantryInventory {
  PantryInventory({
    required List<StockRow> items,
    required Iterable<ArchivedReceipt> receipts,
    required String filter,
    required String search,
    required StockOrder order,
    required DateTime today,
    required Map<String, String> ingredients,
    String? lastImport,
  }) {
    final archive = {for (final receipt in receipts) receipt.id: receipt};
    final latest = lastImport ?? archive.keys.firstOrNull;
    final query = productKey(search);

    final lots = <StockRow, PantryItem>{};
    final days = <StockRow, int>{};
    final purchases = <StockRow, String>{};
    for (final row in items) {
      final item = PantryItem.fromJson(row);
      locations.add(item.storage);
      final ids = row['sourceReceiptIds'] as List? ?? const [];
      final recent = latest != null && ids.contains(latest);
      hasRecent |= recent;
      if (filter == recentLabel
          ? !recent
          : filter != 'Alle' && filter != item.storage) {
        continue;
      }
      if (query.isNotEmpty &&
          ![item.name, ?ingredients[item.ingredientId]].any(
            (name) =>
                productKey(name).contains(query) ||
                foodSearchMatch(name, query),
          )) {
        continue;
      }
      lots[row] = item;
      for (final id in ids) {
        final day = archive[id]?.day;
        if (day != null && day.compareTo(purchases[row] ?? '') > 0) {
          purchases[row] = day;
        }
      }
      final due = item.daysUntilDue(today);
      if (due != null) {
        days[row] = due;
        if (due <= 2) urgent.add(row);
      }
      groups.putIfAbsent(item.storage, () => []).add(row);
    }
    urgent.sort((a, b) => days[a]!.compareTo(days[b]!));
    if (order == StockOrder.original) return;
    int byAmount(PantryItem a, PantryItem b) {
      final x = a.quantity, y = b.quantity;
      if (x == null) return y == null ? 0 : 1;
      if (y == null) return -1;
      return x.$2 == y.$2 ? x.$1.compareTo(y.$1) : x.$2.compareTo(y.$2);
    }

    for (final rows in groups.values) {
      rows.sort((a, b) {
        final x = lots[a]!, y = lots[b]!;
        final result = switch (order) {
          StockOrder.quantity => byAmount(x, y),
          StockOrder.expiry => (days[a] ?? 999999).compareTo(days[b] ?? 999999),
          StockOrder.purchase => (purchases[b] ?? '').compareTo(
            purchases[a] ?? '',
          ),
          _ => 0,
        };
        return result != 0
            ? result
            : productKey(x.name).compareTo(productKey(y.name));
      });
    }
  }

  static const recentLabel = 'Letzter Bon';
  final locations = {'Kühlschrank', 'Gefrierfach', 'Trocken'};
  final groups = <String, List<StockRow>>{};
  final urgent = <StockRow>[];
  bool hasRecent = false;
}

/// A suggestion for the date picker only. Never written to the stock, used by
/// the recipe matcher or included in reminders without an explicit entry.
DateTime? suggestedStockDate(StockRow item, Iterable<ArchivedReceipt> history) {
  final ids = item['sourceReceiptIds'];
  if (item['expires'] != null ||
      item['location'] != 'Trocken' ||
      ids is! List ||
      ids.length != 1) {
    return null;
  }
  final source = history.where((r) => r.id == ids.single).firstOrNull;
  if (source == null || source.day == null) return null;
  final current = DateTime.tryParse(source.day!);
  if (current == null) return null;
  final product = productKey(item['name'] as String);
  // Limit hints to recognizable dry goods. No inferred dates for fresh,
  // chilled, mixed, frozen or unidentifiable foods.
  const allowed = {
    'reis',
    'basmatireis',
    'vollkornreis',
    'haferflocken',
    'mehl',
    'weizenmehl',
    'dinkelmehl',
    'nudeln',
    'spaghetti',
    'penne',
    'rote linsen',
    'linsen',
    'couscous',
    'bulgur',
    'quinoa',
  };
  if (!allowed.contains(product)) return null;
  final originals = source.items
      .where(
        (row) => item['ingredientId'] != null
            ? row['ingredientId'] == item['ingredientId']
            : productKey(row['name'] as String) == product,
      )
      .toList();
  if (originals.length != 1) return null;
  final original = productKey(originals.single['name'] as String);
  final days = <int>[];
  for (final receipt in history) {
    if (receipt.merchant != source.merchant ||
        receipt.day == null ||
        receipt.day!.compareTo(source.day!) >= 0) {
      continue;
    }
    final start = DateTime.tryParse(receipt.day!);
    if (start == null) continue;
    for (final row in receipt.items) {
      if (row['ingredientId'] != item['ingredientId'] ||
          row['location'] != 'Trocken' ||
          productKey(row['name'] as String) != original) {
        continue;
      }
      final duration = PantryItem.fromJson(row).daysUntilDue(start);
      if (duration != null && duration > 0) {
        days.add(duration);
        break;
      }
    }
  }
  if (days.length < 2) return null;
  days.sort();
  final result = DateTime(
    current.year,
    current.month,
    current.day + days[(days.length - 1) ~/ 2],
  );
  return result.year >= 2000 && result.year < 2100 ? result : null;
}

bool asksForPrintedDate(StockRow item) {
  if (item['expires'] != null) return false;
  final name = item['name'] as String;
  return foodProduct(name)?.category == 'Geflügel' ||
      isSpecificMince(name) ||
      RegExp(
        r'hackfleisch|rinderhack|gefluegel|haehnchen|putenbrust|frischfisch|lachsfilet|fischfilet|tatar',
      ).hasMatch(productKey(name));
}
