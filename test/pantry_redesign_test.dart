import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'package:kochmaster/features/meal_planning/domain/pantry_item.dart';

import 'scroll_helpers.dart';
import 'account_household_test.dart' as account;

const _frozenName = 'Erbsen mit extra langem Namen aus dem Gefrierfach';
const _recipes = [
  Recipe(
    id: 'spinach-rice',
    name: 'Spinat-Reis',
    minutes: 20,
    servings: 2,
    ingredients: [
      IngredientAmount('rice', 'Reis', 200, 'g'),
      IngredientAmount('spinach', 'Spinat', 100, 'g'),
    ],
    steps: ['Reis garen.'],
  ),
  Recipe(
    id: 'pepper-rice',
    name: 'Paprikareis',
    minutes: 25,
    servings: 2,
    ingredients: [
      IngredientAmount('rice', 'Reis', 200, 'g'),
      IngredientAmount('pepper', 'Paprika', 200, 'g'),
    ],
    steps: ['Reis garen.'],
  ),
];

List<Map<String, dynamic>> _stock() => [
  {
    'ingredientId': 'spinach',
    'name': 'Spinat',
    'amount': '200 g',
    'location': 'Kühlschrank',
    'expires': DateTime.now()
        .add(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10),
  },
  {
    'ingredientId': 'rice',
    'name': 'Reis',
    'amount': '0,4 kg',
    'location': 'Trocken',
  },
  {
    'ingredientId': 'peas',
    'name': _frozenName,
    'amount': '300 g',
    'location': 'Gefrierfach',
  },
  {
    'ingredientId': 'carrot',
    'name': 'Karotten',
    'amount': '1 kg',
    'location': 'Keller',
  },
];

