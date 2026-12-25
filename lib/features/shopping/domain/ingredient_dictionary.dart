import '../../../core/quantities.dart';

part 'food_catalog.dart';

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
    'rinder hack',
    'rind hack',
    'rd gehacktes',
    'rind gehacktes',
    'rinderhack fl',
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
    'gem hackfleisch',
    'gem hack',
    'hackfleisch gem',
    'hackfl gemischt',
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
    'tomaten mini ris',
    'tom mini ris',
    'mini rispen tomaten',
    'tom rispe',
    'rispen tomaten',
    'tomaten rispe',
    'mini rispentomaten',
    'rispentomaten',
    'cocktailtomaten',
    'tomaten frisch',
  ],
  'Kirschtomaten': ['cherrytomaten', 'cherry tomaten', 'kirschtomate'],
  'Butter': ['irische butter', 'deutsche markenbutter', 'suessrahmbutter'],
  'Schlagsahne': ['sahne', 'schlag sahne', 'schlagsahne 30', 'schlagsahne 32'],
  'Mascarpone': ['mascarpone 40'],
  'Banane': ['bananen', 'banane chiquita', 'bananen chiquita'],
  'Himbeeren': ['himbeere'],
  'Heidelbeeren': ['heidelbeere', 'blaubeeren', 'blaubeere'],
  'Kiwi': ['kiwi gruen', 'kiwis'],
  'Salami': ['sala cacciatora', 'salami trueffel', 'salami spitzenq'],
  'Baguette-Salami': [],
  'Paprikapastete': [],
  'Weizenvollkorn-Sandwich': ['weizenvollk sand'],
  'Roggenzwilling': [],
  'Dresdner Stollen': [],
  'Stollenkonfekt': [],
  'Milchreis mit Zimt': ['milchreis zimt'],
  'Clementine': ['clementinen', 'klementine', 'klementinen'],
  'Kaki': ['kakis'],
  'Limette': ['limetten'],
  'Zitrone': ['zitronen'],
  'Radieschen': ['radieschen bund', 'bund radieschen'],
  'Frühlingszwiebeln': [
    'fruehlingszwiebel',
    'fruehl zwiebeln',
    'lauchzwiebeln',
  ],
  'Passierte Tomaten': [
    'tomaten passiert',
    'pass tomaten',
    'passata di pomodoro',
  ],
  'Tomatenmark': ['tom mark', 'tomaten mark'],
  'Haferflocken': [
    'haferfl zart',
    'zarte haferflocken',
    'haferflocken zart',
    'kernige haferflocken',
  ],
  'Naturjoghurt': ['joghurt natur', 'natur joghurt', 'naturjoghurt mild'],
  'Magerquark': ['speisequark mager', 'mager quark', 'quark magerstufe'],
  'Olivenöl': ['olivenoel nativ extra', 'natives olivenoel extra'],
  'Rapsöl': ['reines rapsoel'],
  'Basmatireis': ['basmati reis'],
  'Milch': ['h milch', 'h milch 1 5', 'h milch 3 5', 'vollmilch', 'kuhmilch'],
  'Eier': ['ei', 'huehnereier', 'huehnerei'],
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
  'Hähnchenbrust': [
    'haehnchenbr filet',
    'haehnchen brustfilet',
    'haehnchenbrustfilet',
    'haehnchenbrustfilet roh',
  ],
};

final _families = <String, String>{
  for (final entry in [..._products.entries, ..._retailTerms.entries])
    for (final label in [entry.key, ...entry.value])
      productKey(label): entry.key,
};

// OCR frequently moves word boundaries. Ignore spaces only when every known
// spelling has the same meaning. Never remove words from a compound label.
Map<String,String> _uniqueJoined(Map<String,String> labels) {
  final joined = <String,String>{};
  final conflicts = <String>{};
  for (final entry in labels.entries) {
    final key = entry.key.replaceAll(' ', '');
    if (key.length < 6 || key.contains(_digit)) continue;
    final previous = joined[key];
    if (previous != null && previous != entry.value) conflicts.add(key);
    joined[key] = entry.value;
  }
  joined.removeWhere((key, _) => conflicts.contains(key));
  return joined;
}

final _joinedFoods = _uniqueJoined({
  for (final e in foodCatalog.entries) e.key: e.value.name,
  ..._families,
});

final _size = RegExp(
  r'\s+(\d+(?:[.,]\d+)?)\s*(kg|ml|g|l)\s*$',
  caseSensitive: false,
);
// Strip only complete retail markers at the edges. A qualifier like
// "vegan" or a compound like "Milchreis" must survive normalisation.
final _brandStart = RegExp(
  r'^(?:ja|rewe beste wahl|rewe bw|rewe bio|rewe|gut und guenstig|gut guenstig|edeka bio|edeka|bio) ',
);
final _brandEnd = RegExp(
  r' (?:ja|rewe beste wahl|rewe bw|rewe bio|rewe|gut und guenstig|gut guenstig|edeka bio|edeka|bio)$',
);
final _eggLabel = RegExp(
  r'^(?:(?:frische|freiland|bodenhaltung|bio) )?(?:eier|huehnereier|freilandeier|bioeier)(?: (?:bh|fh|weiss|braun|bodenhaltung|freilandhaltung|freiland|bio|gr|groesse|klasse a|s|m|l|xl)){0,6}$',
);
final _pieceCount = RegExp(
  r'\b([1-9][0-9]?) ?(?:er|stk|stueck|st)(?: ?pack(?:ung)?)?\b',
);
final _digit = RegExp(r'\d');

