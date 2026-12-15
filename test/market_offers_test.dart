import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/features/offers/data/market_offers_repository.dart';
import 'package:kochmaster/features/offers/domain/market_offer.dart';
import 'package:kochmaster/features/offers/presentation/market_offers_controller.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

final testMarket = OfferMarket.fromLink(
  'https://www.rewe.de/angebote/3200008/',
  name: 'REWE Testmarkt',
)!;
MarketOffer tomatoOffer({
  int price = 149,
  DateTime? day,
  String title = 'Rispentomaten',
  bool appOnly = false,
}) {
  final date = day ?? DateTime.now();
  return MarketOffer(
    id: 'tomato',
    marketId: testMarket.id,
    retailer: OfferRetailer.rewe,
    title: title,
    description: 'je 500-g-Schale',
    priceCents: price,
    packQuantity: 500,
    packUnit: 'g',
    validFrom: DateTime(date.year, date.month, date.day - 1),
    validTo: DateTime(date.year, date.month, date.day + 2),
    sourceUrl: testMarket.offersUrl,
    appOnly: appOnly,
  );
}

class MemoryOffersRepository extends MarketOffersRepository {
  List<MarketOffer> rows = [tomatoOffer()];
  bool unavailable = false;
  @override
  Future<Map<OfferRetailer, bool>> status() async => {
    for (final retailer in OfferRetailer.values) retailer: !unavailable,
  };
  @override
  Future<MarketSearchResult> search(
    OfferRetailer retailer,
    String query, {
    int page = 1,
  }) async {
    if (unavailable) {
      throw const MarketOffersException(
        'Liveangebote sind noch nicht eingerichtet.',
        notConfigured: true,
      );
    }
    return MarketSearchResult([testMarket]);
  }

  @override
  Future<OfferBatch> offers(OfferMarket market) async {
    if (unavailable) {
      throw const MarketOffersException(
        'Liveangebote sind noch nicht eingerichtet.',
        notConfigured: true,
      );
    }
    return OfferBatch(
      market: market,
      offers: rows,
      fetchedAt: DateTime.now(),
      complete: true,
    );
  }
}

