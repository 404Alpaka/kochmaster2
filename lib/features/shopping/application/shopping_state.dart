import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/ingredient_amounts.dart';
import '../../meal_planning/domain/week_plan.dart';
import '../domain/everyday_shopping.dart';

/// Persistent shopping data is shared by the list, pantry transfers and menus.
class ShoppingState {
  final pantryShoppingItems = <IngredientAmount>[];
  final shoppingCategories = <String, String>{};
  final shoppingPackageSizes = <String, double>{};
  final shoppingTransfers = <String>{};
  final recurringShoppingItems = <RecurringShoppingItem>[];
  final recurringWeekLists = <String, List<RecurringShoppingItem>>{};
  final shoppingPurchaseLedger = <String, double>{};
  final importedReceiptIds = <String>{};

  Map<String, dynamic> toJson() => {
    'pantryShoppingItems': pantryShoppingItems
        .map(
          (item) => {
            'ingredient_id': item.ingredientId,
            'name': item.name,
            'quantity': item.quantity,
            'unit': item.unit,
          },
        )
        .toList(),
    'shoppingCategories': shoppingCategories,
    'shoppingPackageSizes': shoppingPackageSizes,
    'shoppingTransfers': shoppingTransfers.toList(),
    'recurringShoppingItems': recurringShoppingItems
        .map((e) => e.toJson())
        .toList(),
    'recurringWeekLists': {
      for (final e in recurringWeekLists.entries)
        e.key: e.value.map((i) => i.toJson()).toList(),
    },
    'shoppingPurchaseLedger': shoppingPurchaseLedger,
    'importedReceiptIds': importedReceiptIds.toList(),
  };

  void restore(Map<String, dynamic> data) {
    pantryShoppingItems.clear();
    shoppingCategories.clear();
    shoppingPackageSizes.clear();
    shoppingTransfers.clear();
    recurringShoppingItems.clear();
    recurringWeekLists.clear();
    shoppingPurchaseLedger.clear();
    importedReceiptIds.clear();
    importedReceiptIds
      ..clear()
      ..addAll(List<String>.from(data['importedReceiptIds'] as List? ?? []));
    pantryShoppingItems
      ..clear()
      ..addAll(
        (data['pantryShoppingItems'] as List? ?? []).map((entry) {
          final item = Map<String, dynamic>.from(entry as Map);
          return IngredientAmount(
            item['ingredient_id'] as String,
            item['name'] as String,
            (item['quantity'] as num).toDouble(),
            item['unit'] as String,
          );
        }),
      );
    shoppingCategories.addAll(
      (data['shoppingCategories'] as Map? ?? {}).map(
        (key, value) => MapEntry(key as String, value as String),
      ),
    );
    shoppingPackageSizes.addAll(
      (data['shoppingPackageSizes'] as Map? ?? {}).map(
        (key, value) => MapEntry(key as String, (value as num).toDouble()),
      ),
    );
    shoppingTransfers.addAll(
      List<String>.from(data['shoppingTransfers'] as List? ?? []),
    );
    recurringShoppingItems
      ..clear()
      ..addAll(
        (data['recurringShoppingItems'] as List? ?? []).map(
          (r) => RecurringShoppingItem.fromJson(
            Map<String, dynamic>.from(r as Map),
          ),
        ),
      );
    recurringWeekLists
      ..clear()
      ..addAll(
        (data['recurringWeekLists'] as Map? ?? {}).map(
          (key, rows) => MapEntry(
            key as String,
            (rows as List)
                .map(
                  (r) => RecurringShoppingItem.fromJson(
                    Map<String, dynamic>.from(r as Map),
                  ),
                )
                .toList(),
          ),
        ),
      );
    shoppingPurchaseLedger
      ..clear()
      ..addAll(
        (data['shoppingPurchaseLedger'] as Map? ?? {}).map(
          (k, v) => MapEntry(k as String, (v as num).toDouble()),
        ),
      );
  }

  List<IngredientAmount> additionalItemsFor(
    DateTime week,
    Iterable<IngredientAmount> menuItems,
  ) => mergeIngredientAmounts([
    ...menuItems,
    ...pantryShoppingItems,
    ...recurringAmounts(
      recurringWeekLists[dateKey(week)] ?? recurringShoppingItems,
      dateKey(week),
    ),
  ]);
}
