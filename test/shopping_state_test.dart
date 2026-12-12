import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/shopping/application/shopping_state.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

void main() {
  test(
    'Legacy shopping JSON restores all persistent fields and round-trips',
    () {
      final item = {
        'id': 'weekly-milk',
        'ingredientId': 'milk',
        'name': 'Milch',
        'quantity': 1.0,
        'unit': 'l',
        'enabled': true,
        'skippedWeeks': ['2026-12-14'],
      };
      final json = {
        'pantryShoppingItems': [
          {
            'ingredient_id': 'milk',
            'name': 'Milch',
            'quantity': 2.0,
            'unit': 'l',
          },
        ],
        'shoppingCategories': {'milk': 'Kühlung'},
        'shoppingPackageSizes': {'milk|l': 1.0},
        'shoppingTransfers': ['old-transfer'],
        'recurringShoppingItems': [item],
        'recurringWeekLists': {
          '2026-12-07': [item],
        },
        'shoppingPurchaseLedger': {'purchase': 2.0},
        'importedReceiptIds': ['receipt-a'],
      };
      final state = ShoppingState()..restore(json);
      expect(state.toJson(), json);
      const menuItem = IngredientAmount('milk', 'Milch', 500, 'ml');
      final current = state.additionalItemsFor(DateTime(2026, 12, 7), [
        menuItem,
      ]);
      expect(current.single.quantity, 3500);
      expect(current.single.unit, 'ml');
      final skipped = state.additionalItemsFor(DateTime(2026, 12, 14), []);
      expect(skipped.single.quantity, 2000);
      state.restore({});
      expect(state.pantryShoppingItems, isEmpty);
      expect(state.shoppingPurchaseLedger, isEmpty);
      expect(state.recurringWeekLists, isEmpty);
      expect(state.importedReceiptIds, isEmpty);
    },
  );
}
