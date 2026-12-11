import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/offers/domain/market_offer.dart';
import 'package:kochmaster/features/offers/domain/rewe_catalog.dart';
import 'package:kochmaster/features/offers/presentation/market_offers_controller.dart';
import 'package:kochmaster/features/offers/presentation/rewe_catalog_page.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_offers.dart';

import 'dart:convert';

import 'planning_page_test.dart' show MemoryWeekStore;

import 'market_offers_test.dart' show MemoryOffersRepository, testMarket;
import 'rewe_catalog_test.dart'
    show
        testCatalog,
        catalogNow,
        catalogFingerprint,
        catalogProduct,
        costRecipe;
import 'scroll_helpers.dart';

class CatalogRepository extends MemoryOffersRepository {
  final requested = <String>[];
  ReweCatalog? overrideCatalog;
  @override
  Future<CatalogStatus> catalog(
    OfferMarket market,
    ReweService service, {
    bool requestImport = false,
  }) async {
    requested.add('${market.key}:${service.name}:$requestImport');
    return CatalogStatus(
      catalog: service == ReweService.pickup
          ? overrideCatalog ?? testCatalog(approved: false)
          : null,
      importsEnabled: true,
      jobStatus: requestImport ? 'queued' : null,
    );
  }
}

void main() {
  testWidgets(
    'Upcoming plan and shopping list use normal prices, shared packs and preserve the confirmed meals',
    (tester) async {
      final week = mondayOf(DateTime.now()).add(const Duration(days: 7));
      final row =
          catalogProduct(observed: DateTime.now().toUtc().toIso8601String())
            ..['offer_to'] = dateKey(
              mondayOf(DateTime.now()).add(const Duration(days: 6)),
            );
      final repository = CatalogRepository()
        ..overrideCatalog = testCatalog(products: [row]);
      await LocalStore.instance.write(
        'mise-market-offers:demo:guest',
        jsonEncode({
          'markets': [testMarket.toJson()],
          'planning_options': OfferPlanningOptions(
            enabled: true,
            useCatalogPrices: true,
            marketKey: testMarket.key,
            purchaseDate: week,
          ).toJson(),
        }),
      );
      await writeSessionDurable(
        'mise-preferences-guest',
        jsonEncode({
          'survey': {
            'completed': true,
            'days': 2,
            'selectedDays': [0, 1],
            'minutes': 30,
            'diet': 'Ohne Einschränkung',
          },
        }),
      );
      final recipes = [
        for (var i = 0; i < 3; i++) costRecipe('cost-$i', 'tomato'),
      ];
      final store = MemoryWeekStore();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningPage(
            recipes: recipes,
            isDemo: true,
            store: store,
            offersRepository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Nächste Woche'));
      await tester.pumpAndSettle();
      final create = find.byKey(const ValueKey('week-primary-action'));
      await reveal(tester, create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Mit REWE-Katalogpreisen gerechnet'));
      expect(find.textContaining('4,98 € Warenwert'), findsOneWidget);
      expect(
        find.textContaining('Schätzung für einen zukünftigen Einkauf'),
        findsOneWidget,
      );
      expect(store.saveCalls, 0);
      await tester.tap(find.text('Wochenplan übernehmen'));
      await tester.pumpAndSettle();
      final saved = jsonEncode(store.rows);
      expect(
        WeeklyPlan.fromJson(store.rows[dateKey(week)]!, recipes).meals.length,
        2,
      );
      await tester.tap(find.text('Einkauf').last);
      await tester.pumpAndSettle();
      final marketOptions = find.byKey(
        const PageStorageKey('shopping-market-options'),
      );
      await reveal(tester, marketOptions);
      await tester.tap(marketOptions);
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Mit REWE-Katalogpreisen gerechnet'));
      expect(find.textContaining('4,98 € Warenwert'), findsOneWidget);
      expect(jsonEncode(store.rows), saved);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final width in [320.0, 1280.0]) {
    testWidgets(
      'Customer reviews products, requests own service, and restores approvals at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = CatalogRepository();
        final controller = MarketOffersController(
          repository: repository,
          storageKey: 'catalog-flow',
          clock: () => catalogNow,
        )..markets.add(testMarket);
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: width == 320 ? AppTheme.dark : AppTheme.light,
            home: ReweCatalogPage(
              controller: controller,
              market: testMarket,
              ingredients: const {'tomato': 'Tomaten'},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final ingredient = find.byKey(
          const ValueKey('catalog-ingredient-null'),
        );
        await reveal(tester, ingredient);
        await tester.tap(ingredient);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tomaten').last);
        await tester.pumpAndSettle();
        await reveal(tester, find.byType(ExpansionTile));
        await tester.tap(find.byType(ExpansionTile));
        await tester.pumpAndSettle();
        final approve = find.byKey(const ValueKey('catalog-map-100'));
        await reveal(tester, approve);
        await tester.tap(approve);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Zuordnung bestätigen'));
        await tester.pumpAndSettle();
        expect(controller.catalogApprovals['tomato:100'], catalogFingerprint);
        final restored = MarketOffersController(
          repository: repository,
          storageKey: 'catalog-flow',
          clock: () => catalogNow,
        );
        expect(restored.catalogApprovals['tomato:100'], catalogFingerprint);
        restored.dispose();
        final service = find.byKey(const ValueKey('catalog-service-pickup'));
        await reveal(tester, service);
        await tester.tap(service);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lieferservice').last);
        await tester.pumpAndSettle();
        final request = find.byKey(const ValueKey('catalog-request'));
        await reveal(tester, request);
        await tester.tap(request);
        await tester.pumpAndSettle();
        expect(repository.requested.last, '${testMarket.key}:delivery:true');
        expect(find.textContaining('im Hintergrund'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
