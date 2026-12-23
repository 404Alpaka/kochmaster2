import 'ingredient_dictionary.dart';

/// Aliases for estimating prices only. No substring matching or substitution
/// in pantry, allergy checks or recipe ingredients.
class PriceProductMatcher {
  static const _aliases = {
    'rinderhackfleisch': [
      'rinder hackfleisch',
      'rinder hack',
      'rind hack',
      'hackfleisch vom rind',
    ],
    'vegane hackalternative': ['veganes hack', 'veganes hackfleisch'],
    'milch': [
      'frische vollmilch',
      'frische fettarme milch',
      'fettarme milch',
      'h vollmilch',
      'heumilch',
      'frischmilch',
    ],
    'butter': [
      'original irische butter',
      'sauerrahm butter',
      'sauerrahmbutter',
      'markenbutter',
    ],
    'naturjoghurt': ['joghurt natur', 'joghurt mild natur'],
    'quark': ['speisequark'],
    'tofu': ['naturtofu', 'tofu natur'],
    'haferdrink': ['haferdrink naturell'],
    'haferflocken': [
      'haferflocken extra zart',
      'haferflocken zart',
      'blueten zarte haferflocken',
      'bluetenzarte haferflocken',
      'zarte haferflocken',
      'kernige haferflocken',
      'haferflocken kernig',
    ],
    'tomaten': ['dattelcherrytomaten', 'cherry tomaten', 'datteltomaten'],
    'passierte tomaten': ['tomaten passiert', 'passata', 'passata di pomodoro'],
    'aepfel': [
      'aepfel rot',
      'aepfel pinova',
      'tafelaepfel sorte elstar',
      'tafelaepfel',
    ],
    'zwiebeln': ['zwiebeln aus baden wuerttemberg'],
    'rote zwiebeln': ['heimische rote zwiebeln', 'rote zwiebel'],
    'paprika': ['paprika mix'],
    'honig': ['bluetenhonig'],
    'rapsoel': ['reines rapsoel'],
    'olivenoel': ['natives olivenoel extra', 'olivenoel nativ extra'],
    'sesamoel': ['olio di sesamo'],
    'sojasauce': ['soja sauce shoyu', 'sojasosse', 'soja sauce'],
    'ketchup': ['tomatenketchup', 'heinz ketchup'],
    'mandeln': ['mandeln natur', 'mandeln ganze kerne'],
    'walnuesse': ['walnusskerne'],
    'cashewkerne': ['cashews', 'cashew nuts'],
    'gouda': [
      'gouda jung',
      'kaese gouda jung',
      'gouda mittelalt',
      'gouda in scheiben',
    ],
    'emmentaler': ['emmentaler in scheiben'],
    'edamer': ['edamer in scheiben'],
    'reisnudeln': ['gua thai reisnudeln'],
    'basmatireis': ['basmati reis'],
    'penne': ['mini penne rigate', 'penne rigate'],
    'makkaroni': ['maccheroni'],
    'weizenmehl': ['weizenmehl type 405', 'weizenmehl 405'],
    'zucker': ['raffinade zucker', 'raffinadezucker'],
    'zimt': ['zimt gemahlen', 'gemahlener zimt'],
    'zartbitterschokolade': ['zartbitter schokolade'],
    'mais': ['zuckermais'],
    'thunfisch im eigenen saft': ['thunfisch filets in eigenem saft'],
    'balsamico': ['aceto balsamico', 'balsamico essig'],
    'orangensaft': ['o saft'],
    'radieschen': ['radieschen aus italien'],
    'skyr': ['skyr natur'],
  };
  static final _lookup = {
    for (final e in _aliases.entries)
      for (final name in e.value) name: e.key,
  };
  static String canonical(String label) {
    final raw = label
        .toLowerCase()
        .replaceAll('è', 'e')
        .replaceAll('é', 'e')
        .replaceAll('î', 'i')
        .replaceFirst(RegExp(r'\s+\d+(?:[.,]\d+)?\s*(?:kg|g|ml|l)$'), '')
        .replaceFirst(RegExp(r'[, ]+\d+(?:[.,]\d+)?\s*%\s*(?:fett)?\s*$'), '');
    var n = productKey(raw)
        .replaceFirst(
          RegExp(
            r'^(?:(?:rewe beste wahl|gut guenstig|rewe|edeka|hofgut|ja|bio) )+',
          ),
          '',
        )
        .replaceFirst(RegExp(r' (?:bio|kl i|kl ii)$'), '');
    if (RegExp(r'^(spaghetti|maccheroni) (?:no|n) \d+$').hasMatch(n))
      n = n.split(' ').first;
    return _lookup[n] ?? productKey(productFamily(n) ?? n);
  }

  /// Only the generic request can use a price for a more specific product.
  static const broader = {
    'spaghetti': 'nudeln',
    'penne': 'nudeln',
    'fusilli': 'nudeln',
    'makkaroni': 'nudeln',
    'basmatireis': 'reis',
    'langkornreis': 'reis',
    'weizenmehl': 'mehl',
    'naturjoghurt': 'joghurt',
    'magerquark': 'quark',
    'rote linsen': 'linsen',
    'braune linsen': 'linsen',
    'rote zwiebeln': 'zwiebeln',
  };
}