Future<void> _open(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  bool dark = false,
  bool empty = false,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  writeSession(
    'mise-preferences-guest',
    jsonEncode({'pantry': empty ? [] : _stock()}),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const PlanningPage(recipes: _recipes, isDemo: true),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Vorrat'));
  await tester.pumpAndSettle();
}

List<dynamic> _savedStock() =>
    (jsonDecode(readSession('mise-preferences-guest')!) as Map)['pantry']
        as List;

void main() {
  test('Expiry groups use calendar days across time changes', () {
    expect(
      PantryItem.fromJson({'expires': '2026-03-30'})
          .daysUntilDue(DateTime(2026, 3, 29, 23)),
      1,
    );
    expect([null, -1, 0, 1, 3, 4, 7, 8].map(ExpiryGroup.fromDays), [
      ExpiryGroup.missing,
      ExpiryGroup.past,
      ExpiryGroup.today,
      ExpiryGroup.soon,
      ExpiryGroup.soon,
      ExpiryGroup.week,
      ExpiryGroup.week,
      ExpiryGroup.later,
    ]);
  });
  testWidgets(
    'Expiry management saves and clears a date without changing stock',
    (tester) async {
      await _open(tester, width: 320, scale: 1.6, dark: true);
      Future<void> tap(Finder f) async {
        await reveal(tester, f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Haltbarkeit verwalten'));
      await tap(find.text('Reis'));
      await tester.tap(find.text('Heute').last);
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Heute · 1'), delta: -150);
      expect(find.text('Heute · 1'), findsOneWidget);
      expect(_savedStock()[1]['expires'], isNotNull);
      await tap(find.text('Reis'));
      await tester.tap(find.text('Datum entfernen'));
      await tester.pumpAndSettle();
      expect(_savedStock()[1]['expires'], isNull);
      expect(_savedStock()[1]['amount'], '0,4 kg');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home opens urgent leftovers with dates', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Start').last);
    await tester.pumpAndSettle();
    final shortcut = find.byKey(const ValueKey('home-use-leftovers'));
    await reveal(tester, shortcut);
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const ValueKey('use-leftovers')))
          .value,
      isTrue,
    );
    final urgent = find.byKey(const ValueKey('cook-filter-urgent'));
    await reveal(tester, urgent);
    expect(tester.widget<FilterChip>(urgent).selected, isTrue);
    await reveal(tester, find.text('Spinat · morgen'));
    expect(tester.takeException(), isNull);
  });
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Cooking results and filters adapt at $width', (tester) async {
      await _open(
        tester,
        width: width,
        scale: width == 390 ? 1 : 1.6,
        dark: width == 320,
      );
      await tester.tap(find.byKey(const ValueKey('pantry-cook')));
      await tester.pumpAndSettle();
      final leftovers = find.byKey(const ValueKey('use-leftovers'));
      await reveal(tester, leftovers);
      await tester.tap(leftovers);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(leftovers).value, isTrue);
      await tester.tap(leftovers);
      await tester.pumpAndSettle();
      final ready = find.byKey(const ValueKey('cook-filter-ready'));
      await reveal(tester, ready);
      expect(find.text('Sofort kochbar · 1'), findsOneWidget);
      await tester.tap(ready);
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Jetzt kochen'));
      expect(find.text('Paprikareis'), findsNothing);
      expect(find.text('Bald verbrauchen · Spinat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'Home opens pantry cooking and preserves filtered results on return',
    (tester) async {
      await _open(tester);
      await tester.tap(find.text('Start').last);
      await tester.pumpAndSettle();
      final shortcut = find.byKey(const ValueKey('home-pantry-cooking'));
      await reveal(tester, shortcut);
      await tester.tap(shortcut);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zutaten bevorzugen'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Spinat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mehr Portionen'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Rezept ansehen'));
      await tester.tap(find.text('Rezept ansehen'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text('3')).semanticsLabel, '3 Portionen');
      await tester.tap(find.widgetWithText(TextButton, 'Vorrat'));
      await tester.pumpAndSettle();
      expect(find.text('3 Personen'), findsOneWidget);
      expect(find.text('Bevorzugt · 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Consumed stock and undo persist in the active household', (
    tester,
  ) async {
    final backend = account.AccountBackend();
    backend.documents[account.accountA] = {
      'revision': 1,
      'data': {'activeHouseholdId': account.householdId, 'pantry': []},
    };
    backend.shared['pantry'] = [
      {
        'ingredientId': 'rice',
        'name': 'Reis',
        'amount': '200 g',
        'location': 'Trocken',
      },
    ];
    final client = (await tester.runAsync(
      () async => backend.client(account.accountA),
    ))!;
    await tester.runAsync(() => account.login(client));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    });
    await tester.pumpWidget(account.planning(client));
    await account.settleAccount(tester);
    await tester.tap(find.text('Vorrat').last);
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Reis'));
    await tester.tap(find.text('Reis'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Verbraucht'));
    await tester.tap(find.text('Verbraucht'));
    await account.settleAccount(tester);
    expect(backend.shared['pantry'], isEmpty);
    await tester.tap(find.text('Rückgängig'));
    await account.settleAccount(tester);
    expect((backend.shared['pantry'] as List).single['amount'], '200 g');
    expect(backend.documents[account.accountA]!['data']['pantry'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets('Pantry actions work with large text at $width, dark=$dark', (
        tester,
      ) async {
        await _open(tester, width: width, scale: 1.6, dark: dark);
        final urgent = find.byKey(const ValueKey('pantry-urgent'));
        expect(urgent, findsOneWidget);
        expect(find.text('Bald verbrauchen').hitTestable(), findsOneWidget);
        final add = find.byKey(const ValueKey('pantry-add-item'));
        expect(add.hitTestable(), findsOneWidget);
        expect(
          tester.getRect(add).bottom,
          lessThan(
            tester
                .getRect(
                  find.byKey(const ValueKey('bottom-navigation-surface')),
                )
                .top,
          ),
        );
        final freezer = find.widgetWithText(ChoiceChip, 'Gefrierfach');
        await reveal(tester, freezer);
        await tester.tap(freezer);
        await tester.pumpAndSettle();
        final amount = find.byTooltip('Menge ändern: $_frozenName');
        await reveal(tester, amount);
        await tester.tap(amount);
        await tester.pumpAndSettle();
        final input = find.byKey(const ValueKey('pantry-amount-input'));
        await tester.enterText(input, '0 g');
        await tester.tap(find.text('Speichern'));
        await tester.pumpAndSettle();
        expect(
          find.text('Bitte eine positive Menge eingeben, z. B. 250 g.'),
          findsOneWidget,
        );
        await tester.enterText(input, '150 g');
        await tester.tap(find.text('Speichern'));
        await tester.pumpAndSettle();
        expect(
          _savedStock().singleWhere(
            (item) => item['ingredientId'] == 'peas',
          )['amount'],
          '150 g',
        );
        await reveal(tester, find.text(_frozenName));
        await tester.tap(find.text(_frozenName));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('Verbraucht'));
        await tester.tap(find.text('Verbraucht'));
        await tester.pumpAndSettle();
        expect(
          _savedStock().where((item) => item['ingredientId'] == 'peas'),
          isEmpty,
        );
        await tester.tap(find.text('Rückgängig'));
        await tester.pumpAndSettle();
        expect(
          _savedStock().singleWhere(
            (item) => item['ingredientId'] == 'peas',
          )['amount'],
          '150 g',
        );
        expect(add.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'Empty pantry adds a frozen ingredient through the manual action',
    (tester) async {
      await _open(tester, empty: true);
      expect(find.text('Was hast du zu Hause?'), findsOneWidget);
      await tester.tap(find.text('Artikel manuell hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Lebensmittel'),
        'Erbsen',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Erbsen, tiefgekühlt'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Menge'),
        '500 g',
      );
      await reveal(tester, find.text('Gefrierfach').last);
      await tester.tap(find.text('Gefrierfach').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(_savedStock().single['location'], 'Gefrierfach');
      await reveal(tester, find.text('Erbsen, tiefgekühlt'));
      expect(find.text('500 g'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Pantry recipes show exact missing quantities and open cooking', (
    tester,
  ) async {
    await _open(tester);
    await tester.tap(find.byKey(const ValueKey('pantry-cook')));
    await tester.pumpAndSettle();
    expect(find.text('Damit kannst du kochen'), findsOneWidget);
    expect(find.byKey(const ValueKey('pantry-add-item')), findsOneWidget);
    await reveal(tester, find.text('200 g Paprika'));
    expect(find.text('1 von 2 Zutaten vollständig da'), findsOneWidget);
    await tester.tap(find.text('Fehlende Zutaten zur Einkaufsliste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fehlende Zutaten zur Einkaufsliste'));
    await tester.pumpAndSettle();
    final stored = jsonDecode(readSession('mise-preferences-guest')!) as Map;
    final extras = stored['pantryShoppingItems'] as List;
    expect(extras, hasLength(1));
    expect(extras.single['ingredient_id'], 'pepper');
    expect(extras.single['quantity'], 200);
    await reveal(tester, find.text('Jetzt kochen'));
    await tester.tap(find.text('Jetzt kochen'));
    await tester.pumpAndSettle();
    expect(find.text('Spinat-Reis'), findsWidgets);
    expect(find.text('Zeit zu kochen.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Legacy storage remains visible and editable', (tester) async {
    await _open(tester);
    await reveal(tester, find.text('Karotten'));
    await tester.tap(find.text('Karotten'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Lebensmittel bearbeiten'));
    await tester.tap(find.text('Lebensmittel bearbeiten'));
    await tester.pumpAndSettle();
    expect(find.text('Lebensmittel bearbeiten'), findsOneWidget);
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(
      _savedStock().singleWhere(
        (item) => item['ingredientId'] == 'carrot',
      )['location'],
      'Keller',
    );
    expect(tester.takeException(), isNull);
  });
}
