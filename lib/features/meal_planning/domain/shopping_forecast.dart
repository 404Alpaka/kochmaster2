import '../../../core/quantities.dart';
import '../../recipes/domain/recipe.dart';
import 'receipt_history.dart';

typedef ForecastLine = ({IngredientAmount item, MarketRate? rate, int? cents});
typedef MarketEstimate = ({String merchant, int cents, int count});

class ShoppingForecast {
  const ShoppingForecast(this.lines, this.markets);
  final List<ForecastLine> lines;
  final List<MarketEstimate> markets;

  int get covered => lines.where((line) => line.cents != null).length;
  int get cents => lines.fold(0, (sum, line) => sum + (line.cents ?? 0));
  List<MarketEstimate> get complete =>
      markets.where((m) => m.count == lines.length).toList();

  /// The caller supplies outstanding quantities rounded to selected pack sizes.
  factory ShoppingForecast.calculate(
    Iterable<IngredientAmount> open,
    Iterable<ReceiptPrice> history,
  ) {
    final prices = {
      for (final group in receiptRates(history))
        (group.ingredient, group.unit): group.rates,
    };
    final lines = <ForecastLine>[];
    final totals = <String, MarketEstimate>{};
    for (final item in open) {
      if (!item.quantity.isFinite || item.quantity <= 0) continue;
      final quantity = normalizeQuantity(item.quantity, item.unit);
      final unit = switch (quantity?.$2) {
        'g' => 'kg',
        'ml' => 'l',
        _ => null,
      };
      final rates = prices[(item.ingredientId, unit)] ?? const <MarketRate>[];
      MarketRate? latest;
      int? estimate;
      for (final rate in rates) {
        final cost = quantity!.$1 * rate.cents / 1000;
        if (!cost.isFinite || cost.round() < 1) continue;
        final cents = cost.round();
        final old = totals[rate.merchant];
        totals[rate.merchant] = (
          merchant: rate.merchant,
          cents: (old?.cents ?? 0) + cents,
          count: (old?.count ?? 0) + 1,
        );
        // Rates are sorted by price, breaking same-day ties consistently.
        if (latest == null || rate.day.compareTo(latest.day) > 0) {
          latest = rate;
          estimate = cents;
        }
      }
      lines.add((item: item, rate: latest, cents: estimate));
    }
    final markets = totals.values.toList()
      ..sort((a, b) {
        if (a.count != b.count) return b.count.compareTo(a.count);
        if (a.cents != b.cents) return a.cents.compareTo(b.cents);
        return a.merchant.compareTo(b.merchant);
      });
    return ShoppingForecast(lines, markets);
  }
}
