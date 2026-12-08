import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_offers.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_resources.dart';
import 'package:kochmaster/features/meal_planning/domain/weekly_planner.dart';
import 'package:kochmaster/features/offers/domain/market_offer.dart';
import 'package:kochmaster/features/offers/presentation/market_offers_controller.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'market_offers_test.dart' show MemoryOffersRepository;

final purchase = DateTime(2026, 12, 8);
final store = OfferMarket.fromLink(
  'https://www.rewe.de/angebote/3200008/',
  name: 'REWE Test',
)!;
Recipe meal(
  String id, {
  String ingredient = 'tomato',
  String name = 'Tomaten',
  double amount = 200,
  String unit = 'g',
  Set<String>? allergens = const {},
  int minutes = 20,
}) => Recipe(
  id: id,
  name: id,
  minutes: minutes,
  servings: 2,
  ingredients: [IngredientAmount(ingredient, name, amount, unit)],
  steps: const ['Garen.'],
  verifiedAllergens: allergens,
  verifiedDiets: const {'Vegan', 'Vegetarisch'},
);
MarketOffer offer({
  String id = 'tomato',
  int price = 149,
  double pack = 500,
  bool app = false,
  DateTime? from,
  DateTime? to,
  String title = 'Rispentomaten',
}) => MarketOffer(
  id: id,
  marketId: store.id,
  retailer: OfferRetailer.rewe,
  title: title,
  description: 'je $pack-g-Schale',
  priceCents: price,
  packQuantity: pack,
  packUnit: 'g',
  validFrom: from ?? DateTime(2026, 12, 7),
  validTo: to ?? DateTime(2026, 12, 13),
  sourceUrl: store.offersUrl,
  appOnly: app,
);
PlanningOffers context({
  List<MarketOffer>? rows,
  List<PlanningStock> stock = const [],
  DateTime? date,
  DateTime? fetchedAt,
  bool includeApp = false,
  String? marketKey,
}) => PlanningOffers(
  options: OfferPlanningOptions(
    enabled: true,
    marketKey: marketKey ?? store.key,
    purchaseDate: date ?? purchase,
    includeAppOffers: includeApp,
  ),
  asOf: purchase,
  batch: OfferBatch(
    market: store,
    offers: rows ?? [offer()],
    fetchedAt: fetchedAt ?? purchase,
    complete: true,
  ),
  stock: stock,
);

