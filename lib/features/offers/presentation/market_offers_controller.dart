import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/local_store.dart';
import '../../recipes/domain/recipe.dart';
import '../../meal_planning/domain/planning_offers.dart';
import '../data/market_offers_repository.dart';
import '../domain/market_offer.dart';
import '../domain/rewe_catalog.dart';

class MarketOffersController extends ChangeNotifier {
  MarketOffersController({
    required this.repository,
    required this.storageKey,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now {
    _restore();
  }
  final MarketOffersRepository repository;
  final String storageKey;
  final DateTime Function() clock;
  final markets = <OfferMarket>[];
  final batches = <String, OfferBatch>{};
  final errors = <String, String>{};
  final loading = <String>{};
  final selections = <String, MarketOffer>{};
  final configured = <OfferRetailer, bool>{};
  final catalogs = <String, CatalogStatus>{};
  final catalogErrors = <String, String>{};
  final catalogLoading = <String>{};
  final catalogApprovals = <String, String>{};
  final _catalogRefreshes = <String, Future<void>>{};
  String catalogKey(OfferMarket market, ReweService service) =>
      '${market.key}:${service.name}';
  final _refreshes = <String, Future<void>>{};
  bool _disposed = false;
  OfferPlanningOptions planningOptions = const OfferPlanningOptions();

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _save() => LocalStore.instance.writeLater(
    storageKey,
    jsonEncode({
      'planning_options': planningOptions.toJson(),
      'catalog_approvals': catalogApprovals,
      'catalogs': [
        for (final status in catalogs.values)
          if (status.catalog != null) status.catalog!.toJson(),
      ],
      'markets': markets.map((m) => m.toJson()).toList(),
      'batches': batches.values.map((b) => b.toJson()).toList(),
      'selections': {
        for (final entry in selections.entries)
          if (entry.value.activeOn(clock())) entry.key: entry.value.toJson(),
      },
    }),
  );
  void _restore() {
    try {
      final raw = LocalStore.instance.read(storageKey);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map;
      catalogApprovals.addAll(
        Map<String, String>.from(data['catalog_approvals'] as Map? ?? {}),
      );
      for (final raw in data['catalogs'] as List? ?? []) {
        try {
          final catalog = ReweCatalog.fromJson(
            Map<String, dynamic>.from(raw as Map),
          );
          catalogs[catalogKey(catalog.market, catalog.service)] = CatalogStatus(
            catalog: catalog,
          );
        } catch (_) {
          /* Invalid prices are never restored. */
        }
      }
      try {
        planningOptions = OfferPlanningOptions.fromJson(
          Map<String, dynamic>.from(data['planning_options'] as Map? ?? {}),
        );
      } catch (_) {
        /* Invalid planning settings remain disabled. */
      }
      for (final row in data['markets'] as List? ?? []) {
        try {
          final market = OfferMarket.fromJson(
            Map<String, dynamic>.from(row as Map),
          );
          if (markets.length < 6 && !markets.any((m) => m.key == market.key)) {
            markets.add(market);
          }
        } catch (_) {
          /* Ignore damaged records independently. */
        }
      }
      for (final row in data['batches'] as List? ?? []) {
        try {
          final batch = OfferBatch.fromJson(
            Map<String, dynamic>.from(row as Map),
          );
          if (markets.any((m) => m.key == batch.market.key)) {
            batches[batch.market.key] = batch;
          }
        } catch (_) {
          /* A fresh fetch can replace an invalid cache. */
        }
      }
      for (final entry in (data['selections'] as Map? ?? {}).entries) {
        try {
          selections[entry.key as String] = MarketOffer.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        } catch (_) {
          /* Invalid selections never enter price calculations. */
        }
      }
    } catch (_) {
      /* Keep malformed local data out of the shopping list. */
    }
  }

  Future<void> checkStatus() async {
    try {
      final result = await repository.status();
      if (!_disposed) {
        configured.addAll(result);
        _changed();
      }
    } catch (_) {
      /* Search and per-market errors provide useful recovery actions. */
    }
  }

  void add(OfferMarket market) {
    if (markets.any((m) => m.key == market.key) || markets.length >= 6) return;
    markets.add(market);
    _save();
    _changed();
    unawaited(refresh(market));
  }

  void remove(OfferMarket market) {
    markets.removeWhere((m) => m.key == market.key);
    batches.remove(market.key);
    catalogs.removeWhere((key, _) => key.startsWith('${market.key}:'));
    catalogErrors.removeWhere((key, _) => key.startsWith('${market.key}:'));
    errors.remove(market.key);
    selections.removeWhere(
      (_, offer) => '${offer.retailer.name}:${offer.marketId}' == market.key,
    );
    _save();
    _changed();
  }

  void clearLocal() {
    planningOptions = const OfferPlanningOptions();
    markets.clear();
    batches.clear();
    catalogs.clear();
    catalogErrors.clear();
    catalogApprovals.clear();
    errors.clear();
    selections.clear();
    _changed();
  }

  Map<String, dynamic> exportData() => {
    'catalog_approvals': catalogApprovals,
    'planning_options': planningOptions.toJson(),
    'markets': markets.map((m) => m.toJson()).toList(),
    'selections': {
      for (final entry in selections.entries) entry.key: entry.value.toJson(),
    },
  };

  Future<void> refresh(OfferMarket market) {
    final current = _refreshes[market.key];
    if (current != null) return current;
    final work = _refresh(market);
    _refreshes[market.key] = work;
    return work.whenComplete(() => _refreshes.remove(market.key));
  }

  Future<void> _refresh(OfferMarket market) async {
    loading.add(market.key);
    errors.remove(market.key);
    _changed();
    try {
      final batch = await repository.offers(market);
      if (!_disposed && markets.any((m) => m.key == market.key)) {
        batches[market.key] = batch;
        // A removed or repriced product must not keep an old price selected.
        final keys = batch.offers.map((o) => o.key).toSet();
        selections.removeWhere(
          (_, o) =>
              o.marketId == market.id &&
              o.retailer == market.retailer &&
              !keys.contains(o.key),
        );
        _save();
      }
    } catch (error) {
      if (!_disposed && markets.any((m) => m.key == market.key)) {
        errors[market.key] = error is MarketOffersException ? error.message : 'Die Angebote konnten nicht geladen werden. Bitte erneut versuchen.';
      }
    } finally {
      loading.remove(market.key);
      _changed();
    }
  }

  Future<void> refreshAll() => Future.wait(markets.map(refresh)).then((_) {});

  // Read only already-published snapshots. Never request a provider job.
  final _catalogChecks = <String, DateTime>{};
  Future<void> checkDueCatalogs() async {
    final now = clock();
    for (final market in markets.toList()) {
      if (market.retailer != OfferRetailer.rewe) continue;
      for (final service in ReweService.values) {
        if (_disposed || !markets.any((m) => m.key == market.key)) return;
        final key = catalogKey(market, service);
        final catalog = catalogs[key]?.catalog;
        if (catalog == null && service != planningOptions.service) continue;
        final last = _catalogChecks[key];
        if (last != null && now.difference(last) < const Duration(days: 1))
          continue;
        if (catalog != null &&
            catalog.products.isNotEmpty &&
            !catalog.products.values.any(
              (p) =>
                  p.reviewDue(now) ||
                  p.offerTo != null ||
                  p.currentCents != null && p.currentCents != p.regularCents,
            ))
          continue;
        _catalogChecks[key] = now;
        await refreshCatalog(market, service);
      }
    }
  }

  Future<void> refreshCatalog(
    OfferMarket market,
    ReweService service, {
    bool requestImport = false,
  }) {
    final key = catalogKey(market, service);
    if (_catalogRefreshes[key] case final running?) return running;
    final work = _loadCatalog(market, service, requestImport);
    _catalogRefreshes[key] = work;
    return work.whenComplete(() => _catalogRefreshes.remove(key));
  }

  Future<void> _loadCatalog(
    OfferMarket market,
    ReweService service,
    bool requestImport,
  ) async {
    final key = catalogKey(market, service);
    catalogLoading.add(key);
    catalogErrors.remove(key);
    _changed();
    try {
      final result = await repository.catalog(
        market,
        service,
        requestImport: requestImport,
      );
      if (!_disposed && markets.any((m) => m.key == market.key)) {
        _catalogChecks[key] = clock();
        result.catalog?.retainNormalPrices(catalogs[key]?.catalog);
        catalogs[key] = result;
        _save();
      }
    } catch (error) {
      if (!_disposed) {
        catalogErrors[key] = error is MarketOffersException
            ? error.message
            : 'Produktkatalog derzeit nicht verfügbar.';
      }
    } finally {
      catalogLoading.remove(key);
      _changed();
    }
  }

  void approveCatalogProduct(
    String ingredientId,
    CatalogProduct product,
    bool approve,
  ) {
    final key = '$ingredientId:${product.id}';
    if (approve) {
      catalogApprovals[key] = product.fingerprint;
    } else {
      catalogApprovals[key] = '!${product.fingerprint}';
    }
    _save();
    _changed();
  }

  void updatePlanning(OfferPlanningOptions options) {
    planningOptions = options;
    _save();
    _changed();
  }

  List<MarketOffer> get activeOffers => [
    for (final market in markets)
      if (batches[market.key] case final batch?)
        if (!batch.staleAt(clock()))
          ...batch.offers.where((o) => o.activeOn(clock())),
  ];
  List<MarketOffer> matches(IngredientAmount item) =>
      activeOffers.where((offer) => offerMatches(offer, item)).toList();
  String selectionKey(String scope, IngredientAmount item) =>
      '$scope:${item.ingredientId}:${item.unit}';
  MarketOffer? selected(String scope, IngredientAmount item) {
    final offer = selections[selectionKey(scope, item)];
    if (offer == null || !offer.activeOn(clock())) return null;
    final key = '${offer.retailer.name}:${offer.marketId}';
    final batch = batches[key];
    if (!markets.any((m) => m.key == key) ||
        batch == null ||
        batch.staleAt(clock()) ||
        !batch.offers.any((o) => o.key == offer.key) ||
        !offerMatches(offer, item)) {
      return null;
    }
    return offer;
  }

  void select(String scope, IngredientAmount item, MarketOffer? offer) {
    final key = selectionKey(scope, item);
    if (offer == null) {
      selections.remove(key);
    } else if (activeOffers.any((o) => o.key == offer.key) &&
        offerMatches(offer, item)) {
      selections[key] = offer;
    }
    _save();
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
