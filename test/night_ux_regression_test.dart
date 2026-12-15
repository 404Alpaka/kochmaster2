import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:material_ui/material_ui.dart';

import 'market_offers_test.dart' show MemoryOffersRepository;
import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  const rice = Recipe(
    id: 'night-rice',
    name: 'Reispfanne',
    minutes: 20,
    servings: 2,
    ingredients: [IngredientAmount('rice', 'Reis', 500, 'g')],
    steps: ['Kochen'],
  );

  Widget app(MemoryWeekStore store) => MaterialApp(
    home: PlanningPage(
      recipes: const [rice],
      isDemo: true,
      store: store,
      offersRepository: MemoryOffersRepository(),
    ),
  );

  testWidgets('Direct access from Start to offers also has price comparison', (
    tester,
  ) async {
    await tester.pumpWidget(app(MemoryWeekStore()));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    try {
      expect(find.bySemanticsLabel('Aktuelle Angebote'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
    final offers = find.byKey(const ValueKey('home-offers'));
    await reveal(tester, offers);
    await tester.tap(offers);
    await tester.pumpAndSettle();
    final compare = find.byKey(const ValueKey('shopping-market-comparison'));
    expect(compare, findsOneWidget);
    await reveal(tester, compare);
    await tester.tap(compare);
    await tester.pumpAndSettle();
    expect(find.text('Wähle mindestens zwei Märkte.'), findsOneWidget);
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    expect(compare, findsOneWidget);
  });

  testWidgets('Shopping remembers the stock switch after restart', (
    tester,
  ) async {
    final store = MemoryWeekStore();
    store.rows[dateKey(mondayOf(DateTime.now()))] = WeeklyPlan(
      meals: {0: PlannedMeal(rice, 2)},
    ).toJson();
    writeSession(
      'mise-preferences-guest',
      jsonEncode({
        'pantry': [
          {'ingredientId': 'rice', 'name': 'Reis', 'amount': '200 g'},
        ],
      }),
    );
    final toggle = find.widgetWithText(
      SwitchListTile,
      'Vorrat berücksichtigen',
    );
    Future<void> goShopping() async {
      await tester.tap(find.text('Einkauf').last);
      await tester.pumpAndSettle();
      await reveal(tester, toggle);
    }

    await tester.pumpWidget(app(store));
    await tester.pumpAndSettle();
    await goShopping();
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    await LocalStore.instance.flush();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(store));
    await tester.pumpAndSettle();
    await goShopping();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    final tile = find.widgetWithText(CheckboxListTile, 'Reis');
    await reveal(tester, tile);
    expect(
      find.descendant(of: tile, matching: find.text('500 g')),
      findsOneWidget,
    );
  });
}
