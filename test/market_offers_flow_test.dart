import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/offers/domain/market_offer.dart';
import 'package:kochmaster/features/offers/presentation/market_offers_widgets.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'market_offers_test.dart'
    show MemoryOffersRepository, testMarket, tomatoOffer;
import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  const recipe = Recipe(
    id: 'tomato-meal',
    name: 'Tomatengericht',
    minutes: 20,
    servings: 2,
    ingredients: [
      IngredientAmount('tomato', 'Tomaten', 600, 'g'),
      IngredientAmount('rice', 'Reis', 100, 'g'),
    ],
    steps: ['Garen.'],
  );
  testWidgets('Compares two branches and keeps gaps visible', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final branch = OfferMarket.fromLink(
      'https://www.edeka.de/maerkte/071600/angebote/',
      name: 'EDEKA Testmarkt',
    )!;
    final second = MarketOffer(
      id: 'my-tomatoes',
      marketId: branch.id,
      retailer: branch.retailer,
      title: 'Rispentomaten',
      description: '1 kg',
      priceCents: 249,
      packQuantity: 1000,
      packUnit: 'g',
      validFrom: DateTime(now.year, now.month, now.day - 1),
      validTo: DateTime(now.year, now.month, now.day + 2),
      sourceUrl: branch.offersUrl,
    );
    final batches = [
      OfferBatch(
        market: testMarket,
        offers: [tomatoOffer(day: now)],
        fetchedAt: now,
        complete: true,
      ),
      OfferBatch(
        market: branch,
        offers: [second],
        fetchedAt: now,
        complete: true,
      ),
    ];
    await LocalStore.instance.write(
      'mise-market-offers:demo:guest',
      jsonEncode({
        'markets': [testMarket.toJson(), branch.toJson()],
        'batches': [for (final batch in batches) batch.toJson()],
      }),
    );
    final store = MemoryWeekStore();
    store.rows[dateKey(mondayOf(now))] = WeeklyPlan(
      meals: {0: PlannedMeal(recipe, 2)},
    ).toJson();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PlanningPage(
          recipes: const [recipe],
          isDemo: true,
          store: store,
          offersRepository: MemoryOffersRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einkauf').last);
    await tester.pumpAndSettle();
    final markets = find.byKey(const PageStorageKey('shopping-market-options'));
    await reveal(tester, markets);
    await tester.tap(markets);
    await tester.pumpAndSettle();
    final compare = find.byKey(const ValueKey('shopping-market-comparison'));
    await reveal(tester, compare);
    await tester.tap(compare);
    await tester.pumpAndSettle();
    expect(find.text('1 von 2 Artikeln mit Angebotspreis'), findsNWidgets(2));
    final tomatoes = find
        .widgetWithText(ExpansionTile, 'Tomaten')
        .hitTestable();
    await tester.tap(tomatoes);
    await tester.pumpAndSettle();
    expect(find.text('2,98 €'), findsOneWidget);
    expect(find.text('2,49 €'), findsOneWidget);
    expect(
      find.textContaining('gültig bis ${offerDate(second.validTo)}'),
      findsNWidgets(2),
    );
    final rice = find.widgetWithText(ExpansionTile, 'Reis');
    await reveal(tester, rice);
    await tester.tap(rice);
    await tester.pumpAndSettle();
    expect(find.text('Kein vergleichbarer aktueller Preis'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Offer selection, whole-pack cost and list flow at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryOffersRepository()
        ..rows = [tomatoOffer(appOnly: true)];
      final store = MemoryWeekStore();
      store.rows[dateKey(mondayOf(DateTime.now()))] = WeeklyPlan(
        meals: {0: PlannedMeal(recipe, 2)},
      ).toJson();
      await tester.pumpWidget(
        MaterialApp(
          theme: width == 390 ? AppTheme.dark : AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.6 : 1)),
            child: child!,
          ),
          home: PlanningPage(
            recipes: const [recipe],
            isDemo: true,
            store: store,
            offersRepository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf').last);
      await tester.pumpAndSettle();
      final disclosure = find.byKey(
        const PageStorageKey('shopping-market-options'),
      );
      final markets = find.byKey(const ValueKey('shopping-choose-markets'));
      final catalog = find.byKey(const ValueKey('shopping-open-rewe-catalog'));
      final offerTab = find.byKey(const ValueKey('shopping-offers-tab'));
      final ingredients = find.byKey(const ValueKey('shopping-tomato-g'));
      if (ingredients.hitTestable().evaluate().isEmpty) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -180));
        await tester.pumpAndSettle();
      }
      expect(ingredients.hitTestable(), findsOneWidget);
      await reveal(tester, disclosure);
      expect(markets, findsNothing);
      expect(catalog, findsNothing);
      expect(offerTab, findsNothing);
      await tester.tap(disclosure);
      await tester.pumpAndSettle();
      await reveal(tester, markets);
      expect(catalog, findsOneWidget);
      final compare = find.byKey(const ValueKey('shopping-market-comparison'));
      await reveal(tester, compare);
      await tester.tap(compare);
      await tester.pumpAndSettle();
      expect(find.text('Wähle mindestens zwei Märkte.'), findsOneWidget);
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();
      await reveal(tester, markets);
      await tester.tap(markets);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('offer-market-query')),
        '10115',
      );
      await tester.tap(find.byTooltip('Märkte suchen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('REWE Testmarkt').last);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      final matching = find.text('1 passendes Angebot');
      await reveal(tester, matching);
      await tester.tap(matching);
      await tester.pumpAndSettle();
      expect(find.textContaining('2 × 500 g'), findsOneWidget);
      await reveal(tester, find.text('Angebot wählen'));
      await tester.tap(find.text('Angebot wählen'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Preis gilt nur mit der Händler-App'),
        findsOneWidget,
      );
      await tester.tap(find.text('Für Einkauf wählen'));
      await tester.pumpAndSettle();
      await reveal(
        tester,
        find.text('2,98 € für ausgewählte Angebote'),
        delta: -220,
      );
      expect(find.textContaining('1 von 2 Artikeln'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await reveal(
        tester,
        find.byKey(const ValueKey('shopping-offers-tab')),
        delta: -220,
      );
      await tester.tap(find.byKey(const ValueKey('shopping-offers-tab')));
      await tester.pumpAndSettle();
      expect(find.byType(OfferBrowser), findsOneWidget);
      expect(find.byKey(const ValueKey('shopping-list-dock')), findsNothing);
      await reveal(tester, find.text('1 aktuell gültiges Angebot'));
      expect(find.text('1 aktuell gültiges Angebot'), findsOneWidget);
      if (width == 390 && const bool.fromEnvironment('CAPTURE_OFFERS')) {
        await tester.runAsync(() async {
          await ui.loadFontFromList(
            await File('C:/Windows/Fonts/segoeui.ttf').readAsBytes(),
            fontFamily: 'Roboto',
          );
          await ui.loadFontFromList(
            await File('C:/Windows/Fonts/segoeui.ttf').readAsBytes(),
            fontFamily: 'Ahem',
          );
          await ui.loadFontFromList(
            await File(
              'C:/Users/klaeh/develop/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            ).readAsBytes(),
            fontFamily: 'MaterialIcons',
          );
        });
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byType(RepaintBoundary).first,
          );
          final bitmap = await boundary.toImage(pixelRatio: 1);
          final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
          await File('build/market-offers-preview.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          bitmap.dispose();
        });
      }
      await tester.tap(
        find.widgetWithText(SwitchListTile, 'App-Angebote anzeigen'),
      );
      await tester.pumpAndSettle();
      expect(find.text('0 aktuell gültige Angebote'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('No configured provider exposes setup and official link entry', (
    tester,
  ) async {
    final repository = MemoryOffersRepository()..unavailable = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PlanningPage(
          recipes: const [recipe],
          isDemo: true,
          offersRepository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einkauf').last);
    await tester.pumpAndSettle();
    final disclosure = find.byKey(
      const PageStorageKey('shopping-market-options'),
    );
    final offerTab = find.byKey(const ValueKey('shopping-offers-tab'));
    await reveal(tester, disclosure);
    await tester.tap(disclosure);
    await tester.pumpAndSettle();
    await reveal(tester, offerTab);
    await tester.tap(offerTab);
    await tester.pumpAndSettle();
    expect(find.text('Deine Wochenangebote'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shopping-choose-markets')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Liveangebote sind noch nicht eingerichtet'),
      findsOneWidget,
    );
    await reveal(tester, find.byKey(const ValueKey('offer-add-market-link')));
    await tester.tap(find.byKey(const ValueKey('offer-add-market-link')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('offer-market-link')),
      'https://www.edeka.de/maerkte/071600/',
    );
    await tester.tap(find.text('Markt merken'));
    await tester.pumpAndSettle();
    expect(find.text('EDEKA · 071600'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
