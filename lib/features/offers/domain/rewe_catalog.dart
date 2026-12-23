import '../../recipes/domain/recipe.dart';
import 'market_offer.dart';
import 'price_policy.dart';

enum ReweService {
  pickup('Abholservice'),
  delivery('Lieferservice');

  const ReweService(this.label);
  final String label;
}

class CatalogPricedOffer extends MarketOffer {
  CatalogPricedOffer({
    required CatalogProduct product,
    required DateTime date,
    required int price,
    required this.promotion,
    required this.estimated,
  }) : regularCents = product.regularCents,
       depositCents = product.depositCents,
       observedAt = promotion ? product.observedAt : product.regularObservedAt,
       service = product.service,
       super(
         id: product.id,
         marketId: product.marketId,
         retailer: OfferRetailer.rewe,
         title: product.name,
         description: product.brand,
         priceCents: price,
         validFrom: DateTime(date.year, date.month, date.day),
         validTo: DateTime(date.year, date.month, date.day),
         sourceUrl: product.sourceUrl,
         packQuantity: product.packQuantity,
         packUnit: product.packUnit,
         appOnly: promotion && product.appOnly,
       );
  final int? regularCents, depositCents;
  final DateTime observedAt;
  final ReweService service;
  final bool promotion, estimated;
}

class CatalogProduct {
  CatalogProduct.fromJson(Map<String, dynamic> row)
    : data = Map.unmodifiable(row),
      id = row['id'] as String,
      name = row['name'] as String,
      brand = row['brand'] as String? ?? '',
      fingerprint = row['fingerprint'] as String,
      sourceUrl = row['source_url'] as String,
      marketId = row['market_id'] as String,
      service = ReweService.values.byName(row['service'] as String),
      observedAt = DateTime.parse(row['observed_at'] as String),
      regularCents = _cents(row['regular_cents']),
      currentCents = _cents(row['current_cents']),
      depositCents = _cents(row['deposit_cents'], zero: true),
      packQuantity = (row['pack_quantity'] as num?)?.toDouble(),
      packUnit = row['pack_unit'] as String?,
      scopeMatches =
          row['scope_matches'] == true &&
          row['source_market_id'] == row['market_id'] &&
          row['source_service'] == row['service'] &&
          row['currency'] == 'EUR',
      available = row['available'] == true,
      appOnly = row['app_only'] == true,
      offerFrom = _date(row['offer_from']),
      offerTo = _date(row['offer_to']),
      allergens = (row['allergens'] as List?)?.cast<String>().toSet(),
      diets = (row['diets'] as List?)?.cast<String>().toSet() {
    if (!RegExp(r'^\d{3,14}$').hasMatch(id) ||
        name.trim().isEmpty ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(fingerprint) ||
        officialOfferUri(sourceUrl, OfferRetailer.rewe) == null) {
      throw const FormatException('Ungültiges REWE-Produkt.');
    }
  }
  final Map<String, dynamic> data;
  final String id, name, brand, fingerprint, sourceUrl, marketId;
  final ReweService service;
  final DateTime observedAt;
  final int? regularCents, currentCents, depositCents;
  final double? packQuantity;
  final String? packUnit;
  final bool scopeMatches, available, appOnly;
  final DateTime? offerFrom, offerTo;
  final Set<String>? allergens, diets;
  late final PricePolicy policy = PricePolicy.forProduct(
    name,
    data['categories'],
  );
  late final DateTime regularObservedAt =
      DateTime.tryParse(data['regular_observed_at']?.toString() ?? '') ??
      observedAt;
  bool reviewDue(DateTime now) =>
      !scopeMatches ||
      !available ||
      regularCents == null ||
      policy.due(regularObservedAt, now);
  bool regularUsable(DateTime now, DateTime purchase) =>
      scopeMatches &&
      available &&
      packQuantity != null &&
      packQuantity!.isFinite &&
      packQuantity! > 0 &&
      {'g', 'ml', 'Stück'}.contains(packUnit) &&
      regularCents != null &&
      !regularObservedAt.isAfter(observedAt) &&
      policy.usable(regularObservedAt, now, purchase);
  String priceStatus(DateTime now) {
    if (!scopeMatches) return 'Referenz aus anderem Markt/Service';
    if (!available) return 'Nicht verfügbar';
    if (regularCents == null) return 'Normalpreis fehlt';
    if (packQuantity == null ||
        packQuantity! <= 0 ||
        !{'g', 'ml', 'Stück'}.contains(packUnit))
      return 'Packungsgröße offen';
    if (!regularUsable(now, now)) return 'Zu alt für die Planung';
    return reviewDue(now)
        ? 'Schätzung · Prüfung fällig'
        : staleAt(now)
        ? 'Schätzung'
        : 'Kürzlich geprüft';
  }

