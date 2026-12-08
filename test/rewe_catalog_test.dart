import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/offers/domain/rewe_catalog.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_offers.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_resources.dart';
import 'package:kochmaster/features/meal_planning/domain/weekly_planner.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'market_offers_test.dart' show testMarket;

final catalogNow = DateTime(2026, 12, 8, 12);
final catalogFingerprint = List.filled(64, 'a').join();
Map<String, dynamic> catalogProduct({
  String id = '100',
  String name = 'Tomaten',
  int regular = 249,
  int current = 149,
  String? ingredient,
  String? sourceMarket,
  String? sourceService,
  Object? allergens = const <String>[],
  String? fingerprint,
  int? deposit = 0,
  String observed = '2026-12-08T10:00:00Z',
}) => {
  'id': id,
  'name': name,
  'brand': 'Test',
  'fingerprint': fingerprint ?? catalogFingerprint,
  'source_url': 'https://www.rewe.de/shop/p/produkt/$id',
  'pack_quantity': 500,
  'pack_unit': 'g',
  'market_id': testMarket.id,
  'service': 'pickup',
  'source_market_id': sourceMarket ?? testMarket.id,
  'source_service': sourceService ?? 'pickup',
  'scope_matches': true,
  'currency': 'EUR',
  'available': true,
  'observed_at': observed,
  'regular_cents': regular,
  'current_cents': current,
  'deposit_cents': deposit,
  'offer_from': '2026-12-07',
  'offer_to': '2026-12-13',
  'app_only': false,
  'allergens': allergens,
  'diets': ['Vegan', 'Vegetarisch'],
};
ReweCatalog testCatalog({
  List<Map<String, dynamic>>? products,
  bool approved = true,
  List<Map<String, dynamic>>? mappings,
}) {
  final rows = products ?? [catalogProduct()];
  return ReweCatalog.fromJson({
    'market': testMarket.toJson(),
    'service': 'pickup',
    'fetched_at': catalogNow.toIso8601String(),
    'complete': false,
    'scope': 'recipe_ingredients',
    'products': rows,
    'mappings':
        mappings ??
        [
          for (final p in rows)
            {
              'ingredient_id': p['id'] == '200' ? 'rice' : 'tomato',
              'product_id': p['id'],
              'fingerprint': p['fingerprint'],
              'status': approved ? 'approved' : 'pending',
            },
        ],
  });
}

Recipe costRecipe(String id, String ingredient, {double quantity = 300}) =>
    Recipe(
      id: id,
      name: id,
      minutes: 20,
      servings: 2,
      ingredients: [IngredientAmount(ingredient, ingredient, quantity, 'g')],
      steps: const ['In der Pfanne garen.'],
      verifiedAllergens: const {},
      verifiedDiets: const {'Vegan', 'Vegetarisch'},
    );
PlanningOffers pricing(
  ReweCatalog catalog, {
  DateTime? purchase,
  Map<String, String> approvals = const {},
  String diet = 'Ohne Einschränkung',
  Set<String> exclusions = const {},
  List<PlanningStock> stock = const [],
  ReweService service = ReweService.pickup,
}) => PlanningOffers(
  options: OfferPlanningOptions(
    enabled: true,
    useCatalogPrices: true,
    marketKey: testMarket.key,
    purchaseDate: purchase ?? catalogNow,
    service: service,
  ),
  asOf: catalogNow,
  catalog: catalog,
  localApprovals: approvals,
  diet: diet,
  exclusions: exclusions,
  stock: stock,
);

