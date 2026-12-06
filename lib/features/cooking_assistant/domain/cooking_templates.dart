import '../../recipes/domain/recipe.dart';
import 'cooking_conversation.dart';
import 'ingredient_vocabulary.dart';

/// Deliberately small recipe building blocks with fixed quantities and methods.
/// These are editable ideas, never catalog entries with reviewed dietary data.
class CookingTemplates {
  CookingTemplates(this.vocabulary, this.catalog);
  final IngredientVocabulary vocabulary;
  final List<Recipe> catalog;
  IngredientAmount ingredient(String key, double amount, String unit) {
    final matches = catalog
        .expand((r) => r.ingredients)
        .where((i) => vocabulary.find(i.name, fuzzy: false).contains(key));
    final ids = matches.map((i) => i.ingredientId).toSet();
    return IngredientAmount(
      ids.length == 1 ? ids.single : 'assistant-ingredient:$key',
      vocabulary.labels[key] ?? key,
      amount,
      unit,
    );
  }

  List<CookingSuggestion> create(CookingRequest request) {
    final staple = [
      'kartoffel',
      'nudel',
      'reis',
    ].where(request.wanted.contains).firstOrNull;
    if (staple == null) return [];
    final veg =
        request.wanted
            .where(
              {
                'tomate',
                'paprika',
                'brokkoli',
                'zucchini',
                'spinat',
                'karotte',
                'pilz',
                'erbse',
                'mais',
              }.contains,
            )
            .toList()
          ..sort();
    if (veg.isEmpty) {
      final fallback = [
        'karotte',
        'zucchini',
        'tomate',
      ].where((v) => !request.missing.contains(v)).firstOrNull;
      if (fallback != null) veg.add(fallback);
    }
    final p = request.portions.toDouble();
    final name = vocabulary.labels[staple]!;
    final baseQuantity = staple == 'kartoffel' ? 250.0 : 90.0;
    final oil = !request.missing.contains('oel');
    final common = [
      ingredient(staple, baseQuantity * p, 'g'),
      for (final v in veg) ingredient(v, 150 * p / veg.length, 'g'),
      if (oil) ingredient('oel', 10 * p, 'ml'),
      if (!request.missing.contains('salz')) ingredient('salz', 1 * p, 'g'),
    ];
    final vegetableNames = veg.map((v) => vocabulary.labels[v]).join(' und ');
    Recipe make(
      String kind,
      String title,
      int minutes,
      List<String> steps, {
      double water = 0,
    }) => Recipe(
      id: 'assistant-template-$staple-$kind-${veg.join('-')}-${request.portions}',
      name: title,
      minutes: minutes,
      servings: request.portions,
      categories: {
        'main',
        'vegan',
        if (staple == 'kartoffel') 'potato',
        if (staple == 'reis') 'rice',
        if (staple == 'nudel') 'pasta',
      },
      ingredients: [
        ...common,
        if (water > 0) ingredient('wasser', water * p, 'ml'),
      ],
      steps: steps,
    );
    final pan = make(
      'pan',
      '${const {'kartoffel': 'Kartoffel', 'nudel': 'Nudel', 'reis': 'Reis'}[staple]}-Gemüse-Pfanne',
      staple == 'kartoffel'
          ? 30
          : staple == 'reis'
          ? 25
          : 20,
      [
        if (staple == 'kartoffel')
          'Kartoffeln waschen, schälen und in etwa 1 cm große Würfel schneiden. In Wasser 10–12 Minuten vorgaren und abgießen.'
        else if (staple == 'reis')
          'Reis nach Packungsangabe in Wasser garen und anschließend abgießen.'
        else
          'Nudeln nach Packungsangabe in Wasser bissfest kochen. Etwas Kochwasser auffangen und die Nudeln abgießen.',
        if (veg.isNotEmpty)
          '$vegetableNames waschen, gegebenenfalls putzen und klein schneiden.',
        if (veg.isNotEmpty)
          oil
              ? 'Öl in einer Pfanne erhitzen. Das vorbereitete Gemüse darin 8–12 Minuten garen; bei Bedarf etwas Wasser zugeben.'
              : 'Das Gemüse mit etwas Wasser in einer beschichteten Pfanne 8–12 Minuten dünsten. Bei Bedarf Wasser nachgeben.',
        'Die gegarten $name unterheben und alles gründlich erhitzen.${request.missing.contains('salz') ? '' : ' Mit dem Salz abschmecken.'}',
      ],
      water: staple == 'reis'
          ? 180
          : staple == 'nudel'
          ? 1000
          : 500,
    );
    final recipes = <Recipe>[pan];
    if (staple == 'kartoffel' && !request.missing.contains('wasser')) {
      recipes.add(
        make('soup', 'Kartoffel-Gemüse-Suppe', 30, [
          'Kartoffeln und Gemüse waschen, putzen und in kleine Würfel schneiden.',
          oil
              ? 'Öl in einem Topf erhitzen und das Gemüse kurz darin anschwitzen.'
              : 'Das Gemüse mit einem kleinen Teil des Wassers in den Topf geben.',
          'Kartoffeln und das restliche Wasser hinzufügen. Aufkochen und etwa 20 Minuten sanft köcheln, bis die Kartoffeln weich sind.',
          'Nach Wunsch einen Teil der Suppe pürieren.${request.missing.contains('salz') ? '' : ' Mit Salz abschmecken.'}',
        ], water: 350),
      );
      if (oil) {
        recipes.add(
          make('oven', 'Kartoffeln mit Ofengemüse', 45, [
            'Backofen auf 200 °C Ober-/Unterhitze vorheizen.',
            'Kartoffeln und Gemüse waschen und in gleichmäßig kleine Stücke schneiden.',
            'Mit dem Öl${request.missing.contains('salz') ? '' : ' und Salz'} mischen und auf einem Blech verteilen.',
            'Etwa 30–35 Minuten backen und einmal wenden. Prüfen, ob die Kartoffeln weich sind; bei Bedarf länger backen.',
          ]),
        );
      }
    }
    return [
      for (final recipe in recipes)
        CookingSuggestion(
          recipe,
          kind: 'template',
          source: 'Aus festen Kochregeln zusammengestellt. Zutaten, Mengen und Zubereitung vor dem Speichern prüfen.',
        ),
    ];
  }