void main() {
  const planner = WeeklyPlanner();
  test(
    'A fitting offer boosts recipe choice while missing prices stay neutral',
    () {
      final offered = meal('z-offered');
      final plain = meal('a-plain', ingredient: 'rice', name: 'Reis');
      final profile = PlannerProfile(offers: context());
      final day = PlannerDay(purchase);
      expect(
        planner.score(offered, day, profile),
        greaterThan(planner.score(plain, day, profile)),
      );
      final result = planner.generate(
        catalog: [plain, offered],
        days: {0: day},
        profile: profile,
      );
      expect(result.recipes[0]!.id, 'z-offered');
      expect(
        result.reasons[0]!.any((s) => s.startsWith('REWE-Angebot passt')),
        isTrue,
      );
      expect(result.offerCart!.totalCents, 149);
    },
  );
  test('Discounts never bypass exclusions, unknown allergens, hidden ratings, time or repeat rules', () {
    final normal = meal('normal', ingredient: 'rice', name: 'Reis');
    for (final (bad, profile, history)
        in <(Recipe, PlannerProfile, List<PlanningOccurrence>)>[
          (
            meal('bad', allergens: {'Milch'}),
            PlannerProfile(offers: context(), exclusions: {'Milch'}),
            [],
          ),
          (
            meal('bad', allergens: null),
            PlannerProfile(offers: context(), exclusions: {'Milch'}),
            [],
          ),
          (meal('bad'), PlannerProfile(offers: context(), hidden: {'bad'}), []),
          (
            meal('bad'),
            PlannerProfile(offers: context(), ratings: {'bad': 1}),
            [],
          ),
          (meal('bad', minutes: 45), PlannerProfile(offers: context()), []),
          (
            meal('bad'),
            PlannerProfile(offers: context()),
            [PlanningOccurrence('bad', purchase)],
          ),
        ]) {
      final result = planner.generate(
        catalog: [bad, normal],
        days: {0: PlannerDay(purchase, maxMinutes: 30)},
        profile: profile,
        history: history,
      );
      expect(result.recipes[0]?.id, 'normal');
    }
  });
  test(
    'A weekly cart shares packs and does not add a pack for each recipe',
    () {
      final a = meal('a', amount: 200), b = meal('b', amount: 300);
      final prices = context();
      final cart = prices.quote(
        {0: a, 1: b},
        {0: (purchase, 2), 1: (DateTime(2026, 12, 9), 2)},
      );
      expect(cart.lines.single.packs, 1);
      expect(cart.lines.single.item.quantity, 500);
      expect(cart.lines.single.remainder, 0);
      expect(cart.totalCents, 149);
      expect(cart.sharedItems, 1);
      expect(cart.reuseScore, greaterThan(0));
      expect(
        prices.quote({0: a}, {0: (purchase, 2)}).totalCents +
            prices.quote({1: b}, {1: (purchase, 2)}).totalCents,
        298,
      );
    },
  );
  test('The cheapest whole-package purchase wins, not simply the cheapest unit price', () {
    final prices = context(
      rows: [
        offer(),
        offer(id: 'large', price: 250, pack: 1000),
      ],
    );
    expect(
      prices.quote({0: meal('a', amount: 400)}, {0: (purchase, 2)}).totalCents,
      149,
    );
    expect(
      prices.quote({0: meal('a', amount: 800)}, {0: (purchase, 2)}).totalCents,
      250,
    );
  });
  test('Stock is allocated once, earliest expiry first, and only outstanding needs are priced', () {
    final stock = [
      PlanningStock(
        ingredientId: 'tomato',
        quantity: 200,
        unit: 'g',
        expires: purchase,
      ),
    ];
    final prices = context(stock: stock);
    final cart = prices.quote(
      {0: meal('a'), 1: meal('b')},
      {0: (purchase, 2), 1: (DateTime(2026, 12, 9), 2)},
    );
    expect(cart.lines.single.item.quantity, 200);
    expect(cart.sharedItems, 0);
    expect(stock.single.quantity, 200);
    expect(
      prices.recipeScore(meal('a'), purchase, 2),
      50,
      reason: 'Stock already covers this need',
    );
    final expired = context(
      stock: [
        PlanningStock(
          ingredientId: 'tomato',
          quantity: 200,
          unit: 'g',
          expires: DateTime(2026, 12, 7),
        ),
      ],
    );
    expect(expired.quote({0: meal('a')}, {0: (purchase, 2)}).totalCents, 149);
  });
  test('Missing prices and unknown dimensions stay explicit', () {
    final cart = context().quote(
      {
        0: meal('a'),
        1: meal('b', ingredient: 'rice', name: 'Reis', unit: 'Dose'),
      },
      {0: (purchase, 2), 1: (purchase, 2)},
    );
    expect(cart.neededItems, 2);
    expect(cart.lines.length, 1);
    expect(cart.totalCents, 149);
  });
  test('App-only prices require explicit opt-in', () {
    expect(context(rows: [offer(app: true)]).available, isFalse);
    expect(
      context(rows: [offer(app: true)], includeApp: true).available,
      isTrue,
    );
  });
  test('Store, validity, stale snapshots and the shopping date are hard price boundaries', () {
    for (final prices in [
      context(date: DateTime(2026, 12, 14)),
      context(date: DateTime(2026, 12, 7)),
      context(fetchedAt: DateTime(2026, 12, 5)),
      context(marketKey: 'rewe:99999'),
      context(rows: [offer(to: DateTime(2026, 12, 7))]),
    ]) {
      expect(prices.available, isFalse);
      expect(
        prices.quote({0: meal('a')}, {0: (DateTime(2026, 12, 14), 2)}).lines,
        isEmpty,
      );
    }
  });
  test(
    'Meals before the shopping date are not priced with later purchases',
    () {
      final prices = context();
      final cart = prices.quote(
        {0: meal('before'), 1: meal('after')},
        {0: (DateTime(2026, 12, 7), 2), 1: (purchase, 2)},
      );
      expect(cart.excludedMeals, 1);
      expect(cart.evaluatedMeals, 1);
      expect(cart.lines.single.item.quantity, 200);
      expect(prices.recipeScore(meal('before'), DateTime(2026, 12, 7), 2), 50);
    },
  );
  test('Shopping snapshots and changed portions can be quoted without stale draft prices', () {
    final prices = context();
    final meals = {0: meal('a')};
    final schedule = {0: (purchase, 2)};
    expect(prices.quote(meals, schedule).totalCents, 149);
    expect(
      prices
          .quote(
            meals,
            schedule,
            amounts: {
              0: [const IngredientAmount('tomato', 'Tomaten', 800, 'g')],
            },
          )
          .totalCents,
      298,
    );
    expect(prices.quote(meals, {0: (purchase, 6)}).totalCents, 298);
  });
  test('Missing live offers are visible in planner warnings and do not break ordinary planning', () {
    final result = planner.generate(
      catalog: [meal('a')],
      days: {0: PlannerDay(purchase)},
      profile: PlannerProfile(offers: context(rows: [])),
    );
    expect(result.recipes.length, 1);
    expect(
      result.warnings.any((s) => s.contains('ohne Angebotsbevorzugung')),
      isTrue,
    );
    expect(result.offerCart!.lines, isEmpty);
  });
  test('A spice offer alone does not influence meal ranking or pack-sharing rewards', () {
    final prices = context(rows: [offer(title: 'Salz')]);
    final salt = meal('salt', ingredient: 'salt', name: 'Salz');
    expect(prices.recipeScore(salt, purchase, 2), 50);
    expect(prices.quote({0: salt}, {0: (purchase, 2)}).reuseScore, 0);
  });
  test('Offer planning settings persist locally and are exported and cleared with local data', () async {
    final controller = MarketOffersController(
      repository: MemoryOffersRepository(),
      storageKey: 'planning-settings',
    );
    controller.updatePlanning(
      OfferPlanningOptions(
        enabled: true,
        marketKey: store.key,
        purchaseDate: purchase,
        includeAppOffers: true,
      ),
    );
    final restored = MarketOffersController(
      repository: MemoryOffersRepository(),
      storageKey: 'planning-settings',
    );
    expect(restored.planningOptions.enabled, isTrue);
    expect(restored.planningOptions.includeAppOffers, isTrue);
    expect(
      restored.exportData()['planning_options'],
      containsPair('market_key', store.key),
    );
    restored.clearLocal();
    expect(restored.planningOptions.enabled, isFalse);
    controller.dispose();
    restored.dispose();
  });
}