// Only count items sold by the piece. "3 Stk" on a separate receipt line
// counts packs and is deliberately never parsed here.
(String, int)? _printedPieces(String text) {
  if (!_digit.hasMatch(text) ||
      RegExp(r'\d+').allMatches(text).length != 1 ||
      RegExp(
        r'\b(?:ca|circa|etwa|bis|ab)\b',
        caseSensitive: false,
      ).hasMatch(text)) {
    return null;
  }
  final key = _withoutBrand(productKey(text));
  // Calibre labels on loose fruit are not a pack size.
  if (_families.containsKey(key)) return null;
  final count = _pieceCount.firstMatch(key);
  if (count == null) return null;
  final bare = _withoutBrand(
    productKey(key.replaceRange(count.start, count.end, ' ')),
  );
  final label = _eggLabel.hasMatch(bare) ? 'eier' : bare;
  final product = foodCatalog[productKey(_families[label] ?? label)];
  if (product?.unit != 'Stück') return null;
  return (label, int.parse(count[1]!));
}

String _withoutBrand(String key) {
  for (var i = 0; i < 2; i++) {
    key = key.replaceFirst(_brandStart, '').replaceFirst(_brandEnd, '');
  }
  return key;
}

String _label(String text) {
  final pieces = _printedPieces(text);
  if (pieces != null) return pieces.$1;
  final key = _withoutBrand(productKey(text.trim().replaceFirst(_size, '')));
  if (_eggLabel.hasMatch(key)) return 'eier';
  if (RegExp(
    r'^(?:(?:tk|tiefgekuehlt|frisch) )?(?:grill ?ente|bratente|ganze ente|ente ganz|entenbrust(?:filet)?|entenkeulen?)(?: (?:tk|frisch|tiefgekuehlt|gefroren))?$',
  ).hasMatch(key)) {
    return key
        .replaceFirst(RegExp(r'^(tk|tiefgekuehlt|frisch) '), '')
        .replaceFirst(RegExp(r' (tk|frisch|tiefgekuehlt|gefroren)$'), '');
  }
  if (RegExp(
    r'^(?:frische |haltbare )?(?:h )?(?:vollmilch|milch|fettarme milch)(?: (?:1 5|3 5|3 8)(?: fett)?)?$',
  ).hasMatch(key)) {
    return 'milch';
  }
  if (RegExp(
        r'^(?:rinderhackfleisch|rinder hackfleisch|rd hackfleisch|rinderhack|rd hack) (?:5|10|20)(?: fett)?$',
      ).hasMatch(key) &&
      text.contains('%')) {
    return 'rinderhackfleisch';
  }
  if (!_families.containsKey(key) && !foodCatalog.containsKey(key)) {
    final joined = _joinedFoods[key.replaceAll(' ', '')];
    if (joined != null) return productKey(joined);
  }
  return key;
}