  CookingSuggestion? withoutMilk(
    Recipe recipe,
    CookingRequest request,
    List<Map<String, dynamic>> pantry,
  ) {
    if (!request.missing.contains('milch') ||
        !vocabulary.contains(recipe, 'milch')) {
      return null;
    }
    final oatAvailable =
        !request.missing.contains('haferdrink') &&
        (request.wanted.contains('haferdrink') ||
            pantry.any(
              (p) => vocabulary
                  .find(p['name'] as String? ?? '', fuzzy: false)
                  .contains('haferdrink'),
            ));
    final wateryDish = RegExp(r'suppe|pueree|püree')
        .hasMatch(cookingWords(recipe.name));
    if (!oatAvailable && !wateryDish) return null;
    if (!oatAvailable && request.missing.contains('wasser')) return null;
    final key = oatAvailable ? 'haferdrink' : 'wasser';
    final replacement = oatAvailable ? 'Haferdrink' : 'warmes Wasser';
    final milkWords = RegExp(
      r'\b(?:milch|vollmilch|kuhmilch)\b',
      caseSensitive: false,
    );
    return CookingSuggestion(
      Recipe(
        id: 'assistant-variant-${recipe.id}-$key',
        name: '${recipe.name} ohne Milch',
        minutes: recipe.minutes,
        servings: recipe.servings,
        categories: recipe.categories,
        ingredients: [
          for (final i in recipe.ingredients)
            if (vocabulary.find(i.name, fuzzy: false).contains('milch'))
              IngredientAmount(
                ingredient(key, 1, i.unit).ingredientId,
                vocabulary.labels[key]!,
                i.quantity,
                i.unit,
                stepKey: i.referenceKey,
              )
            else
              i,
        ],
        steps: [
          for (final step in recipe.steps)
            step.replaceAll(milkWords, replacement),
          'Flüssigkeit nach und nach zugeben und die gewünschte Konsistenz prüfen.',
        ],
      ),
      kind: 'variant',
      source:
          'Variante von „${recipe.name}“: Milch durch $replacement ersetzt. Konsistenz und Eignung prüfen.',
    );
  }
}
