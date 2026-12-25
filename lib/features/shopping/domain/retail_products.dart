import '../../../core/quantities.dart';
import '../../meal_planning/domain/receipt_parser.dart';
import 'ingredient_dictionary.dart';

const supportedRetailers = ['REWE', 'EDEKA', 'LIDL', 'ALDI', 'KAUFLAND'];

class RetailProduct {
  const RetailProduct({
    required this.retailer,
    required this.label,
    required this.ingredientId,
    this.ean,
    this.pack,
    this.id,
    this.approved = false,
  });
  final String retailer, label, ingredientId;
  final String? ean, id;
  final (double, String)? pack;
  final bool approved;

  factory RetailProduct.fromJson(Map<String, dynamic> row) {
    final qty = row['pack_quantity'] as num?;
    final unit = row['pack_unit'] as String?;
    final code = row['ean'] as String?;
    if (!supportedRetailers.contains(row['retailer']) ||
        (code != null && !validProductBarcode(code)) ||
        ((qty == null) != (unit == null)) ||
        qty != null &&
            (!qty.isFinite ||
                qty <= 0 ||
                qty > 100000 ||
                !const ['g', 'ml', 'Stück'].contains(unit) ||
                unit == 'Stück' && qty % 1 != 0)) {
      throw const FormatException('Ungültige Produktdaten');
    }
    return RetailProduct(
      id: row['id'] as String?,
      retailer: row['retailer'] as String,
      label: row['label'] as String,
      ingredientId: row['ingredient_id'] as String,
      ean: code,
      approved: row['approved'] == true,
      pack: qty == null ? null : (qty.toDouble(), unit!),
    );
  }
  Map<String, dynamic> toJson() => {
    'retailer': retailer,
    'label': label,
    'ingredient_id': ingredientId,
    'approved': approved,
    'ean': ean,
    'pack_quantity': pack?.$1,
    'pack_unit': pack?.$2,
  };
  String? amountFor(String amount) {
    final count = parseQuantity(amount);
    if (count == null ||
        count.$2 != 'Packung' ||
        count.$1 % 1 != 0 ||
        pack == null) {
      return null;
    }
    return quantityLabel(count.$1 * pack!.$1, pack!.$2);
  }
}

/// One row per approved receipt label. Conflicting EAN observations never
/// determine a quantity or ingredient automatically.
class RetailIndex {
  RetailIndex(
    Iterable<RetailProduct> products,
    Map<String, String> ingredients, {
    this.aliases = const {},
  }) {
    for (final p in products.where((p) => p.approved)) {
      final key = (p.retailer, productKey(p.label));
      _labels[key] = _labels.containsKey(key) ? null : p;
      final code = p.ean;
      if (code != null) {
        final prev = _codes[code];
        _codes[code] =
            _codes.containsKey(code) &&
                (prev?.ingredientId != p.ingredientId || prev?.pack != p.pack)
            ? null
            : p;
      }
      if (ingredients.containsKey(p.ingredientId)) {
        _train(p.label, p.ingredientId, retailer: p.retailer);
      }
    }
    ingredients.forEach((id, name) => _train(name, id));
    aliases.forEach((name, id) {
      if (ingredients.containsKey(id)) _train(name, id);
    });
  }
  final Map<String, String> aliases;
  final _labels = <(String, String), RetailProduct?>{};
  final _codes = <String, RetailProduct?>{};
  RetailProduct? byLabel(String retailer, String label) =>
      _labels[(retailer, productKey(label))];
  RetailProduct? byBarcode(String code) => _codes[code];

  // Character trigram nearest neighbours, trained locally on reviewed names.
  // Never apply approximate matches without an explicit user choice.
  final _examples = <(String, Set<String>, String?)>[];
  final _postings = <String, List<int>>{};
  Set<String> _grams(String key) {
    final s = ' $key ';
    return {for (var i = 0; i + 2 < s.length; i++) s.substring(i, i + 3)};
  }

  void _train(String name, String id, {String? retailer}) {
    final grams = _grams(productKey(name));
    for (final g in grams) {
      _postings.putIfAbsent(g, () => []).add(_examples.length);
    }
    _examples.add((id, grams, retailer));
  }

  String? suggest(String label, {String? retailer}) {
    final key = productKey(label);
    if (key.length < 7 || key.length > 120) return null;
    final grams = _grams(key);
    final hits = <int, int>{};
    for (final g in grams) {
      for (final i in _postings[g] ?? const <int>[]) {
        hits[i] = (hits[i] ?? 0) + 1;
      }
    }
    final scores = <String, double>{};
    for (final e in hits.entries) {
      final (id, example, store) = _examples[e.key];
      if (store != null && retailer != null && store != retailer) continue;
      final score = 2 * e.value / (grams.length + example.length);
      if (score > (scores[id] ?? 0)) scores[id] = score;
    }
    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sorted.isEmpty ||
        sorted.first.value < .68 ||
        sorted.length > 1 && sorted.first.value - sorted[1].value < .12) {
      return null;
    }
    return sorted.first.key;
  }
}
