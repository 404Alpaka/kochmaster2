import 'package:kochmaster/features/meal_planning/domain/receipt_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/pantry_recipe_matcher.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/ingredient_dictionary.dart';
import 'package:kochmaster/features/shopping/domain/grocery_catalog.dart';
import 'package:kochmaster/features/account_data/data/account_data_repository.dart';

void main() {
  test(
    'Unclear products stay unchecked and weighed produce retains its weight',
    () {
      final parsed = parseReceipt(
        'REWE\nNATUR 4,58 B\n2 Stk x 2,29\nBANANE CHIQUITA 1,33 B\n0,666 kg x 1,99 EUR/kg\nSUMME 5,91',
      );
      expect(parsed.items.first['selected'], isFalse);
      expect(parsed.items.last['amount'], '0,666 kg');
      expect(parsed.items.last['selected'], isTrue);
    },
  );
  const ingredients = {
    'beef': 'Rinderhackfleisch, roh',
    'mix': 'Hackfleisch aus Rind und Schwein, roh',
    'pork': 'Schweinehackfleisch',
    'generic': 'Hackfleisch',
    'tomato': 'Tomaten',
    'cream': 'Sahne',
    'butter': 'Butter',
    'raspberry': 'Himbeeren',
    'banana': 'Banane',
    'milk': 'Milch',
    'kiwi': 'Kiwi',
  };
  final dictionary = IngredientDictionary(ingredients);
  test('REWE labels link to actual recipe IDs, including brand and size', () {
    for (final e in {
      'RD-HACKFLEISCH': 'beef',
      'RD. HACK': 'beef',
      'Rindergehacktes': 'beef',
      'REWE Bio Rinderhack 500g': 'beef',
      'Hackfleisch gemischt': 'mix',
      'SCHW.HACKFLEISCH': 'pork',
      'Hackfleisch': 'generic',
      'TOMATE MINI RIS': 'tomato',
      'JA! SCHLAGSAHNE': 'cream',
      'IRISCHE BUTTER': 'butter',
      'HIMBEERE': 'raspberry',
      'HIMBEEREN': 'raspberry',
      'BANANE CHIQUITA': 'banana',
      'KIWI GRUEN': 'kiwi',
      'JA! H-MILCH 1,5%': 'milk',
    }.entries) {
      expect(dictionary.resolve(e.key), e.value, reason: e.key);
    }
  });
  test(
    'Do not silently correct spelling, ambiguous IDs or processed products',
    () {
      for (final text in [
        'NATUR',
        'Rinderhackflrisch',
        'Tomatensuppe',
        'Hafermilch',
        'Veganes Hackfleisch',
        'Hackfleisch Gewürz',
        'SHOT INGWER',
        'Kräuterbutter',
      ]) {
        expect(dictionary.resolve(text), isNull, reason: text);
      }
      expect(dictionary.suggest('Rinderhackflrisch'), 'beef');
      expect(
        suggestProducts(
          'Rinderhackflrisch',
          ingredients: ingredients,
        ).first.ingredientId,
        'beef',
      );
      expect(
        IngredientDictionary({...ingredients, 'extra': 'Tomaten'})
            .resolve('TOMATE MINI RIS'),
        isNull,
      );
      expect(
        IngredientDictionary({'x': 'Rinderhackfleisch, roh'})
            .resolve('Hackfleisch'),
        isNull,
      );
    },
  );
  test('Explicit package contents only, no double scaling', () {
    expect(receiptWeight('RD-HACK 500G', '2 Packungen'), '1000 g');
    expect(receiptWeight('Butter 250 g', '1 Packung'), '250 g');
    expect(receiptWeight('RD-HACK 500G', '0,666 kg'), isNull);
    expect(receiptWeight('Milch 2 x 500 ml', '1 Packung'), isNull);
    expect(receiptWeight('Tomaten ca. 140g', '1 Packung'), isNull);
    expect(receiptWeight('Hack 200 – 300 g', '1 Packung'), isNull);
    expect(receiptWeight('NATUR', '2 Packungen'), isNull);
  });
  test('Old stock resolves to beef or generic, mixed remains a suggestion', () {
    Recipe recipe(String id, [bool both = false]) => Recipe(
      id: id,
      name: id,
      minutes: 20,
      servings: 2,
      steps: const ['Kochen'],
      ingredients: [
        IngredientAmount(id, ingredients[id]!, 300, 'g'),
        if (both) const IngredientAmount('generic', 'Hackfleisch', 300, 'g'),
      ],
    );
    final results = const PantryRecipeMatcher().match(
      recipes: [
        recipe('beef'),
        recipe('mix'),
        recipe('generic'),
        recipe('pork'),
        recipe('beef', true),
      ],
      pantry: [
        {'name': 'RD-HACKFLEISCH', 'amount': '0,5 kg'},
      ],
      portions: 2,
    );
    expect(
      results.where((r) => r.immediatelyCookable).map((r) => r.recipe.id),
      unorderedEquals(['generic', 'beef']),
    );
    expect(
      results
          .singleWhere((r) => r.recipe.id == 'mix')
          .matches
          .single
          .alternative,
      'Rinderhackfleisch',
    );
    expect(
      results
          .singleWhere((r) => r.recipe.id == 'pork')
          .matches
          .single
          .alternative,
      isNull,
    );
    expect(
      results
          .singleWhere((r) => r.requiredCount == 2)
          .matches
          .last
          .missingQuantity,
      100,
    );
  });
  test('Mappings remain private even for a shared pantry', () {
    final data = {
      'productMappings': {'key': 'tomato'},
      'pantry': [],
    };
    expect(sharedAccountData(data).containsKey('productMappings'), isFalse);
    expect(
      privateAccountData(data, {}, householdActive: true)['productMappings'],
      data['productMappings'],
    );
  });
}
