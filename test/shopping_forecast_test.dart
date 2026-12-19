import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/receipt_history.dart';
import 'package:kochmaster/features/meal_planning/domain/shopping_forecast.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/everyday_shopping.dart';

void main() {
  const milk = IngredientAmount('milk', 'Milch', 0.5, 'l');
  const rice = IngredientAmount('rice', 'Reis', 750, 'g');
  const prices = [
    ReceiptPrice('Milch', 'REWE', '2026-12-10', 160, '1 l', 'milk'),
    ReceiptPrice('Milch', 'LIDL', '2026-12-08', 60, '500 ml', 'milk'),
    ReceiptPrice('Reis', 'REWE', '2026-12-08', 200, '1 kg', 'rice'),
    ReceiptPrice('Reis', 'LIDL', '2026-12-10', 120, '500 g', 'rice'),
    ReceiptPrice('Reis', 'ALDI', '2026-12-01', 90, '1 kg', 'rice'),
  ];
  test(
    'latest prices estimate basket independently of complete market ranking',
    () {
      final f = ShoppingForecast.calculate([milk, rice], prices);
      expect(f.cents, 260);
      expect(f.complete.map((m) => m.cents), [230, 240]);
      expect(f.complete.first.merchant, 'REWE');
      expect(f.markets.last.count, 1);
    },
  );
  test('single source, pack rounding and unknown prices', () {
    final f = ShoppingForecast.calculate(
      [
        IngredientAmount(
          'rice',
          'Reis',
          packagedShoppingQuantity(750, 500),
          'g',
        ),
        const IngredientAmount('milk', 'Milch', 1, 'Stück'),
        const IngredientAmount('rice', 'Reis', 0, 'g'),
      ],
      [prices[2]],
    );
    expect(f.cents, 200);
    expect(f.lines.length, 2);
    expect(f.covered, 1);
    expect(f.lines.last.cents, isNull);
    expect(f.complete, isEmpty);
  });
  test('No receipt data leaves all costs unknown', () {
    final f = ShoppingForecast.calculate([rice], []);
    expect(f.covered, 0);
    expect(f.markets, isEmpty);
  });
}