  bool staleAt(DateTime now) =>
      now.difference(regularObservedAt) > const Duration(hours: 48) ||
      observedAt.isAfter(now.add(const Duration(minutes: 5)));
  bool allows(String diet, Set<String> exclusions) =>
      planningAllergens.toSet().containsAll(exclusions) &&
      (diet == 'Ohne Einschränkung' || diets?.contains(diet) == true) &&
      (exclusions.isEmpty ||
          allergens != null &&
              planningAllergens.toSet().containsAll(allergens!) &&
              allergens!.intersection(exclusions).isEmpty);
  CatalogPricedOffer? priceFor(
    DateTime purchase,
    DateTime now, {
    bool includeAppOffers = false,
  }) {
    if (!scopeMatches ||
        !available ||
        observedAt.isAfter(now.add(const Duration(minutes: 5))) ||
        _day(purchase) < _day(now) ||
        packQuantity == null ||
        !packQuantity!.isFinite ||
        packQuantity! <= 0 ||
        !{'g', 'ml', 'Stück'}.contains(packUnit)) {
      return null;
    }
    final promotion =
        now.difference(observedAt) <= const Duration(hours: 48) &&
        currentCents != null &&
        regularCents != null &&
        currentCents! < regularCents! &&
        offerFrom != null &&
        offerTo != null &&
        _day(purchase) >= _day(offerFrom!) &&
        _day(purchase) <= _day(offerTo!) &&
        (!appOnly || includeAppOffers);
    if (!promotion && !regularUsable(now, purchase)) return null;
    final price = promotion ? currentCents : regularCents;
    if (price == null) return null;
    return CatalogPricedOffer(
      product: this,
      date: purchase,
      price: price,
      promotion: promotion,
      estimated: _day(purchase) > _day(now) || (!promotion && staleAt(now)),
    );
  }
}

int? _cents(dynamic value, {bool zero = false}) =>
    value is int && value >= (zero ? 0 : 1) && value <= 1000000 ? value : null;
DateTime? _date(dynamic value) {
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    return null;
  }
  final d = DateTime.tryParse(value);
  return d != null && d.toIso8601String().startsWith(value) ? d : null;
}

int _day(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

class ReweCatalog {
  ReweCatalog.fromJson(Map<String, dynamic> row)
    : market = OfferMarket.fromJson(
        Map<String, dynamic>.from(row['market'] as Map),
      ),
      service = ReweService.values.byName(row['service'] as String),
      fetchedAt = DateTime.parse(row['fetched_at'] as String),
      complete = row['complete'] == true,
      scope = row['scope'] as String? ?? 'recipe_ingredients' {
    for (final value in row['products'] as List? ?? []) {
      try {
        final p = CatalogProduct.fromJson(
          Map<String, dynamic>.from(value as Map),
        );
        if (p.marketId == market.id && p.service == service) products[p.id] = p;
      } catch (_) {
        /* Invalid records cannot enter calculations. */
      }
    }
    for (final value in row['mappings'] as List? ?? []) {
      final m = Map<String, dynamic>.from(value as Map);
      final product = products[m['product_id']];
      if (product == null || m['fingerprint'] != product.fingerprint) continue;
      final ingredient = m['ingredient_id'] as String;
      if (m['status'] == 'rejected') continue;
      candidates.putIfAbsent(ingredient, () => {}).add(product.id);
      if (m['status'] == 'approved') {
        approved.putIfAbsent(ingredient, () => {}).add(product.id);
      }
    }
  }
  final OfferMarket market;
  final ReweService service;
  final DateTime fetchedAt;
  final bool complete;
  final String scope;
  final products = <String, CatalogProduct>{};
  final candidates = <String, Set<String>>{},
      approved = <String, Set<String>>{};
  // Preserve evidence only for an identical, still listed SKU in this scope.
  void retainNormalPrices(ReweCatalog? previous) {
    if (previous == null ||
        previous.market.key != market.key ||
        previous.service != service)
      return;
    products.updateAll((id, p) {
      final old = previous.products[id];
      if (old == null ||
          !old.scopeMatches ||
          !p.scopeMatches ||
          old.fingerprint != p.fingerprint ||
          old.data['gtin'] != p.data['gtin'] ||
          old.regularCents == null ||
          p.regularCents != null ||
          old.regularObservedAt.isAfter(p.observedAt) ||
          (p.currentCents != null && p.currentCents! > old.regularCents!))
        return p;
      return CatalogProduct.fromJson({
        ...p.data,
        'regular_cents': old.regularCents,
        'regular_observed_at': old.regularObservedAt.toUtc().toIso8601String(),
      });
    });
  }

  List<CatalogPricedOffer> matches(
    IngredientAmount item,
    DateTime purchase,
    DateTime now, {
    Map<String, String> localApprovals = const {},
    String diet = 'Ohne Einschränkung',
    Set<String> exclusions = const {},
    bool includeAppOffers = false,
  }) => [
    for (final p in products.values)
      if (localApprovals['${item.ingredientId}:${p.id}'] !=
              '!${p.fingerprint}' &&
          (approved[item.ingredientId]?.contains(p.id) == true ||
              localApprovals['${item.ingredientId}:${p.id}'] ==
                  p.fingerprint) &&
          p.allows(diet, exclusions))
        ?p.priceFor(purchase, now, includeAppOffers: includeAppOffers),
  ];
  Map<String, dynamic> toJson() => {
    'version': 1,
    'market': market.toJson(),
    'service': service.name,
    'fetched_at': fetchedAt.toIso8601String(),
    'complete': complete,
    'scope': scope,
    'products': [for (final p in products.values) p.data],
    'mappings': [
      for (final e in candidates.entries)
        for (final id in e.value)
          {
            'ingredient_id': e.key,
            'product_id': id,
            'fingerprint': products[id]!.fingerprint,
            'status': approved[e.key]?.contains(id) == true
                ? 'approved'
                : 'pending',
          },
    ],
  };
}

class CatalogStatus {
  const CatalogStatus({
    this.catalog,
    this.jobStatus,
    this.error,
    this.importsEnabled = false,
  });
  final ReweCatalog? catalog;
  final String? jobStatus, error;
  final bool importsEnabled;
  bool get pending => {'queued', 'running'}.contains(jobStatus);
}
