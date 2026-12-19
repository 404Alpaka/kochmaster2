import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/receipt_history.dart';

void main() {
  test('Comparison ranks latest purchase days and weights split purchases by quantity', () {
    final result = compareReceiptPrices([
      const ReceiptPrice(
        'Tomaten',
        'REWE',
        '2026-12-10',
        100,
        '250 g',
        'tomato',
      ),
      const ReceiptPrice('Tomaten', 'REWE', '2026-12-01', 10, '1 kg', 'tomato'),
      const ReceiptPrice(
        'Tomaten',
        'rewe',
        '2026-12-10',
        450,
        '0,75 kg',
        'tomato',
      ),
      const ReceiptPrice(
        'Tomaten',
        'EDEKA',
        '2026-12-02',
        240,
        '500 g',
        'tomato',
      ),
      const ReceiptPrice(
        'Tomaten',
        'ALDI',
        '2026-12-03',
        480,
        '1 kg',
        'tomato',
      ),
      const ReceiptPrice('Tomaten', 'LIDL', null, 10, '1 kg', 'tomato'),
      const ReceiptPrice(
        'Tomaten',
        'Kassenbon',
        '2026-12-10',
        10,
        '1 kg',
        'tomato',
      ),
      const ReceiptPrice(
        'Tomaten',
        'LIDL',
        '2026-12-10',
        10,
        '1 Packung',
        'tomato',
      ),
      const ReceiptPrice('Tomaten', 'LIDL', '2026-12-10', 10, '1 l', 'tomato'),
      const ReceiptPrice('Paprika', 'LIDL', '2026-12-10', 10, '1 kg', 'pepper'),
    ]).single;
    expect(result.unit, 'kg');
    expect(result.rates.map((r) => r.merchant), ['ALDI', 'EDEKA', 'REWE']);
    expect(result.rates.map((r) => r.cents), [480, 480, 550]);
  });
  test('Volume is compared per litre', () {
    final result = compareReceiptPrices([
      const ReceiptPrice('Milch', 'REWE', '2026-12-10', 90, '500 ml', 'milk'),
      const ReceiptPrice('Milch', 'LIDL', '2026-12-01', 120, '1 l', 'milk'),
    ]).single;
    expect(result.unit, 'l');
    expect(result.rates.map((r) => r.cents), [120, 180]);
  });

  test(
    'Only selected products and price fields survive local serialization',
    () {
      final item = {
        'name': 'Tomaten',
        'amount': '250 g',
        'price': 1.29,
        'ingredientId': 'tomato',
        'private': 'ignore',
      };
      final rows = ReceiptPrice.record(
        [
          item,
          {...item, 'selected': false},
        ],
        'REWE',
        null,
      );
      final raw = jsonEncode(rows);
      expect(raw, isNot(contains('ignore')));
      expect(
        ReceiptPrice.read(raw).single.label,
        'Bonpreis 1,29 € · 5,16 €/kg',
      );
      expect(ReceiptPrice.read('invalid'), isEmpty);
      expect(ReceiptPrice.read('[{}]'), isEmpty);
    },
  );
  test('Previous price uses latest earlier purchase with matching ingredient and dimension', () {
    ReceiptPrice row(
      String? day, {
      String amount = '1 kg',
      String? id = 'tomato',
    }) => ReceiptPrice('Tomaten', 'REWE', day, 299, amount, id);
    final current = row('2026-12-10', amount: '250 g');
    final best = row('2026-12-04');
    final history = [
      row(null),
      row('2026-12-12'),
      current,
      row('2026-12-07', id: 'other'),
      row('2026-12-09', amount: '1 l'),
      best,
      row('2026-11-01'),
    ];
    expect(current.previous(history), same(best));
    expect(row(null).previous(history), isNull);
    expect(row('2026-12-10', id: null).previous(history), isNull);
    expect(row('2026-12-10', amount: '1 Packung').previous(history), isNull);
  });
}
