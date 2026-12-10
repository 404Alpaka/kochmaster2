import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_offers.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'market_offers_test.dart'
    show MemoryOffersRepository, testMarket, tomatoOffer;
import 'scroll_helpers.dart';

final currentWeek = mondayOf(DateTime.now());
final comingWeek = currentWeek.add(const Duration(days: 7));
final catalogue = [
  for (var index = 0; index < 3; index++)
    Recipe(
      id: 'next-$index',
      name: 'Schnelles Gemüse $index',
      minutes: 20,
      servings: 2,
      ingredients: const [IngredientAmount('tomato', 'Tomaten', 300, 'g')],
      steps: const ['Die Tomaten in der Pfanne garen.'],
      verifiedAllergens: const {},
      verifiedDiets: const {'Vegan', 'Vegetarisch'},
    ),
];

Future<void> openUpcoming(
  WidgetTester tester,
  MemoryWeekStore store, {
  List<Recipe>? recipes,
  Set<String> exclusions = const {},
  bool useOffers = false,
}) async {
  if (useOffers) {
    await LocalStore.instance.write(
      'mise-market-offers:demo:guest',
      jsonEncode({
        'markets': [testMarket.toJson()],
        'planning_options': OfferPlanningOptions(
          enabled: true,
          marketKey: testMarket.key,
          purchaseDate: comingWeek,
        ).toJson(),
      }),
    );
  }
  await writeSessionDurable(
    'mise-preferences-guest',
    jsonEncode({
      'survey': {
        'completed': true,
        'days': 2,
        'selectedDays': [0, 1],
        'minutes': 30,
        'diet': 'Ohne Einschränkung',
        'exclusions': exclusions.toList(),
      },
    }),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: PlanningPage(
        recipes: recipes ?? catalogue,
        isDemo: true,
        store: store,
        offersRepository: MemoryOffersRepository()
          ..rows = [tomatoOffer(day: currentWeek)],
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Plan').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Nächste Woche').last);
  await tester.pumpAndSettle();
  await reveal(tester, find.byKey(const ValueKey('week-primary-action')));
  await tester.tap(find.byKey(const ValueKey('week-primary-action')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Upcoming proposal explains a fully paused catalogue and offers explicit recovery',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = MemoryWeekStore();
      store.rows[dateKey(currentWeek)] = WeeklyPlan(
        meals: {
          for (var index = 0; index < catalogue.length; index++)
            index: PlannedMeal(catalogue[index], 2),
        },
      ).toJson();
      final before = jsonEncode(store.rows);
      await openUpcoming(tester, store);
      expect(find.text('0 von 2 Abenden geplant'), findsOneWidget);
      await reveal(
        tester,
        find.byKey(const ValueKey('proposal-repeat-recovery')),
      );
      expect(
        find.byKey(const ValueKey('proposal-repeat-recovery')),
        findsOneWidget,
      );
      await reveal(
        tester,
        find.byKey(const ValueKey('proposal-allow-repeats')),
      );
      await tester.tap(find.byKey(const ValueKey('proposal-allow-repeats')));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('2 von 2 Abenden geplant'));
      expect(find.text('2 von 2 Abenden geplant'), findsOneWidget);
      expect(
        jsonEncode(store.rows),
        before,
        reason: 'Opening a proposal must not save or replace either week',
      );
      await tester.tap(find.text('Wochenplan übernehmen'));
      await tester.pumpAndSettle();
      expect(
        WeeklyPlan.fromJson(
          store.rows[dateKey(comingWeek)]!,
          catalogue,
        ).meals.length,
        2,
      );
      expect(
        WeeklyPlan.fromJson(
          store.rows[dateKey(currentWeek)]!,
          catalogue,
        ).meals.length,
        3,
      );
      await reveal(tester, find.byTooltip('Nächste Woche'));
      await tester.tap(find.byTooltip('Nächste Woche'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('week-primary-action')));
      await tester.tap(find.byKey(const ValueKey('week-primary-action')));
      await tester.pumpAndSettle();
      await reveal(
        tester,
        find.byKey(const ValueKey('proposal-repeat-recovery')),
      );
      expect(
        find.byKey(const ValueKey('proposal-allow-repeats')),
        findsOneWidget,
        reason:
            'Repeat permission applies only to the explicitly released draft',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Manual choice can explicitly release the pause for this proposal',
    (tester) async {
      final store = MemoryWeekStore();
      store.rows[dateKey(currentWeek)] = WeeklyPlan(
        meals: {
          for (var index = 0; index < catalogue.length; index++)
            index: PlannedMeal(catalogue[index], 2),
        },
      ).toJson();
      await openUpcoming(tester, store);
      final choose = find.byKey(const ValueKey('proposal-choose-0'));
      await reveal(tester, choose);
      expect(
        find.descendant(of: choose, matching: find.text('Gericht hinzufügen')),
        findsOneWidget,
      );
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.text('Austauschgrund'), findsNothing);
      await reveal(
        tester,
        find.byKey(const ValueKey('replacement-allow-repeats')),
      );
      expect(
        find.byKey(const ValueKey('replacement-allow-repeats')),
        findsOneWidget,
      );
      await reveal(
        tester,
        find.byKey(const ValueKey('replacement-allow-repeats')),
      );
      await tester.tap(find.byKey(const ValueKey('replacement-allow-repeats')));
      await tester.pumpAndSettle();
      await reveal(tester, find.textContaining('Schnelles Gemüse 0'));
      expect(find.textContaining('Schnelles Gemüse 0'), findsOneWidget);
      await tester.tap(find.text('Gericht hinzufügen'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('1 von 2 Abenden geplant'));
      expect(find.text('1 von 2 Abenden geplant'), findsOneWidget);
      await tester.tap(find.text('Wochenplan übernehmen'));
      await tester.pumpAndSettle();
      expect(
        WeeklyPlan.fromJson(
          store.rows[dateKey(comingWeek)]!,
          catalogue,
        ).meals.keys,
        unorderedEquals([0]),
        reason: 'Adding a recipe must fill only the selected day',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Changing an insufficient time limit regenerates the empty proposal',
    (tester) async {
      final slow = [
        for (final recipe in catalogue)
          Recipe(
            id: recipe.id,
            name: recipe.name,
            minutes: 45,
            servings: 2,
            ingredients: recipe.ingredients,
            steps: recipe.steps,
            verifiedAllergens: const {},
            verifiedDiets: const {'Vegan', 'Vegetarisch'},
          ),
      ];
      final store = MemoryWeekStore();
      await openUpcoming(tester, store, recipes: slow);
      await reveal(
        tester,
        find.byKey(const ValueKey('proposal-empty-recovery')),
      );
      expect(
        find.byKey(const ValueKey('proposal-allow-repeats')),
        findsNothing,
      );
      final adjust = find.byKey(const ValueKey('proposal-adjust-preferences'));
      await reveal(tester, adjust);
      await tester.tap(adjust);
      await tester.pumpAndSettle();
      await reveal(tester, find.text('45 Min.'));
      await tester.tap(find.text('45 Min.'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Präferenzen übernehmen'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('2 von 2 Abenden geplant'));
      expect(find.text('2 von 2 Abenden geplant'), findsOneWidget);
      expect(store.saveCalls, 0);
      await tester.tap(find.text('Wochenplan übernehmen'));
      await tester.pumpAndSettle();
      expect(
        WeeklyPlan.fromJson(
          store.rows[dateKey(comingWeek)]!,
          slow,
        ).meals.length,
        2,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Offers that end before next week still allow suggestions and manual choice',
    (tester) async {
      final store = MemoryWeekStore();
      await openUpcoming(tester, store, useOffers: true);
      await reveal(
        tester,
        find.text('REWE-Angebote noch nicht berücksichtigt'),
      );
      expect(
        find.text('REWE-Angebote noch nicht berücksichtigt'),
        findsOneWidget,
      );
      await reveal(tester, find.text('2 von 2 Abenden geplant'));
      expect(find.text('2 von 2 Abenden geplant'), findsOneWidget);
      final choose = find.byKey(const ValueKey('proposal-choose-0'));
      await reveal(tester, choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      final apply = find.text('Dieses Gericht übernehmen');
      await tester.tap(apply);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wochenplan übernehmen'));
      await tester.pumpAndSettle();
      expect(
        WeeklyPlan.fromJson(
          store.rows[dateKey(comingWeek)]!,
          catalogue,
        ).meals.length,
        2,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
