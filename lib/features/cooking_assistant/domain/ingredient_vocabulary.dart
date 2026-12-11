import '../../recipes/domain/recipe.dart';

String cookingWords(String text) => text
    .toLowerCase()
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('ß', 'ss')
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class IngredientVocabulary {
  IngredientVocabulary(Iterable<Recipe> catalog) {
    for (final entry in _known.entries) {
      labels[entry.key] = entry.value.first;
      for (final alias in entry.value) {
        aliases[cookingWords(alias)] = entry.key;
      }
    }
    for (final ingredient in catalog.expand((r) => r.ingredients)) {
      final name = cookingWords(ingredient.name);
      if (name.isEmpty || aliases.containsKey(name)) continue;
      final known = find(name, fuzzy: false);
      final key = known.isEmpty ? name : known.first;
      aliases[name] = key;
      labels.putIfAbsent(key, () => ingredient.name);
    }
    _ready = true;
  }
  final aliases = <String, String>{};
  final labels = <String, String>{};
  bool _ready = false;
  final _exactCache = <String, Set<String>>{};
  final _recipeIngredients = <Recipe, Set<String>>{};
  static const _known = <String, List<String>>{
    'kartoffel': ['Kartoffeln', 'Kartoffel', 'Erdäpfel'],
    'reis': ['Reis', 'Basmatireis', 'Langkornreis', 'Risottoreis'],
    'nudel': ['Nudeln', 'Nudel', 'Pasta', 'Spaghetti', 'Penne'],
    'milch': ['Milch', 'Kuhmilch', 'Vollmilch'],
    'haferdrink': ['Haferdrink', 'Hafermilch'],
    'kokosmilch': ['Kokosmilch'],
    'tomate': ['Tomaten', 'Tomate', 'Cherrytomaten', 'Dosentomaten'],
    'paprika': ['Paprika', 'Paprikaschote', 'Paprikaschoten'],
    'brokkoli': ['Brokkoli', 'Broccoli'],
    'zucchini': ['Zucchini'],
    'spinat': ['Spinat', 'Blattspinat', 'Babyspinat'],
    'karotte': ['Karotten', 'Karotte', 'Möhren', 'Möhre'],
    'zwiebel': ['Zwiebeln', 'Zwiebel'],
    'knoblauch': ['Knoblauch'],
    'pilz': ['Pilze', 'Pilz', 'Champignons', 'Champignon'],
    'linse': ['Linsen', 'Linse'],
    'kichererbse': ['Kichererbsen', 'Kichererbse'],
    'bohne': ['Bohnen', 'Bohne', 'Kidneybohnen'],
    'erbse': ['Erbsen', 'Erbse'],
    'mais': ['Mais'],
    'tofu': ['Tofu', 'Räuchertofu'],
    'ei': ['Eier', 'Ei'],
    'sahne': ['Sahne', 'Schlagsahne'],
    'kaese': ['Käse', 'Gouda', 'Parmesan', 'Mozzarella', 'Feta'],
    'butter': ['Butter'],
    'joghurt': ['Joghurt', 'Jogurt'],
    'haehnchen': ['Hähnchen', 'Huhn', 'Hühnerfleisch', 'Hähnchenbrust'],
    'fleisch': [
      'Fleisch',
      'Rindfleisch',
      'Schweinefleisch',
      'Hackfleisch',
      'Speck',
      'Schinken',
      'Wurst',
    ],
    'fisch': ['Fisch', 'Lachs', 'Thunfisch'],
    'mehl': ['Mehl', 'Weizenmehl'],
    'oel': ['Öl', 'Olivenöl', 'Rapsöl'],
    'salz': ['Salz'],
    'pfeffer': ['Pfeffer'],
    'wasser': ['Wasser'],
    'milchprodukt': ['Milchprodukte', 'Milchprodukten'],
  };

  Set<String> find(String text, {bool fuzzy = true}) {
    final normalized = cookingWords(text);
    if (!fuzzy && _ready && _exactCache.containsKey(normalized)) {
      return _exactCache[normalized]!;
    }
    final found = <String>{};
    final occupied = <int>{};
    final entries = aliases.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));
    for (final entry in entries) {
      final pattern = RegExp('(?:^| )${RegExp.escape(entry.key)}(?= |\$)');
      for (final match in pattern.allMatches(normalized)) {
        if (occupied.contains(match.end - 1)) continue;
        found.add(entry.value);
        occupied.addAll([for (var i = match.start; i < match.end; i++) i]);
      }
    }
    if (fuzzy) {
      final words = RegExp(r'[a-z]+').allMatches(normalized);
      for (final word in words) {
        if (word.group(0)!.length < 5 || occupied.contains(word.start)) {
          continue;
        }
        final candidates = aliases.entries
            .where(
              (e) =>
                  !e.key.contains(' ') &&
                  e.key.length >= 5 &&
                  _oneEdit(word.group(0)!, e.key),
            )
            .map((e) => e.value)
            .toSet();
        if (candidates.length == 1) found.add(candidates.single);
      }
    }
    if (!fuzzy && _ready) _exactCache[normalized] = Set.unmodifiable(found);
    return found;
  }

  Set<String> ingredientsOf(Recipe recipe) => _recipeIngredients.putIfAbsent(
    recipe,
    () => {for (final i in recipe.ingredients) ...find(i.name, fuzzy: false)},
  );
  bool contains(Recipe recipe, String key) {
    final ingredients = ingredientsOf(recipe);
    if (key == 'milchprodukt') {
      return ingredients.intersection({
        'milch',
        'sahne',
        'kaese',
        'butter',
        'joghurt',
      }).isNotEmpty;
    }
    if (key == 'fleisch') {
      return ingredients.intersection({'fleisch', 'haehnchen'}).isNotEmpty;
    }
    return ingredients.contains(key);
  }

  bool _oneEdit(String a, String b) {
    if (a == b || (a.length - b.length).abs() > 1) return false;
    var i = 0, j = 0, edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (a.length >= b.length) i++;
      if (b.length >= a.length) j++;
    }
    return edits + (a.length - i) + (b.length - j) == 1;
  }
}
