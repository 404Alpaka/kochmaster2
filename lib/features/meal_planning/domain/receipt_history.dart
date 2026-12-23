import 'dart:convert';

import '../../../core/quantities.dart';
import 'receipt_parser.dart';

class ReceiptPrice {
  const ReceiptPrice(
    this.name,
    this.merchant,
    this.day,
    this.cents,
    this.amount,
    this.ingredient, {
    this.marketKey,
    this.productId,
    this.ean,
  });
  final String? marketKey, productId, ean;
  final String name, merchant, amount;
  final String? day, ingredient;
  final int cents;

  String get label =>
      receiptPriceLabel({'price': cents / 100, 'amount': amount})!;
  Map<String, dynamic> toJson() => {
    'name': name,
    'merchant': merchant,
    'day': day,
    'cents': cents,
    'amount': amount,
    'ingredient': ingredient,
    if (marketKey != null) 'marketKey': marketKey,
    if (productId != null) 'productId': productId,
    if (ean != null) 'ean': ean,
  };

  static List<ReceiptPrice> read(String? raw) {
    if (raw == null) return [];
    try {
      final rows = jsonDecode(raw);
      if (rows is! List) return [];
      return [
        for (final row in rows.take(1000))
          if (row case {
            'name': String name,
            'merchant': String merchant,
            'day': String? day,
            'cents': int cents,
            'amount': String amount,
            'ingredient': String? ingredient,
          })
            if (cents > 0 &&
                name.isNotEmpty &&
                (day == null || DateTime.tryParse(day) != null))
              ReceiptPrice(
                name,
                merchant,
                day,
                cents,
                amount,
                ingredient,
                marketKey: row['marketKey'] is String
                    ? row['marketKey'] as String
                    : null,
                productId: row['productId'] is String
                    ? row['productId'] as String
                    : null,
                ean: row['ean'] is String ? row['ean'] as String : null,
              ),
      ];
    } on FormatException {
      return [];
    }
  }

  static List<ReceiptPrice> record(
    Iterable<Map<String, dynamic>> items,
    String merchant,
    String? day, {
    String? marketKey,
  }) {
    final result = <ReceiptPrice>[];
    for (final item in items) {
      final price = item['price'];
      final name = item['name'];
      if (item['selected'] == false ||
          price is! num ||
          !price.isFinite ||
          price < 0.01 ||
          price > 1000000 ||
          name is! String ||
          name.trim().isEmpty ||
          name.length > 120) {
        continue;
      }
      final amount = item['quantityMissing'] == true
          ? ''
          : item['amount'] as String? ?? '';
      result.add(
        ReceiptPrice(
          name.trim(),
          merchant,
          day,
          (price * 100).round(),
          amount,
          item['ingredientId'] as String?,
          marketKey: marketKey,
          productId: item['retailProductId'] as String?,
          ean: item['retailEan'] as String?,
        ),
      );
    }
    return result;
  }

  // Compare only linked ingredients with matching weight or volume.
  ReceiptPrice? previous(Iterable<ReceiptPrice> history) {
    final q = parseQuantity(amount);
    if (day == null ||
        ingredient == null ||
        q == null ||
        !{'g', 'ml'}.contains(q.$2)) {
      return null;
    }
    ReceiptPrice? best;
    for (final old in history) {
      if (old.ingredient != ingredient ||
          old.day == null ||
          old.day!.compareTo(day!) >= 0 ||
          parseQuantity(old.amount)?.$2 != q.$2) {
        continue;
      }
      if (best == null || old.day!.compareTo(best.day!) > 0) best = old;
    }
    return best;
  }
}

typedef MarketRate = ({String merchant, String day, int cents});
typedef IngredientComparison = ({
  String ingredient,
  String unit,
  List<MarketRate> rates,
});

List<IngredientComparison> compareReceiptPrices(Iterable<ReceiptPrice> rows) =>
    receiptRates(rows).where((group) => group.rates.length >= 2).toList();

/// Pool all quantities from the latest purchase day per chain, so splitting
/// a purchase into multiple receipt lines does not change its unit price.
List<IngredientComparison> receiptRates(Iterable<ReceiptPrice> rows) {
  final groups =
      <
        (String, String),
        Map<String, ({String day, int cents, double amount})>
      >{};
  for (final row in rows) {
    final id = row.ingredient;
    final day = row.day;
    final merchant = row.merchant.trim().toUpperCase();
    final q = parseQuantity(row.amount);
    if (id == null ||
        id.trim().isEmpty ||
        day == null ||
        row.cents <= 0 ||
        merchant.isEmpty ||
        merchant == 'KASSENBON' ||
        q == null ||
        !{'g', 'ml'}.contains(q.$2)) {
      continue;
    }
    final markets = groups.putIfAbsent((id, q.$2), () => {});
    final old = markets[merchant];
    if (old != null && old.day.compareTo(day) > 0) continue;
    markets[merchant] = old != null && old.day == day
        ? (day: day, cents: old.cents + row.cents, amount: old.amount + q.$1)
        : (day: day, cents: row.cents, amount: q.$1);
  }
  final result = <IngredientComparison>[];
  for (final group in groups.entries) {
    final rates = <MarketRate>[];
    for (final market in group.value.entries) {
      final total = market.value;
      final rate = total.cents * 1000 / total.amount;
      if (rate.isFinite && rate >= 0.5) {
        rates.add((merchant: market.key, day: total.day, cents: rate.round()));
      }
    }
    if (rates.isEmpty) continue;
    rates.sort(
      (a, b) => a.cents == b.cents
          ? a.merchant.compareTo(b.merchant)
          : a.cents.compareTo(b.cents),
    );
    result.add((
      ingredient: group.key.$1,
      unit: group.key.$2 == 'g' ? 'kg' : 'l',
      rates: rates,
    ));
  }
  return result;
}
