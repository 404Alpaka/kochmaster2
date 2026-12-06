import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/ingredient_amounts.dart';

/// A standing order is rendered once per week; it is never appended on opening.
class RecurringShoppingItem {
  const RecurringShoppingItem({
    required this.id,
    required this.item,
    this.enabled = true,
    this.skippedWeeks = const {},
  });
  final String id;
  final IngredientAmount item;
  final bool enabled;
  final Set<String> skippedWeeks;
  bool appliesTo(String week) => enabled && !skippedWeeks.contains(week);
  Map<String, dynamic> toJson() => {
    'id': id,
    'ingredientId': item.ingredientId,
    'name': item.name,
    'quantity': item.quantity,
    'unit': item.unit,
    'enabled': enabled,
    'skippedWeeks': skippedWeeks.toList()..sort(),
  };
  factory RecurringShoppingItem.fromJson(Map<String, dynamic> row) =>
      RecurringShoppingItem(
        id: row['id'] as String,
        item: IngredientAmount(
          row['ingredientId'] as String,
          row['name'] as String,
          (row['quantity'] as num).toDouble(),
          row['unit'] as String,
        ),
        enabled: row['enabled'] != false,
        skippedWeeks: Set<String>.from(row['skippedWeeks'] as List? ?? []),
      );
  RecurringShoppingItem copy({bool? enabled, Set<String>? skippedWeeks}) =>
      RecurringShoppingItem(
        id: id,
        item: item,
        enabled: enabled ?? this.enabled,
        skippedWeeks: skippedWeeks ?? this.skippedWeeks,
      );
}

String shoppingItemKey(IngredientAmount item) =>
    '${item.ingredientId}|${item.unit}';

/// Unknown pack contents are kept unknown; rounding only uses explicit sizes
/// expressed in the same normalized unit as the requirement.
double packagedShoppingQuantity(double quantity, double? packSize) {
  if (!quantity.isFinite || quantity <= 0) return 0;
  if (packSize == null || !packSize.isFinite || packSize <= 0) return quantity;
  final count = quantity / packSize;
  return ((count - 1e-9).ceil().clamp(1, double.maxFinite)) * packSize;
}

List<IngredientAmount> recurringAmounts(
  Iterable<RecurringShoppingItem> entries,
  String week,
) => mergeIngredientAmounts([
  for (final entry in entries)
    if (entry.appliesTo(week)) entry.item,
]);

/// A purchase ledger and the new pantry stock are saved in one account document.
/// Unchecking/rechecking a line, reopening the week or changing stock mode does
/// not create another purchase. An increased requirement allows only the delta.
double untransferredQuantity(double purchase, double transferred) =>
    (purchase - transferred).clamp(0, double.infinity).toDouble();

double pendingShoppingTransfer({
  required double requirement,
  required double purchase,
  required double recordedRequirement,
  required double recordedPurchase,
  required bool useStock,
}) {
  if (requirement <= recordedRequirement + 1e-8 || purchase <= 0) return 0;
  // Net demand already includes the stock added by previous purchases.
  return useStock
      ? purchase
      : untransferredQuantity(purchase, recordedPurchase);
}

DateTime? pantryReminderDate(String? expires, DateTime now) {
  final expiry = DateTime.tryParse(expires ?? '');
  if (expiry == null) return null;
  final date = DateTime(expiry.year, expiry.month, expiry.day - 2, 9);
  return date.isAfter(now) ? date : null;
}
