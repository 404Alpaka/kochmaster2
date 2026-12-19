import '../../../core/quantities.dart';

/// Keys describe products, never database IDs. Resolve against the current
/// catalogue, including the user's own recipes. Never strip qualifiers like
/// "vegan", "gemischt", "gekocht", "laktosefrei" or "getrocknet".
String productKey(String value) => value
    .toLowerCase()
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('ß', 'ss')
    .replaceAll(RegExp('[^a-z0-9]+'), ' ')
    .trim();

const _products = <String, List<String>>{
  'Rinderhackfleisch': [
    'rinderhackfleisch roh',
    'rinderhack',
    'rinder hackfleisch',
    'rind hackfleisch',
    'rd hack',
    'rd hackfleisch',
    'rd hackfl',
    'rdhackfleisch',
    'rindergehacktes',
    'hackfleisch rind',
    'hackfleisch vom rind',
  ],
  'Hackfleisch aus Rind und Schwein, roh': [
    'gemischtes hackfleisch',
    'hackfleisch gemischt',
    'hack gemischt',
    'hackfleisch halb und halb',
    'hackfl gem',
    'hack gem',
  ],
  'Schweinehackfleisch': [
    'schweinehack',
    'schweinehackfleisch roh',
    'schw hackfleisch',
  ],
  'Geflügelhackfleisch': ['gefluegelhack'],
  'Tomaten': [
    'tomate',
    'tomate mini ris',
    'mini rispentomaten',
    'rispentomaten',
    'cherrytomaten',
    'cocktailtomaten',
    'tomaten frisch',
  ],
  'Butter': ['irische butter', 'deutsche markenbutter', 'suessrahmbutter'],
  'Schlagsahne': ['sahne', 'schlag sahne', 'schlagsahne 30', 'schlagsahne 32'],
  'Mascarpone': ['mascarpone 40'],
  'Banane': ['bananen', 'banane chiquita', 'bananen chiquita'],
  'Himbeeren': ['himbeere'],
  'Heidelbeeren': ['heidelbeere', 'blaubeeren', 'blaubeere'],
  'Kiwi': ['kiwi gruen', 'kiwis'],
  'Salami': ['sala cacciatora', 'salami trueffel'],
  'Milch': ['h milch', 'h milch 1 5', 'h milch 3 5', 'vollmilch', 'kuhmilch'],
  'Eier': ['ei', 'huehnereier'],
  'Äpfel': ['apfel'],
  'Orangen': ['orange', 'orange eur'],
  'Kartoffeln': ['kartoffel', 'speisekartoffeln'],
  'Karotten': ['karotte', 'moehre', 'moehren'],
  'Zwiebeln': ['zwiebel', 'speisezwiebeln'],
  'Spinat': ['babyspinat', 'blattspinat'],
  'Champignons': ['champignon'],
  'Gurke': ['gurken', 'salatgurke'],
  'Brokkoli': ['broccoli'],
  'Haferdrink': ['hafermilch'],
  'Paprika': ['paprikaschote', 'paprikaschoten'],
  'Nudeln': ['pasta', 'nudel'],
  'Hähnchenbrust': ['haehnchenbrustfilet', 'haehnchenbrustfilet roh'],
};

final _families = <String, String>{
  for (final entry in _products.entries)
    for (final label in [entry.key, ...entry.value])
      productKey(label): entry.key,
};

final _size = RegExp(
  r'\s+(\d+(?:[.,]\d+)?)\s*(kg|ml|g|l)\s*$',
  caseSensitive: false,
);
String _label(String text) => productKey(text.trim().replaceFirst(_size, ''))
    .replaceFirst(
      RegExp(r'^(?:ja|rewe beste wahl|rewe bio|rewe|gut guenstig|edeka|bio) '),
      '',
    );