void main() {
  const tomatoes = IngredientAmount('tomato', 'Tomaten', 600, 'g');
  test('Official market links preserve EDEKA leading zeros and reject unrelated hosts', () {
    expect(
      OfferMarket.fromLink('https://www.edeka.de/maerkte/071600/angebote/')!.id,
      '071600',
    );
    expect(
      OfferMarket.fromLink(
        'https://www.rewe.de/marktseite/berlin/3200008/rewe-test/',
      )!.id,
      '3200008',
    );
    for (final url in [
      'http://www.rewe.de/angebote/3200008/',
      'https://www.rewe.de.evil.test/angebote/3200008/',
      'https://user@www.rewe.de/angebote/3200008/',
      'https://www.rewe.de/angebote/',
      'https://www.edeka.de/angebote/',
    ]) {
      expect(OfferMarket.fromLink(url), isNull, reason: url);
    }
  });
  test('Offer quantities use whole packs, preserve dimensions and reject unrelated products', () {
    final offer = tomatoOffer();
    expect(offerMatches(offer, tomatoes), isTrue);
    expect(offer.packsFor(tomatoes), 2);
    expect(
      offer.packageFor(const IngredientAmount('tomato', 'Tomaten', .6, 'kg')),
      .5,
    );
    expect(
      offer.packageFor(const IngredientAmount('tomato', 'Tomaten', 2, 'Stück')),
      isNull,
    );
    for (final name in [
      'Tomaten Ketchup',
      'Tomatensuppe',
      'Gehackte Tomaten',
      'Getrocknete Tomaten',
      'Tomaten Sauce',
    ]) {
      expect(
        offerMatches(tomatoOffer(title: name), tomatoes),
        isFalse,
        reason: name,
      );
    }
    final milk = MarketOffer.fromJson({
      ...offer.toJson(),
      'title': 'Haferdrink',
      'pack_quantity': 1000,
      'pack_unit': 'ml',
    });
    expect(
      offerMatches(milk, const IngredientAmount('milk', 'Milch', 500, 'ml')),
      isFalse,
    );
    expect(
      offerMatches(
        milk,
        const IngredientAmount('oatmilk', 'Hafermilch', 500, 'ml'),
      ),
      isTrue,
    );
  });
  test('Cache parsing does not accept offers for another market', () {
    expect(
      () => MarketOffer.fromJson({
        ...tomatoOffer().toJson(),
        'valid_from': '2026-02-31',
      }),
      throwsFormatException,
    );
    final row = OfferBatch(
      market: testMarket,
      offers: [tomatoOffer()],
      fetchedAt: DateTime.now(),
      complete: true,
    ).toJson();
    row['offers'] = [
      {...tomatoOffer().toJson(), 'market_id': '999999'},
    ];
    final batch = OfferBatch.fromJson(row);
    expect(batch.offers, isEmpty);
    expect(batch.complete, isFalse);
  });
  test('Selections persist per scope and are removed after repricing or market removal', () async {
    final repository = MemoryOffersRepository();
    final controller = MarketOffersController(
      repository: repository,
      storageKey: 'offer-test',
    );
    controller.add(testMarket);
    await controller.refreshAll();
    controller.select('private:week1', tomatoes, repository.rows.first);
    expect(controller.selected('private:week1', tomatoes), isNotNull);
    expect(controller.selected('household:week1', tomatoes), isNull);
    expect(controller.selected('private:week2', tomatoes), isNull);
    await LocalStore.instance.flush();
    final restored = MarketOffersController(
      repository: repository,
      storageKey: 'offer-test',
    );
    expect(restored.selected('private:week1', tomatoes), isNotNull);
    repository.rows = [
      MarketOffer.fromJson({...tomatoOffer().toJson(), 'pack_quantity': 400}),
    ];
    await restored.refreshAll();
    expect(
      restored.selected('private:week1', tomatoes),
      isNull,
      reason: 'A new pack size invalidates the previously selected price calculation',
    );
    restored.select('private:week1', tomatoes, repository.rows.first);
    repository.rows = [tomatoOffer(price: 199)];
    await restored.refreshAll();
    expect(restored.selected('private:week1', tomatoes), isNull);
    restored.select('private:week1', tomatoes, repository.rows.first);
    restored.remove(testMarket);
    expect(restored.activeOffers, isEmpty);
    expect(restored.selections, isEmpty);
    controller.dispose();
    restored.dispose();
  });
  test(
    'Expired and stale prices never enter matching or selected costs',
    () async {
      var now = DateTime.now();
      final repository = MemoryOffersRepository();
      final controller = MarketOffersController(
        repository: repository,
        storageKey: 'offer-expiry',
        clock: () => now,
      );
      controller.add(testMarket);
      await controller.refreshAll();
      controller.select('week', tomatoes, repository.rows.first);
      now = now.add(const Duration(hours: 49));
      expect(controller.activeOffers, isEmpty);
      expect(controller.selected('week', tomatoes), isNull);
      now = now.add(const Duration(days: 3));
      expect(controller.matches(tomatoes), isEmpty);
      controller.dispose();
    },
  );
  test(
    'Unconfigured providers show setup state without fabricated offers',
    () async {
      final controller = MarketOffersController(
        repository: MemoryOffersRepository()..unavailable = true,
        storageKey: 'unconfigured',
      );
      controller.add(testMarket);
      await controller.refreshAll();
      expect(controller.activeOffers, isEmpty);
      expect(controller.errors[testMarket.key], contains('nicht eingerichtet'));
      controller.dispose();
    },
  );
  test(
    'HTTP repository handles setup errors and rejects market mismatches',
    () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map;
        expect(body['action'], 'offers');
        expect(request.headers['apikey'], 'public-test');
        return http.Response(
          jsonEncode({
            'error': 'Liveangebote sind noch nicht eingerichtet.',
            'code': 'not_configured',
          }),
          503,
        );
      });
      final repository = HttpMarketOffersRepository(
        endpoint: Uri.parse('https://example.test/market-offers'),
        publicKey: 'public-test',
        client: client,
      );
      await expectLater(
        repository.offers(testMarket),
        throwsA(
          isA<MarketOffersException>().having(
            (e) => e.notConfigured,
            'setup',
            true,
          ),
        ),
      );
      repository.dispose();
      final wrong = HttpMarketOffersRepository(
        endpoint: Uri.parse('https://example.test/market-offers'),
        publicKey: 'public-test',
        client: MockClient(
          (_) async => http.Response(
            jsonEncode(
              OfferBatch(
                market: OfferMarket.fromLink(
                  'https://www.rewe.de/angebote/999999/',
                )!,
                offers: [],
                fetchedAt: DateTime.now(),
                complete: true,
              ).toJson(),
            ),
            200,
          ),
        ),
      );
      await expectLater(
        wrong.offers(testMarket),
        throwsA(isA<MarketOffersException>()),
      );
      wrong.dispose();
    },
  );
  test('Markets compare whole packs without inventing missing prices', () {
    final now = DateTime(2026, 12, 15, 8);
    final second = OfferMarket.fromLink(
      'https://www.edeka.de/maerkte/071600/angebote/',
    )!;
    final secondOffer = MarketOffer(
      id: 'tomato-2',
      marketId: second.id,
      retailer: second.retailer,
      title: 'Rispentomaten',
      description: '1 kg',
      priceCents: 249,
      packQuantity: 1000,
      packUnit: 'g',
      validFrom: DateTime(2026, 12, 14),
      validTo: DateTime(2026, 12, 16),
      sourceUrl: second.offersUrl,
    );
    OfferBatch batch(
      OfferMarket market,
      List<MarketOffer> offers, {
      int ageHours = 0,
    }) => OfferBatch(
      market: market,
      offers: offers,
      complete: true,
      fetchedAt: now.subtract(Duration(hours: ageHours)),
    );
    final markets = [testMarket, second];
    final first = batch(testMarket, [
      tomatoOffer(day: now),
      tomatoOffer(day: now, price: 99, appOnly: true),
      tomatoOffer(day: now, price: 69, title: 'Tomatenketchup'),
      tomatoOffer(day: now.subtract(const Duration(days: 8)), price: 49),
    ]);
    final prices = compareIngredientOffers(
      item: tomatoes,
      markets: markets,
      batches: {
        testMarket.key: first,
        second.key: batch(second, [secondOffer]),
      },
      now: now,
    );
    expect(prices[testMarket.key]!.packs, 2);
    expect(prices[testMarket.key]!.totalCents, 298);
    expect(prices[second.key]!.totalCents, 249);
    final stale = compareIngredientOffers(
      item: tomatoes,
      markets: markets,
      batches: {
        testMarket.key: first,
        second.key: batch(second, [secondOffer], ageHours: 49),
      },
      now: now,
    );
    expect(stale, contains(second.key));
    expect(stale[second.key], isNull);
  });
}