void main() {
  test('valid promotion falls back to regular price after its end; future price is an estimate', () {
    final p = testCatalog().products['100']!;
    expect(p.priceFor(catalogNow, catalogNow)!.priceCents, 149);
    final future = p.priceFor(DateTime(2026, 12, 14), catalogNow)!;
    expect(future.priceCents, 249);
    expect(future.promotion, isFalse);
    expect(future.estimated, isTrue);
    expect(p.priceFor(catalogNow, DateTime(2026, 12, 11)), isNull);
    expect(p.priceFor(DateTime(2026, 12, 7), catalogNow), isNull);
  });
  test('foreign market, service, unknown allergens and changed product identities cannot leak into prices', () {
    for (final product in [
      catalogProduct(sourceMarket: '999999'),
      catalogProduct(sourceService: 'delivery'),
      catalogProduct(observed: '2026-12-01T10:00:00Z'),
    ]) {
      expect(
        pricing(testCatalog(products: [product]))
            .matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')),
        isEmpty,
      );
    }
    final unreviewed = testCatalog(approved: false);
    expect(
      pricing(unreviewed)
          .matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')),
      isEmpty,
    );
    expect(
      pricing(
        unreviewed,
        approvals: {'tomato:100': catalogFingerprint},
      ).matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')).length,
      1,
    );
    expect(
      pricing(
        unreviewed,
        approvals: {'tomato:100': List.filled(64, 'b').join()},
      ).matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')),
      isEmpty,
    );
    expect(
      pricing(
        testCatalog(),
        service: ReweService.delivery,
      ).matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')),
      isEmpty,
    );
    expect(
      pricing(
        testCatalog(products: [catalogProduct(allergens: null)]),
        exclusions: {'Milch'},
      ).matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')),
      isEmpty,
    );
    expect(
      pricing(
        testCatalog(
          products: [
            catalogProduct(allergens: ['Milch']),
          ],
        ),
        exclusions: {'Milch'},
      ).matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')),
      isEmpty,
    );
  });
  test('whole-week packs, saving and deposit use aggregated quantities; stock is deducted once', () {
    final p = pricing(
      testCatalog(products: [catalogProduct(deposit: 25)]),
      stock: [
        PlanningStock(
          ingredientId: 'tomato',
          quantity: 100,
          unit: 'g',
          expires: DateTime(2026, 12, 9),
        ),
      ],
    );
    final cart = p.quote(
      {0: costRecipe('a', 'tomato'), 1: costRecipe('b', 'tomato')},
      {0: (catalogNow, 2), 1: (catalogNow.add(const Duration(days: 1)), 2)},
    );
    expect(cart.lines.single.item.quantity, 500);
    expect(cart.lines.single.packs, 1);
    expect(cart.totalCents, 149);
    expect(cart.savingsCents, 100);
    expect(cart.checkoutCents, 174);
    expect(cart.completePricing, isTrue);
    expect(cart.unknownDeposits, isFalse);
    final shopping = p.quote(
      {0: costRecipe('a', 'tomato', quantity: 600)},
      {0: (catalogNow, 2)},
      useStock: false,
    );
    expect(shopping.lines.single.packs, 2);
    expect(shopping.lines.single.remainder, 400);
  });
  test('aliases confirmed for the same product share packages instead of buying twice', () {
    final catalog = testCatalog(
      mappings: [
        for (final id in ['tomato', 'cherry-tomato'])
          {
            'ingredient_id': id,
            'product_id': '100',
            'fingerprint': catalogFingerprint,
            'status': 'approved',
          },
      ],
    );
    final cart = pricing(catalog).quote(
      {
        0: costRecipe('a', 'tomato', quantity: 200),
        1: costRecipe('b', 'cherry-tomato', quantity: 200),
      },
      {0: (catalogNow, 2), 1: (catalogNow, 2)},
    );
    expect(cart.neededItems, 2);
    expect(cart.pricedItems, 2);
    expect(cart.lines.single.packs, 1);
    expect(cart.totalCents, 149);
  });
  test('unknown prices are incomplete and do not rank as a zero-cost dinner; planner uses catalogue costs', () {
    final prices = pricing(
      testCatalog(
        products: [
          catalogProduct(),
          catalogProduct(id: '200', name: 'Reis', regular: 99, current: 99),
        ],
      ),
    );
    final unknown = prices.quote(
      {0: costRecipe('unknown', 'missing')},
      {0: (catalogNow, 2)},
    );
    expect(unknown.completePricing, isFalse);
    expect(unknown.pricedItems, 0);
    expect(
      prices.recipeScore(costRecipe('rice', 'rice'), catalogNow, 2),
      greaterThan(
        prices.recipeScore(costRecipe('unknown', 'missing'), catalogNow, 2),
      ),
    );
    final result = const WeeklyPlanner().generate(
      catalog: [costRecipe('expensive', 'tomato'), costRecipe('cheap', 'rice')],
      days: {0: PlannerDay(catalogNow)},
      profile: PlannerProfile(offers: prices),
    );
    expect(result.recipes[0]!.id, 'cheap');
  });
  test('app promotions need opt-in; regular price and product approval remain usable', () {
    final row = catalogProduct()..['app_only'] = true;
    final p = testCatalog(products: [row]).products['100']!;
    expect(p.priceFor(catalogNow, catalogNow)!.priceCents, 249);
    expect(
      p.priceFor(catalogNow, catalogNow, includeAppOffers: true)!.priceCents,
      149,
    );
    expect(
      pricing(
        testCatalog(),
        approvals: {'tomato:100': '!$catalogFingerprint'},
      ).matches(const IngredientAmount('tomato', 'Tomaten', 300, 'g')),
      isEmpty,
    );
  });
}
