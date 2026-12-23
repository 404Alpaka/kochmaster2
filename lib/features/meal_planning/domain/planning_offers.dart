import '../../../core/quantities.dart';
import '../../offers/domain/market_offer.dart';
import '../../offers/domain/rewe_catalog.dart';
import '../../recipes/domain/recipe.dart';
import 'planning_resources.dart';

bool _staple(IngredientAmount item) =>
    {
      'salt',
      'pepper',
      'oil',
      'water',
      'salz',
      'pfeffer',
      'ol',
      'wasser',
    }.contains(offerWords(item.ingredientId)) ||
    {'salz', 'pfeffer', 'ol', 'wasser'}.contains(offerWords(item.name));

class OfferPlanningOptions {
  const OfferPlanningOptions({
    this.enabled = false,
    this.marketKey,
    this.purchaseDate,
    this.includeAppOffers = false,
    this.useCatalogPrices = false,
    this.service = ReweService.pickup,
  });
  final bool enabled, includeAppOffers;
  final bool useCatalogPrices;
  final ReweService service;
  final String? marketKey;
  final DateTime? purchaseDate;
  OfferPlanningOptions copyWith({
    bool? enabled,
    String? marketKey,
    DateTime? purchaseDate,
    bool? includeAppOffers,
    bool? useCatalogPrices,
    ReweService? service,
  }) => OfferPlanningOptions(
    enabled: enabled ?? this.enabled,
    marketKey: marketKey ?? this.marketKey,
    purchaseDate: purchaseDate ?? this.purchaseDate,
    includeAppOffers: includeAppOffers ?? this.includeAppOffers,
    useCatalogPrices: useCatalogPrices ?? this.useCatalogPrices,
    service: service ?? this.service,
  );
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'market_key': marketKey,
    'purchase_date': purchaseDate?.toIso8601String(),
    'include_app_offers': includeAppOffers,
    'use_catalog_prices': useCatalogPrices,
    'service': service.name,
  };
  factory OfferPlanningOptions.fromJson(Map<String, dynamic> data) =>
      OfferPlanningOptions(
        enabled: data['enabled'] == true,
        marketKey: data['market_key'] as String?,
        purchaseDate: DateTime.tryParse(data['purchase_date'] as String? ?? ''),
        includeAppOffers: data['include_app_offers'] == true,
        useCatalogPrices: data['use_catalog_prices'] == true,
        service: data['service'] == 'delivery'
            ? ReweService.delivery
            : ReweService.pickup,
      );
}

class PlanningOfferLine {
  const PlanningOfferLine({
    required this.item,
    required this.offer,
    required this.packs,
    required this.mealCount,
    this.mealDays = const {},
  });
  final IngredientAmount item;
  final MarketOffer offer;
  final int packs, mealCount;
  final Set<int> mealDays;
  int get costCents => packs * offer.priceCents;
  double get purchased => packs * offer.packageFor(item)!;
  double get remainder =>
      (purchased - item.quantity).clamp(0, double.infinity).toDouble();
}

