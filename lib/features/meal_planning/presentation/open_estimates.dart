part of 'planning_page.dart';

const _openCredit =
    'Vorino (24.09.2026) · Open Prices / Open Food Facts · ODbL 1.0\nvorinoapp.de · prices.openfoodfacts.org';

// Vorino v2 does not encode units on its packages. Only mapped keys are usable.
const _ingredientKeys = {
  'fruehlingszwiebel': 'frühlingszwiebel|frühlingszwiebeln',
  'paprika': 'paprika|paprikaschote',
  'tomate': 'tomate|tomaten',
  'karotte': 'karotten|karotte|möhre|möhren',
  'gurke': 'gurke|salatgurke',
  'zucchini': 'zucchini',
  'champignon': 'champignons|champignon',
  'salat': 'kopfsalat|salat',
  'ingwer': 'ingwer',
  'mais': 'mais|dosenmais',
  'zitrone': 'zitrone|zitronen',
  'apfel': 'apfel|äpfel',
  'avocado': 'avocado|avocados',
  'banane': 'banane|bananen',
  'speck': 'speck',
  'schinken': 'schinken|kochschinken',
  'lachs': 'lachs|lachsfilet',
  'milch': 'milch|vollmilch|h-milch|frische vollmilch',
  'butter': 'butter|deutsche markenbutter',
  'ei': 'ei|eier',
  'creme_fraiche': 'crème fraîche|creme fraiche',
  'frischkaese': 'frischkäse',
  'joghurt': 'joghurt|naturjoghurt',
  'quark': 'quark|magerquark',
  'kaese_gerieben': 'reibekäse|geriebener käse|käse gerieben',
  'kaese': 'käse',
  'mozzarella': 'mozzarella',
  'feta': 'feta',
  'olivenoel': 'olivenöl|natives olivenöl extra',
  'sonnenblumenoel': 'sonnenblumenöl',
  'oel_generisch': 'öl|pflanzenöl',
  'essig': 'essig',
  'nudeln': 'nudeln|pasta|spaghetti|penne|fusilli',
  'ravioli': 'ravioli',
  'reis': 'reis|langkornreis|basmatireis|basmati reis',
  'reisnudeln': 'reisnudeln',
  'mehl': 'mehl|weizenmehl|weizenmehl type 405',
  'haferflocken': 'haferflocken|zarte haferflocken',
  'kichererbsen': 'kichererbsen|kichererbsen (dose)',
  'linsen': 'linsen|rote linsen',
  'bohnen_dose': 'bohnen (dose)|kidneybohnen',
  'tomatenmark': 'tomatenmark',
  'kokosmilch': 'kokosmilch',
  'schokolade': 'schokolade',
  'walnuesse': 'walnüsse|walnusskerne',
  'erdnuesse': 'erdnüsse',
  'cashew': 'cashews|cashewkerne',
  'brot': 'brot',
  'broetchen': 'brötchen',
  'senf': 'senf',
  'ketchup': 'ketchup|tomatenketchup',
  'mayonnaise': 'mayonnaise',
  'pesto': 'pesto',
  'limonade': 'limonade',
  'tofu': 'tofu|naturtofu',
};
final _keysByName = {
  for (final entry in _ingredientKeys.entries)
    for (final alias in entry.value.split('|')) alias: entry.key,
};
const _groups = {
  'rinderhackfleisch': 'rind',
  'rinderhack': 'rind',
  'rindfleisch': 'rind',
  'hähnchenbrust': 'gefluegel',
  'hähnchenbrustfilet': 'gefluegel',
  'putenbrust': 'gefluegel',
  'kartoffeln': 'gemuese',
  'zwiebel': 'gemuese',
  'zwiebeln': 'gemuese',
  'brokkoli': 'gemuese',
  'spinat': 'gemuese',
  'blumenkohl': 'gemuese',
  'birne': 'obst',
  'erdbeeren': 'obst',
  'gouda': 'kaese',
  'emmentaler': 'kaese',
  'couscous': 'teigwaren_getreide',
  'bulgur': 'teigwaren_getreide',
  'mandeln': 'nuesse_samen',
};
typedef _Pack = ({
  double quantity,
  double cents,
  String source,
  DateTime date,
  bool loose,
});

class _OpenEstimates {
  final packs = <(String, String), List<_Pack>>{};
  static String key(String name) {
    final n = name.trim().toLowerCase();
    return _keysByName[n] ?? 'exact:$n';
  }

  void add(
    String k,
    String unit,
    num quantity,
    num cents,
    String source,
    String date, {
    bool loose = false,
  }) {
    if (quantity <= 0 || cents <= 0) return;
    (packs[(k, unit)] ??= []).add((
      quantity: quantity.toDouble(),
      cents: cents.toDouble(),
      source: source,
      date: DateTime.parse(date),
      loose: loose,
    ));
  }

  void seed(Map data) {
    final date = data['stand'] as String;
    for (final k in _ingredientKeys.keys) {
      final entry = data['eintraege'][k];
      if (entry == null) continue;
      final unit = switch (k) {
        'fruehlingszwiebel' => 'Bund',
        'paprika' ||
        'gurke' ||
        'salat' ||
        'zitrone' ||
        'avocado' ||
        'ei' ||
        'brot' ||
        'broetchen' => 'Stück',
        'milch' ||
        'olivenoel' ||
        'sonnenblumenoel' ||
        'oel_generisch' ||
        'essig' ||
        'kokosmilch' ||
        'limonade' ||
        'mayonnaise' ||
        'ketchup' ||
        'senf' => 'ml',
        _ => 'g',
      };
      for (final p in entry['packungen']) {
        add(k, unit, p['menge'], p['preis'] * 100, 'Vorino', date);
      }
      final loose = entry['loseJeKg'];
      if (loose != null)
        add(
          k,
          'g',
          1000,
          loose['jeKg'] * 100,
          'Vorino · lose',
          date,
          loose: true,
        );
    }
    for (final e in _groups.entries) {
      final group = data['warengruppen'][e.value];
      if (group == null || group['erbtVon'] != null || group['belege'] == 0)
        continue;
      final qty = group['typischePackung'];
      if (qty != null)
        add(
          key(e.key),
          'g',
          qty,
          group['jeKg'] * qty / 10,
          'Vorino · Warengruppe',
          date,
        );
    }
  }

