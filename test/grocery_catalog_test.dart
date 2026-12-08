import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/shopping/domain/grocery_catalog.dart';

void main() {
  const ingredients = {
    'tomato': 'Tomaten',
    'chickpeas': 'Kichererbsen, gekocht und abgetropft',
    'peas': 'Erbsen, tiefgekühlt',
  };
  const units = {'tomato': 'g', 'chickpeas': 'g', 'peas': 'g'};

  test('Rezeptzutaten stehen vor allgemeinen Produkten', () {
    final result = suggestProducts(
      'kicher',
      ingredients: ingredients,
      ingredientUnits: units,
    );
    expect(result.first.name, 'Kichererbsen, gekocht und abgetropft');
    expect(result.first.ingredientId, 'chickpeas');
    expect(result.first.unit, 'g');
    expect(result.map((s) => s.name), contains('Kichererbsen'));
  });

  test('Treffer ohne Umlaut und mitten im Namen', () {
    expect(
      suggestProducts('kase').map((s) => s.name),
      containsAll(['Frischkäse']),
    );
    expect(
      suggestProducts('erbsen', ingredients: ingredients).first.name,
      'Erbsen, tiefgekühlt',
    );
  });

  test('Leere Eingabe liefert keine Vorschläge', () {
    expect(suggestProducts('  '), isEmpty);
  });

  test('Getippte Namen werden eindeutig einer Zutat zugeordnet', () {
    expect(matchingIngredientId('tomaten', ingredients), 'tomato');
    expect(matchingIngredientId('Gurke', ingredients), isNull);
  });

  test('Nur vollständige Katalognamen werden als bekannt akzeptiert', () {
    expect(isKnownProduct('Tomaten', ingredients: ingredients), isTrue);
    expect(isKnownProduct('Gurke', ingredients: ingredients), isTrue);
    expect(isKnownProduct('Tmate', ingredients: ingredients), isFalse);
    expect(isKnownProduct('unbekanntes Produkt'), isFalse);
  });

  test('Mengen werden in Zahl und Einheit zerlegt', () {
    expect(splitAmountText('500 g'), ('500', 'g'));
    expect(splitAmountText('1,5 kg'), ('1,5', 'kg'));
    expect(splitAmountText('2 Dosen'), ('2', 'Dose'));
    expect(splitAmountText('3 Stk'), ('3', 'Stück'));
    expect(splitAmountText('250'), ('250', ''));
    expect(splitAmountText('etwas'), isNull);
  });
}
