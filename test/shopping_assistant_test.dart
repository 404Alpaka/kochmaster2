import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/shopping_assistant.dart';

void main() {
  final today = DateTime(2026, 12, 15);
  const catalog = {'rice': 'Reis'};
  const ledger = {
    '2026-11-30:rice|g': 500.0,
    '2026-12-07:rice|g': 500.0,
    '2026-12-14:rice|g': 500.0,
  };

  test('learns across weeks and suggests only the refill deficit', () {
    final results = suggestRefills(
      ledger: ledger,
      catalog: catalog,
      today: today,
      basket: [],
      pantry: [
        {'ingredientId': 'rice', 'name': 'Reis', 'amount': '0,1 kg'},
      ],
    );
    expect(results.single.item.quantity, 400);
    expect(results.single.weeks, 3);
  });

  test('deduplicates evidence within a week and ignores future weeks', () {
    final results = suggestRefills(
      ledger: {
        '2026-12-14:rice|g': 500,
        'receipt-week:2026-12-14:rice|kg': 0.5,
        '2026-12-14:rice|g:required': 700,
        '2026-12-21:rice|g': 500,
      },
      catalog: catalog,
      today: today,
      basket: [],
      pantry: [],
    );
    expect(results, isEmpty);
  });

  test('does not duplicate the basket or treat unknown stock as empty', () {
    expect(
      suggestRefills(
        ledger: ledger,
        catalog: catalog,
        today: today,
        basket: [IngredientAmount('rice', 'Reis', 1, 'Stück')],
        pantry: [],
      ),
      isEmpty,
    );
    expect(
      suggestRefills(
        ledger: ledger,
        catalog: catalog,
        today: today,
        basket: [],
        pantry: [
          {'ingredientId': 'rice', 'name': 'Reis', 'amount': '1 Packung'},
        ],
      ),
      isEmpty,
    );
    expect(
      suggestRefills(
        ledger: ledger,
        catalog: catalog,
        today: today,
        basket: [],
        pantry: [
          {'ingredientId': 'rice', 'name': 'Reis', 'amount': '200 g'},
        ],
      ),
      isEmpty,
    );
  });

  test('ignores expired stock', () {
    final results = suggestRefills(
      ledger: ledger,
      catalog: catalog,
      today: today,
      basket: [],
      pantry: [
        {
          'ingredientId': 'rice',
          'name': 'Reis',
          'amount': '200 g',
          'expires': '2026-12-14',
        },
      ],
    );
    expect(results.single.item.quantity, 500);
  });
}
