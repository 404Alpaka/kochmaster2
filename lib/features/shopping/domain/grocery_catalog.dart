import '../../../core/quantities.dart';
import 'ingredient_dictionary.dart';

/// Einheiten, die Vorrat, Einkaufsliste und Rezepte gemeinsam verstehen.
///
/// g/kg, ml/l und Stück werden beim Abgleich ineinander umgerechnet
/// (siehe `normalizeQuantity`). Packung, Dose, Bund und Glas sind bewusst
/// eigene Einheiten: Sie werden nur mit der gleichen Einheit verrechnet.
const commonQuantityUnits = [
  'g',
  'kg',
  'ml',
  'l',
  'Stück',
  'Packung',
  'Dose',
  'Bund',
  'Glas',
];

/// Ein Vorschlag beim Eintippen eines Produkts.
class ProductSuggestion {
  const ProductSuggestion(this.name, {this.ingredientId, this.unit});

  final String name;

  /// Gesetzt, wenn der Vorschlag eine Rezeptzutat ist. Dann gleichen
  /// Wochenplan, Vorrat und Einkaufsliste das Produkt sicher ab.
  final String? ingredientId;

  /// Übliche Einheit für dieses Produkt, falls bekannt.
  final String? unit;
}

/// Häufige Lebensmittel und Haushaltsartikel mit ihrer üblichen Einheit.
/// Ergänzt die Zutaten aus dem Rezeptkatalog um Dinge, die oft im Vorrat
/// oder auf der Einkaufsliste stehen, aber selten in Rezepten vorkommen.
final commonGroceries = Map<String, String>.unmodifiable({
  for (final product in foodCatalog.values) product.name: product.unit,
  // Keep the buying units of established shopping suggestions.
  ..._shoppingUnits,
});

const _shoppingUnits = <String, String>{
  // Gemüse & Obst
  'Tomaten': 'g',
  'Cherrytomaten': 'g',
  'Gurke': 'Stück',
  'Paprika': 'Stück',
  'Zucchini': 'Stück',
  'Aubergine': 'Stück',
  'Brokkoli': 'g',
  'Blumenkohl': 'Stück',
  'Karotten': 'g',
  'Zwiebel': 'Stück',
  'Rote Zwiebel': 'Stück',
  'Knoblauchzehe': 'Stück',
  'Kartoffeln': 'g',
  'Süßkartoffel': 'g',
  'Spinat': 'g',
  'Babyspinat': 'g',
  'Salat': 'Stück',
  'Champignons': 'g',
  'Lauch': 'Stück',
  'Frühlingszwiebeln': 'Bund',
  'Petersilie': 'Bund',
  'Basilikum': 'Bund',
  'Schnittlauch': 'Bund',
  'Ingwer': 'g',
  'Avocado': 'Stück',
  'Zitrone': 'Stück',
  'Limette': 'Stück',
  'Äpfel': 'Stück',
  'Bananen': 'Stück',
  'Orangen': 'Stück',
  'Beeren': 'g',
  'Weintrauben': 'g',
  // Kühlregal
  'Milch': 'l',
  'Hafermilch': 'l',
  'Butter': 'g',
  'Sahne': 'ml',
  'Schmand': 'g',
  'Crème fraîche': 'g',
  'Naturjoghurt': 'g',
  'Magerquark': 'g',
  'Frischkäse': 'g',
  'Mozzarella': 'g',
  'Feta': 'g',
  'Geriebener Gouda': 'g',
  'Parmesan': 'g',
  'Eier': 'Stück',
  'Naturtofu': 'g',
  // Fleisch & Fisch
  'Hähnchenbrust': 'g',
  'Hackfleisch': 'g',
  'Lachs': 'g',
  'Speck': 'g',
  // Backwaren
  'Brot': 'Stück',
  'Vollkornbrot': 'g',
  'Brötchen': 'Stück',
  'Toastbrot': 'Packung',
  'Weizenmehl': 'g',
  // Vorratsschrank
  'Reis': 'g',
  'Basmatireis': 'g',
  'Nudeln': 'g',
  'Spaghetti': 'g',
  'Couscous': 'g',
  'Bulgur': 'g',
  'Haferflocken': 'g',
  'Rote Linsen': 'g',
  'Kichererbsen': 'g',
  'Kidneybohnen': 'g',
  'Mais': 'g',
  'Passierte Tomaten': 'g',
  'Gehackte Tomaten': 'g',
  'Tomatenmark': 'g',
  'Kokosmilch': 'ml',
  'Gemüsebrühe': 'ml',
  'Olivenöl': 'ml',
  'Rapsöl': 'ml',
  'Essig': 'ml',
  'Sojasauce': 'ml',
  'Senf': 'g',
  'Honig': 'g',
  'Zucker': 'g',
  'Salz': 'g',
  'Pfeffer': 'g',
  'Currypulver': 'g',
  'Paprikapulver': 'g',
  'Zimt': 'g',
  'Backpulver': 'Packung',
  'Hefe': 'Packung',
  'Nüsse': 'g',
  'Müsli': 'g',
  'Kaffee': 'g',
  'Tee': 'Packung',
  // Tiefkühl
  'Erbsen, tiefgekühlt': 'g',
  'Spinat, tiefgekühlt': 'g',
  'Beeren, tiefgekühlt': 'g',
  // Getränke
  'Wasser': 'l',
  'Orangensaft': 'l',
  // Haushalt
  'Toilettenpapier': 'Packung',
  'Küchenrolle': 'Packung',
  'Spülmittel': 'Stück',
  'Müllbeutel': 'Packung',
};