class PlanningOfferCart {
  const PlanningOfferCart({
    required this.marketName,
    required this.purchaseDate,
    required this.lines,
    required this.neededItems,
    required this.excludedMeals,
    required this.evaluatedMeals,
    required this.completeSource,
    this.pricedItemCount,
  });
  final String marketName;
  final DateTime purchaseDate;
  final List<PlanningOfferLine> lines;
  final int neededItems, excludedMeals, evaluatedMeals;
  final bool completeSource;
  final int? pricedItemCount;
  int get pricedItems => pricedItemCount ?? lines.length;
  bool get completePricing => pricedItems == neededItems && excludedMeals == 0;
  bool get usesCatalog => lines.any((l) => l.offer is CatalogPricedOffer);
  bool get estimated => lines.any(
    (l) =>
        l.offer is CatalogPricedOffer &&
        (l.offer as CatalogPricedOffer).estimated,
  );
  bool get unknownDeposits => lines.any(
    (l) =>
        l.offer is! CatalogPricedOffer ||
        (l.offer as CatalogPricedOffer).depositCents == null,
  );
  int get depositCents => lines.fold(
    0,
    (n, l) =>
        n +
        (l.offer is CatalogPricedOffer
                ? (l.offer as CatalogPricedOffer).depositCents ?? 0
                : 0) *
            l.packs,
  );
  int get checkoutCents => totalCents + depositCents;
  int get savingsCents => lines.fold(
    0,
    (n, l) =>
        n +
        (l.offer is CatalogPricedOffer
            ? (((l.offer as CatalogPricedOffer).regularCents ??
                              l.offer.priceCents) -
                          l.offer.priceCents)
                      .clamp(0, 1000000) *
                  l.packs
            : 0),
  );
  double costScore({double? budget}) {
    if (evaluatedMeals == 0) return 50;
    if (!completePricing) {
      final coverage = neededItems == 0 ? 1.0 : pricedItems / neededItems;
      return budget != null && checkoutCents > budget * 100
          ? 0
          : 25 + coverage * 25;
    }
    if (neededItems == 0) return 100;
    final allowance = budget != null && budget > 0
        ? budget * 100
        : evaluatedMeals * 1000.0;
    return (100 - 50 * checkoutCents / allowance).clamp(0, 100).toDouble();
  }

  int get totalCents => lines.fold(0, (sum, line) => sum + line.costCents);
  int get sharedItems => lines.where((line) => line.mealCount > 1).length;
  double get utilisation => lines.isEmpty
      ? 0
      : lines.fold<double>(
              0,
              (sum, line) => sum + line.item.quantity / line.purchased,
            ) /
            lines.length;
  // Whole-plan tie-breaker rewards using packs across meals, not extra buying.
  double get reuseScore {
    final relevant = lines.where((line) => !_staple(line.item)).toList();
    if (relevant.isEmpty) return 0;
    final used =
        relevant.fold<double>(
          0,
          (sum, line) => sum + line.item.quantity / line.purchased,
        ) /
        relevant.length;
    return (used - .5) * 4 +
        relevant.where((line) => line.mealCount > 1).length.clamp(0, 3) * 2;
  }
}