/// Only a printed single pack size is reliable. No guessing from prices.
String? receiptWeight(String name, String amount) {
  final packs = parseQuantity(amount);
  if (packs == null || packs.$2 != 'Packung' || packs.$1 % 1 != 0) return null;
  final size = _size.firstMatch(name);
  if (size == null ||
      RegExp(
        r'(?:\d\s*[x×*]|\bca\.?|\bcirca|\betwa|\bbis|\bab|[-–—~/+≈])\s*$',
        caseSensitive: false,
      ).hasMatch(name.substring(0, size.start))) {
    return null;
  }
  final content = parseQuantity(size[0]);
  if (content == null) return null;
  return quantityLabel(content.$1 * packs.$1, content.$2);
}

String? productFamily(String text) => _families[_label(text)];

class IngredientDictionary {
  IngredientDictionary(this.ingredients) {
    for (final e in ingredients.entries) {
      final key = productKey(e.value);
      _exact.putIfAbsent(key, () => {}).add(e.key);
      final family = _families[key];
      if (family != null) _groups.putIfAbsent(family, () => {}).add(e.key);
    }
  }
  final Map<String, String> ingredients;
  final _exact = <String, Set<String>>{};
  final _groups = <String, Set<String>>{};

  String? resolve(String text) {
    final raw = productKey(text);
    if (raw.isEmpty) return null;
    final key = _label(text);
    final direct = _exact[raw] ?? _exact[key];
    if (direct != null) return direct.length == 1 ? direct.single : null;
    final family = _families[key];
    if (family == null) return null;
    // A broad product must not be silently promoted to a specific variety.
    final targets = _exact[productKey(family)] ?? _groups[family];
    if (targets == null || targets.length != 1) return null;
    final target = productKey(ingredients[targets.single]!);
    if (target != productKey(family) &&
        !const {
          'rinderhackfleisch roh',
          'rinderhack',
          'schweinehackfleisch roh',
          'schweinehack',
          'gemischtes hackfleisch',
          'hackfleisch gemischt',
          'sahne',
          'bananen',
          'tomate',
          'himbeere',
          'blaubeeren',
          'kiwis',
          'zwiebel',
          'kartoffel',
          'karotte',
          'moehren',
          'ei',
          'apfel',
          'orange',
          'gurken',
          'hafermilch',
          'pasta',
          'broccoli',
        }.contains(target)) {
      return null;
    }
    return targets.single;
  }

  /// One insertion, deletion, replacement or transposition. Suggestions
  /// require explicit confirmation and never contribute to stock on their own.
  String? suggest(String text) {
    final key = _label(text);
    if (key.length < 6 || key.length > 70 || resolve(text) != null) return null;
    final ids = <String>{};
    for (final other in [..._exact.keys, ..._families.keys]) {
      if (!_oneEdit(key, other)) continue;
      final id = resolve(other);
      if (id != null) ids.add(id);
      if (ids.length > 1) return null;
    }
    return ids.firstOrNull;
  }

  static bool _oneEdit(String a, String b) {
    if (a.length > b.length) return _oneEdit(b, a);
    if (b.length - a.length > 1) return false;
    var i = 0;
    while (i < a.length && a[i] == b[i]) {
      i++;
    }
    if (i == a.length) return b.length > a.length;
    if (a.length != b.length) return a.substring(i) == b.substring(i + 1);
    return a.substring(i + 1) == b.substring(i + 1) ||
        (i + 1 < a.length &&
            a[i] == b[i + 1] &&
            a[i + 1] == b[i] &&
            a.substring(i + 2) == b.substring(i + 2));
  }
}

bool isGenericMince(String label) =>
    const {'hackfleisch', 'hackfleisch roh'}.contains(productKey(label));
bool isSpecificMince(String label) => const {
  'Rinderhackfleisch',
  'Hackfleisch aus Rind und Schwein, roh',
  'Schweinehackfleisch',
  'Geflügelhackfleisch',
}.contains(productFamily(label));