String _fold(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('ä', 'a')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ß', 'ss');

String? matchingIngredientId(String name, Map<String, String> ingredients) =>
    IngredientDictionary(ingredients).resolve(name);

/// Prüft, ob ein Name genau einem Lebensmittel aus Rezeptkatalog oder
/// Lebensmitteldatenbank entspricht. Freitext und Tippfehler werden abgewiesen.
bool isKnownProduct(String name, {Map<String, String> ingredients = const {}}) {
  final key = _fold(name);
  if (key.isEmpty) return false;
  if (foodProduct(name) != null ||
      matchingIngredientId(name, ingredients) != null) {
    return true;
  }
  return commonGroceries.keys.any((entry) => _fold(entry) == key);
}

/// Vorschläge für ein eingetipptes Produkt.
///
/// [ingredients] sind die Rezeptzutaten (ID → Name), [ingredientUnits]
/// ihre in Rezepten übliche Einheit. Rezeptzutaten stehen vor allgemeinen
/// Produkten, Treffer am Wortanfang vor Treffern mitten im Wort.
List<ProductSuggestion> suggestProducts(
  String query, {
  Map<String, String> ingredients = const {},
  Map<String, String> ingredientUnits = const {},
  int limit = 6,
}) {
  final q = _fold(query);
  if (q.isEmpty) return const [];
  final wordStart = RegExp('(^|[ ,(-])${RegExp.escape(q)}');
  int? rank(String name) {
    final value = _fold(name);
    if (value == q) return 0;
    if (value.startsWith(q)) return 1;
    if (wordStart.hasMatch(value)) return 2;
    if (q.length >= 3 && value.contains(q)) return 3;
    return null;
  }

  final dictionary = IngredientDictionary(ingredients);
  final selectedFood = foodProduct(query);
  final suggestion = dictionary.resolve(query) ?? dictionary.suggest(query);
  final ranked = <(int, int, ProductSuggestion)>[];
  final seen = <String>{};
  for (final entry in ingredients.entries) {
    final r = entry.key == suggestion ? -1 : rank(entry.value);
    if (r == null || !seen.add(_fold(entry.value))) continue;
    ranked.add((
      r,
      0,
      ProductSuggestion(
        entry.value,
        ingredientId: entry.key,
        unit:
            commonGroceries[entry.value] ??
            (ingredientUnits[entry.key] == null
                ? null
                : quantityUnit(ingredientUnits[entry.key]!)),
      ),
    ));
  }
  for (final entry in commonGroceries.entries) {
    final food = foodCatalog[productKey(entry.key)];
    final r = selectedFood != null && selectedFood.name == entry.key
        ? 0
        : rank(entry.key) ??
              (food != null &&
                      (_fold(food.category) == q ||
                          _fold(food.parent ?? '') == q)
                  ? 4
                  : null);
    if (r == null || !seen.add(_fold(entry.key))) continue;
    ranked.add((
      r,
      1,
      ProductSuggestion(
        entry.key,
        ingredientId: dictionary.resolve(entry.key),
        unit: entry.value,
      ),
    ));
  }
  ranked.sort((a, b) {
    final byRank = a.$1.compareTo(b.$1);
    if (byRank != 0) return byRank;
    final bySource = a.$2.compareTo(b.$2);
    if (bySource != 0) return bySource;
    return a.$3.name.length.compareTo(b.$3.name.length);
  });
  return [for (final item in ranked.take(limit)) item.$3];
}

/// Zerlegt eine Mengenangabe wie „500 g“, „1,5 kg“ oder „2 Dosen“ in Zahl
/// und Einheit. Fehlt die Einheit, ist sie leer.
(String, String)? splitAmountText(String text) {
  final match = RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*(.*?)\s*$').firstMatch(text);
  if (match == null) return null;
  final unit = match.group(2)!;
  return (match.group(1)!, unit.isEmpty ? '' : quantityUnit(unit));
}