int _day(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

/// A snapshot for one chosen store and shopping date. Prices for uncovered
/// ingredients remain unknown and never become a total recipe/budget estimate.
class PlanningOffers {
  PlanningOffers({
    required this.options,
    required this.asOf,
    this.batch,
    this.stock = const [],
    this.catalog,
    this.localApprovals = const {},
    this.diet = 'Ohne Einschränkung',
    this.exclusions = const {},
    this.budget,
  });
  final OfferPlanningOptions options;
  final DateTime asOf;
  final OfferBatch? batch;
  final List<PlanningStock> stock;
  final ReweCatalog? catalog;
  final Map<String, String> localApprovals;
  final String diet;
  final Set<String> exclusions;
  final double? budget;
  bool get usesCatalog =>
      options.useCatalogPrices &&
      catalog != null &&
      catalog!.market.key == options.marketKey &&
      catalog!.service == options.service;
  final _matches = <String, List<MarketOffer>>{};
  DateTime get purchaseDate => options.purchaseDate ?? asOf;
  late final List<MarketOffer> offers = usesCatalog
      ? (!options.enabled
            ? []
            : [
                for (final p in catalog!.products.values)
                  ?p.priceFor(
                    purchaseDate,
                    asOf,
                    includeAppOffers: options.includeAppOffers,
                  ),
              ])
      : batch == null ||
            batch!.staleAt(asOf) ||
            _day(purchaseDate) < _day(asOf) ||
            batch!.market.retailer != OfferRetailer.rewe ||
            options.marketKey != batch!.market.key ||
            !options.enabled
      ? []
      : batch!.offers
            .where(
              (offer) =>
                  offer.retailer == OfferRetailer.rewe &&
                  offer.marketId == batch!.market.id &&
                  offer.activeOn(purchaseDate) &&
                  (options.includeAppOffers || !offer.appOnly),
            )
            .toList();
  bool get available => offers.isNotEmpty;

  List<MarketOffer> matches(IngredientAmount item) => _matches.putIfAbsent(
    '${item.ingredientId}:${item.name}:${item.unit}',
    () => !options.enabled
        ? []
        : usesCatalog
        ? catalog!.matches(
            item,
            purchaseDate,
            asOf,
            localApprovals: localApprovals,
            diet: diet,
            exclusions: exclusions,
            includeAppOffers: options.includeAppOffers,
          )
        : offers.where((offer) => offerMatches(offer, item)).toList(),
  );

  /// Recipe ranking stays neutral for missing prices or already-covered stock.
  double recipeScore(
    Recipe recipe,
    DateTime date,
    int servings, {
    int plannedServings = 0,
  }) {
    if (!available || _day(date) < _day(purchaseDate)) return 50;
    final cart = quote({0: recipe}, {0: (date, servings)});
    if (usesCatalog) {
      return cart.costScore(
        budget: budget == null
            ? null
            : budget! *
                  servings /
                  (plannedServings > 0 ? plannedServings : servings),
      );
    }
    final relevant = _requirements(
      {0: recipe},
      {0: (date, servings)},
    ).values.where((item) => !_staple(item)).toList();
    if (relevant.isEmpty) return 50;
    final matched = relevant
        .where(
          (item) => cart.lines.any(
            (line) =>
                line.item.ingredientId == item.ingredientId &&
                line.item.unit == item.unit,
          ),
        )
        .length;
    return 50 + 50 * matched / relevant.length;
  }

  List<String> recipeOfferNames(Recipe recipe, DateTime date, int servings) =>
      quote({0: recipe}, {0: (date, servings)}).lines
          .where((line) => !_staple(line.item))
          .map((line) => line.offer.title)
          .toSet()
          .toList();

  Map<(String, String), IngredientAmount> _requirements(
    Map<int, Recipe> meals,
    Map<int, (DateTime, int)> schedule, {
    Map<int, List<IngredientAmount>>? amounts,
    Map<(String, String), Set<int>>? contributions,
    bool useStock = true,
  }) {
    final lots =
        (useStock ? stock : <PlanningStock>[])
            .where((s) => normalizeQuantity(s.quantity, s.unit) != null)
            .toList()
          ..sort(
            (a, b) => a.expires == null
                ? (b.expires == null ? 0 : 1)
                : b.expires == null
                ? -1
                : a.expires!.compareTo(b.expires!),
          );
    final left = [
      for (final lot in lots) normalizeQuantity(lot.quantity, lot.unit)!.$1,
    ];
    final needed = <(String, String), IngredientAmount>{};
    final days = meals.keys.toList()
      ..sort((a, b) => _day(schedule[a]!.$1).compareTo(_day(schedule[b]!.$1)));
    for (final day in days) {
      final recipe = meals[day]!;
      final (date, portions) = schedule[day]!;
      final scale = amounts?.containsKey(day) == true
          ? 1.0
          : portions / recipe.servings;
      for (final ingredient in amounts?[day] ?? recipe.ingredients) {
        final normalized = normalizeQuantity(
          ingredient.quantity * scale,
          ingredient.unit,
        );
        if (normalized == null) {
          if (_day(date) >= _day(purchaseDate)) {
            final key = (ingredient.ingredientId, ingredient.unit);
            final previous = needed[key];
            needed[key] = IngredientAmount(
              ingredient.ingredientId,
              ingredient.name,
              (previous?.quantity ?? 0) + ingredient.quantity * scale,
              ingredient.unit,
            );
            contributions?.putIfAbsent(key, () => {}).add(day);
          }
          continue;
        }
        var amount = normalized.$1;
        for (var i = 0; i < lots.length && amount > 0; i++) {
          final lot = lots[i];
          if (lot.ingredientId != ingredient.ingredientId ||
              normalizeQuantity(lot.quantity, lot.unit)!.$2 != normalized.$2 ||
              lot.expires != null && _day(lot.expires!) < _day(date)) {
            continue;
          }
          final used = left[i] < amount ? left[i] : amount;
          left[i] -= used;
          amount -= used;
        }
        if (amount <= .000001 || _day(date) < _day(purchaseDate)) continue;
        final key = (ingredient.ingredientId, normalized.$2);
        needed[key] = IngredientAmount(
          ingredient.ingredientId,
          ingredient.name,
          (needed[key]?.quantity ?? 0) + amount,
          normalized.$2,
        );
        contributions?.putIfAbsent(key, () => {}).add(day);
      }
    }
    return needed;
  }

  PlanningOfferCart quote(
    Map<int, Recipe> meals,
    Map<int, (DateTime, int)> schedule, {
    Map<int, List<IngredientAmount>>? amounts,
    bool useStock = true,
  }) {
    final contributions = <(String, String), Set<int>>{};
    final needed = _requirements(
      meals,
      schedule,
      amounts: amounts,
      contributions: contributions,
      useStock: useStock,
    );
    final lines = <PlanningOfferLine>[];
    for (final item in needed.values) {
      MarketOffer? best;
      int? bestPacks;
      for (final offer in matches(item)) {
        final packs = offer.packsFor(item);
        if (packs == null) continue;
        if (best == null ||
            packs * offer.priceCents < bestPacks! * best.priceCents ||
            packs * offer.priceCents == bestPacks * best.priceCents &&
                offer.key.compareTo(best.key) < 0) {
          best = offer;
          bestPacks = packs;
        }
      }
      if (best != null && bestPacks != null) {
        final mealCount =
            contributions[(item.ingredientId, item.unit)]?.length ?? 0;
        lines.add(
          PlanningOfferLine(
            item: item,
            offer: best,
            packs: bestPacks,
            mealCount: mealCount,
            mealDays: contributions[(item.ingredientId, item.unit)] ?? const {},
          ),
        );
      }
    }
    final pricedItems = lines.length;
    final grouped = <String, PlanningOfferLine>{};
    for (final line in lines) {
      final key = line.offer is CatalogPricedOffer
          ? '${line.offer.marketId}:${line.offer.id}:${line.item.unit}'
          : '${line.item.ingredientId}:${line.offer.key}';
      final previous = grouped[key];
      if (previous == null || line.offer is! CatalogPricedOffer) {
        grouped[key] = line;
      } else {
        final item = IngredientAmount(
          previous.item.ingredientId,
          previous.item.name,
          previous.item.quantity + line.item.quantity,
          line.item.unit,
        );
        grouped[key] = PlanningOfferLine(
          item: item,
          offer: line.offer,
          packs: line.offer.packsFor(item)!,
          mealCount: previous.mealCount + line.mealCount,
          mealDays: {...previous.mealDays, ...line.mealDays},
        );
      }
    }
    return PlanningOfferCart(
      marketName:
          (usesCatalog ? catalog?.market.name : batch?.market.name) ??
          'Dein REWE-Markt',
      purchaseDate: purchaseDate,
      lines: grouped.values.toList(),
      pricedItemCount: pricedItems,
      neededItems: needed.length,
      completeSource: usesCatalog
          ? catalog!.complete
          : batch?.complete ?? false,
      excludedMeals: meals.keys
          .where((key) => _day(schedule[key]!.$1) < _day(purchaseDate))
          .length,
      evaluatedMeals: meals.keys
          .where((key) => _day(schedule[key]!.$1) >= _day(purchaseDate))
          .length,
    );
  }
}