  final skippedCodes = <String>{};

  static Future<_OpenEstimates> fetch(SupabaseClient client) async {
    final result = _OpenEstimates();
    final latest = <String, Map<String, dynamic>>{};
    final approved = <RetailProduct>[];
    try {
      final seed = await client
          .from('zutio_open_food_prices')
          .select('data')
          .eq('source', 'Vorino')
          .single()
          .timeout(const Duration(seconds: 6));
      result.seed(seed['data']);
    } on Exception {
      // The national feed remains independent of the snapshot.
    }
    try {
      for (var start = 0; ; start += 500) {
        final rows = await client
            .from('zutio_open_food_prices')
            .select(
              'ean:data->>ean,product:data->>product,qty:data->qty,unit:data->>unit,cents:data->cents,observed:data->>observed',
            )
            .eq('source', 'Open Prices')
            .order('data->>observed', ascending: false)
            .order('data->id', ascending: false)
            .range(start, start + 499)
            .timeout(const Duration(seconds: 6));
        for (final row in rows) {
          latest.putIfAbsent(row['ean'] as String, () => row);
        }
        if (rows.length < 500) break;
      }
      // Page through reviewed barcodes once, even when the feed has many EANs.
      for (var start = 0; latest.isNotEmpty; start += 500) {
        final rows = await client
            .from('retail_products')
            .select(
              'id,retailer,label,ingredient_id,ean,pack_quantity,pack_unit,approved',
            )
            .eq('approved', true)
            .not('ean', 'is', null)
            .order('id')
            .range(start, start + 499)
            .timeout(const Duration(seconds: 5));
        approved.addAll(
          rows
              .where((r) => latest.containsKey(r['ean']))
              .map(RetailProduct.fromJson),
        );
        if (rows.length < 500) break;
      }
    } on Exception {
      // Never use a partial index: it could hide a conflicting EAN mapping.
      return result;
    }
    final index = RetailIndex(approved, {});
    final reviewed = approved.map((p) => p.ean).toSet();
    final groups = <(String, String, int), List<Map<String, dynamic>>>{};
    for (final e in latest.entries) {
      final row = e.value;
      final unit = row['unit'] as String;
      final qty = row['qty'] as int;
      final label = row['product'] as String;
      if (reviewed.contains(e.key)) {
        final product = index.byBarcode(e.key);
        if (product == null ||
            (product.pack != null && product.pack != (qty.toDouble(), unit))) {
          result.skippedCodes.add(e.key);
          continue;
        }
        (groups[('id:${product.ingredientId}', unit, qty)] ??= []).add(row);
        continue;
      }
      final name = PriceProductMatcher.canonical(label);
      if (name.isEmpty) continue;
      final general = PriceProductMatcher.broader[name];
      for (final k in ['name:$name', if (general != null) 'family:$general']) {
        (groups[(k, unit, qty)] ??= []).add(row);
      }
    }
    for (final e in groups.entries) {
      final rows = e.value
        ..sort((a, b) => (a['cents'] as int).compareTo(b['cents'] as int));
      final mid = rows.length ~/ 2;
      final cents =
          ((rows[mid]['cents'] as int) +
              (rows[(rows.length - 1) ~/ 2]['cents'] as int)) /
          2;
      final date = rows
          .map((r) => r['observed'] as String)
          .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
      final source = e.key.$1.startsWith('id:')
          ? 'EAN geprüft'
          : e.key.$1.startsWith('family:')
          ? 'Produktgruppe'
          : 'Produktname';
      final label = rows.length == 1
          ? rows.first['product']
          : 'Median aus ${rows.length} Produkten';
      result.add(
        e.key.$1,
        e.key.$2,
        e.key.$3,
        cents,
        'Open Prices · $source · $label',
        date,
      );
    }
    return result;
  }

  ({double cents, _Pack pack})? quote(
    IngredientAmount item, {
    required bool shopping,
  }) {
    final need = normalizeQuantity(item.quantity, item.unit);
    if (need == null) return null;
    final name = PriceProductMatcher.canonical(item.name);
    final pool =
        packs[('id:${item.ingredientId}', need.$2)] ??
        packs[('name:$name', need.$2)] ??
        packs[('family:$name', need.$2)] ??
        packs[(key(item.name), need.$2)] ??
        packs[(key(productFamily(item.name) ?? item.name), need.$2)];
    if (pool == null) return null;
    double cost(_Pack p) {
      final ratio = need.$1 / p.quantity;
      return p.cents *
          (shopping && !p.loose
              ? (ratio - 1e-9).ceil().clamp(1, double.infinity)
              : ratio);
    }

    final best = pool.reduce((a, b) => cost(a) <= cost(b) ? a : b);
    return (cents: cost(best), pack: best);
  }

  _ShopPrice? purchase(IngredientAmount item) {
    final q = quote(item, shopping: true);
    if (q == null) return null;
    return (
      cents: q.cents.round(),
      source: q.pack.source,
      date: q.pack.date,
      estimate: true,
    );
  }
}