/// Only a printed single pack size is reliable. No guessing from prices.
String? receiptWeight(String name, String amount) {
  final packs = parseQuantity(amount);
  if (packs == null || packs.$2 != 'Packung' || packs.$1 % 1 != 0) return null;
  name = name.trim();
  final pieces = _printedPieces(name);
  if (pieces != null) {
    return quantityLabel(packs.$1 * pieces.$2, 'Stück');
  }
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

String? productFamily(String text) {
  final key = _label(text);
  return _families[key] ?? foodCatalog[key]?.name;
}

/// Only equivalent foods share stock. Keep the original ID for purchases,
/// price quotes and recipe snapshots. Never convert between dimensions.
String stockIngredientKey(String id, String label) {
  final family = productFamily(label);
  return const {
        'Eier',
        'Äpfel',
        'Zwiebeln',
        'Kartoffeln',
        'Karotten',
        'Orangen',
        'Banane',
        'Zitronen',
        'Limetten',
        'Gurke',
      }.contains(family)
      ? 'food:$family'
      : id;
}

class IngredientDictionary {
  IngredientDictionary(this.ingredients, {Map<String,String> aliases = const {}}) {
    for (final e in ingredients.entries) {
      final key = productKey(e.value);
      _exact.putIfAbsent(key, () => {}).add(e.key);
      final family = _families[key];
      if (family != null) _groups.putIfAbsent(family, () => {}).add(e.key);
    }
    for (final entry in aliases.entries) {
      if (!ingredients.containsKey(entry.value)) continue;
      final key = productKey(entry.key);
      if (key.isNotEmpty) _aliases.putIfAbsent(key, () => {}).add(entry.value);
    }
  }
  final Map<String, String> ingredients;
  final _exact = <String, Set<String>>{};
  final _aliases = <String, Set<String>>{};
  final _groups = <String, Set<String>>{};
  late final _joinedAliases = _uniqueJoined({
    for (final e in _aliases.entries)
      if (e.value.length == 1) e.key: e.value.single,
  });

  String? resolve(String text) {
    final raw = productKey(text);
    if (raw.isEmpty) return null;
    final key = _label(text);
    final clean = _withoutBrand(productKey(text.trim().replaceFirst(_size, '')));
    final direct = _exact[raw] ?? _exact[clean] ?? _exact[key];
    if (direct != null) return direct.length == 1 ? direct.single : null;
    if (_aliases.isNotEmpty) {
      final synonyms = _aliases[raw] ?? _aliases[clean] ?? _aliases[key];
      if (synonyms != null) return synonyms.length == 1 ? synonyms.single : null;
      final joined = _joinedAliases[clean.replaceAll(' ', '')];
      if (joined != null && !_families.containsKey(key) && !foodCatalog.containsKey(key)) {
        return joined;
      }
    }
    final family = _families[key];
    if (family == null) return null;
    // A broad product must not be silently promoted to a specific variety.
    // Both Ei and Hühnerei occur in the live catalogue. Choose the
    // canonical recipe term explicitly, never the first ID in a map.
    final preferred = const {
      'Eier': 'ei',
      'Orangen': 'orange',
      'Banane': 'banane',
      'Ganze Ente': 'ente',
    }[family];
    final targets =
        _exact[productKey(family)] ??
        (preferred == null ? null : _exact[preferred]) ??
        _groups[family];
    if (targets == null || targets.length != 1) return null;
    final target = productKey(ingredients[targets.single]!);
    if (target != productKey(family) &&
        !const {
          'ente',
          'ente ganz',
          'ente ganz roh',
          'grillente',
          'entenbrustfilet',
          'entenkeulen',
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
          'huehnerei',
          'clementinen',
          'zitronen',
          'limetten',
          'fruehlingszwiebel',
          'basmati reis',
          'haehnchenbrustfilet',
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
    for (final other in [..._exact.keys, ..._families.keys, ..._aliases.keys]) {
      if (!_oneEdit(key, other)) continue;
      final id = resolve(other);
      if (id != null) ids.add(id);
      if (ids.length > 1) return null;
    }
    return ids.firstOrNull;
  }

  /// Abbreviated receipt words must line up with every word of a single
  /// candidate. Never turn partial words into confirmed ingredient IDs.
  String? suggestAbbreviation(String label) {
    final key = _label(label);
    if (key.length < 6 || key.length > 60) return null;
    final words = key.split(' ');
    if (words.length > 5 || words.any((w) => w.length < 3)) return null;
    final ids = <String>{};
    for (final term in {..._exact.keys, ..._families.keys, ..._aliases.keys}) {
      if (!term.startsWith(words.first)) continue;
      final parts = term.split(' ');
      if (parts.length != words.length || term.length > key.length * 2) {
        continue;
      }
      if (!words.indexed.every((e) => parts[e.$1].startsWith(e.$2))) continue;
      final id = resolve(term);
      if (id == null) return null;
      ids.add(id);
      if (ids.length > 1) return null;
    }
    return ids.firstOrNull;
  }

  /// Always require explicit confirmation for another product form or a
  /// spelling correction. Distinct suggestions must agree before showing one.
  String? suggestReceipt(String label, {required String? Function(String) nearest}) {
    final food = foodProduct(label);
    if (food != null) {
      final related = switch (food.name) {
        'Farfalle' || 'Penne' || 'Fusilli' || 'Capellini' || 'Spaghettini' => 'Nudeln',
        'Tiefkühlpetersilie' => 'Petersilie',
        'Tiefkühlschnittlauch' => 'Schnittlauch',
        'Geriebener Gouda' || 'Gouda in Scheiben' => 'Gouda',
        'Geriebener Mozzarella' => 'Mozzarella',
        'Kirschtomaten' => 'Tomaten',
        _ => null,
      };
      return related == null ? null : resolve(related);
    }
    final key = _label(label);
    if (key.length < 5 || key.length > 70) return null;
    final ids = <String>{
      ?suggest(label),
      ?suggestAbbreviation(label),
      ?nearest(key),
    };
    // O/0 and I/1 are common OCR swaps inside words, never change amounts.
    final corrected = key.replaceAllMapped(
      RegExp(r'(?<=[a-z])[01](?=[a-z])'),
      (m) => m[0] == '0' ? 'o' : 'i',
    );
    if (corrected != key) {
      final match = resolve(corrected);
      if (match != null) ids.add(match);
    }
    if (ids.isEmpty) return null;
    final candidates = {
      for (final id in ids)
        if (ingredients[id] != null) stockIngredientKey(id,ingredients[id]!),
    };
    if (candidates.length != 1) return null;
    final target = productKey(ingredients[ids.first]!);
    // A close spelling alone cannot establish dietary or product qualifiers.
    for (final word in ['vegan','vegetarisch','laktosefrei','glutenfrei','pflanzlich','gewuerz','ersatz','salat','suppe']) {
      if (key.contains(word) != target.contains(word)) return null;
    }
    return ids.first;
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
