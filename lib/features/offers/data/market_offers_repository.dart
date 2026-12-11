import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';

import '../domain/market_offer.dart';
import '../domain/rewe_catalog.dart';

class MarketSearchResult {
  const MarketSearchResult(this.markets, {this.nextPage, this.notice});
  final List<OfferMarket> markets;
  final int? nextPage;
  final String? notice;
}

class MarketOffersException implements Exception {
  const MarketOffersException(this.message, {this.notConfigured = false});
  final String message;
  final bool notConfigured;
  @override
  String toString() => message;
}

abstract class MarketOffersRepository {
  Future<Map<OfferRetailer, bool>> status();
  Future<MarketSearchResult> search(
    OfferRetailer retailer,
    String query, {
    int page = 1,
  });
  Future<OfferBatch> offers(OfferMarket market);
  Future<CatalogStatus> catalog(
    OfferMarket market,
    ReweService service, {
    bool requestImport = false,
  }) async => const CatalogStatus();
  void dispose() {}
}

class HttpMarketOffersRepository extends _JsonMarketOffersRepository {
  HttpMarketOffersRepository({
    required this.endpoint,
    required this.publicKey,
    http.Client? client,
  }) : _client = client ?? http.Client();
  final Uri endpoint;
  final String publicKey;
  final http.Client _client;

  @override
  Future<Map<String, dynamic>> request(Map<String, dynamic> body) async {
    return requestAt(endpoint, body);
  }

  @override
  Future<Map<String, dynamic>> catalogRequest(Map<String, dynamic> body) =>
      requestAt(
        endpoint.replace(
          path: endpoint.path.replaceFirst(
            RegExp(r'market-offers$'),
            'rewe-catalog',
          ),
        ),
        body,
      );

  Future<Map<String, dynamic>> requestAt(
    Uri target,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _client
          .post(
            target,
            headers: {'apikey': publicKey, 'content-type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 90));
      final data = jsonDecode(response.body);
      if (response.statusCode != 200 || data is! Map) {
        throw MarketOffersException(
          data is Map && data['error'] is String ? data['error'] as String : 'Liveangebote sind gerade nicht verfügbar. Den offiziellen Prospekt kannst du öffnen.',
          notConfigured: data is Map && data['code'] == 'not_configured',
        );
      }
      return Map<String, dynamic>.from(data);
    } on MarketOffersException {
      rethrow;
    } catch (_) {
      throw const MarketOffersException(
        'Liveangebote sind gerade nicht verfügbar. Bitte prüfe die Verbindung oder öffne den Originalprospekt.',
      );
    }
  }

  @override
  void dispose() => _client.close();
}

class SupabaseMarketOffersRepository extends _JsonMarketOffersRepository {
  SupabaseMarketOffersRepository(this.client);
  final SupabaseClient client;
  @override
  Future<Map<String, dynamic>> request(Map<String, dynamic> body) async {
    return invoke('market-offers', body);
  }

  @override
  Future<Map<String, dynamic>> catalogRequest(Map<String, dynamic> body) =>
      invoke('rewe-catalog', body);

  Future<Map<String, dynamic>> invoke(
    String function,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await client.functions
          .invoke(function, body: body)
          .timeout(const Duration(seconds: 90));
      return Map<String, dynamic>.from(response.data as Map);
    } on FunctionException catch (error) {
      final data = error.details;
      throw MarketOffersException(
        data is Map && data['error'] is String ? data['error'] as String : 'Liveangebote sind gerade nicht verfügbar. Den offiziellen Prospekt kannst du öffnen.',
        notConfigured: data is Map && data['code'] == 'not_configured',
      );
    } catch (_) {
      throw const MarketOffersException(
        'Liveangebote sind gerade nicht verfügbar. Bitte prüfe die Verbindung oder öffne den Originalprospekt.',
      );
    }
  }
}

abstract class _JsonMarketOffersRepository extends MarketOffersRepository {
  Future<Map<String, dynamic>> request(Map<String, dynamic> body);
  Future<Map<String, dynamic>> catalogRequest(Map<String, dynamic> body);

  @override
  Future<CatalogStatus> catalog(
    OfferMarket market,
    ReweService service, {
    bool requestImport = false,
  }) async {
    final data = await catalogRequest({
      'action': requestImport ? 'request' : 'catalog',
      'market': market.toJson(),
      'service': service.name,
    });
    final raw = data['catalog'];
    final catalog = raw is Map
        ? ReweCatalog.fromJson(Map<String, dynamic>.from(raw))
        : null;
    if (catalog != null &&
        (catalog.market.key != market.key || catalog.service != service)) {
      throw const MarketOffersException(
        'Die Quelle hat einen Katalog für eine andere Filiale oder Einkaufsart geliefert.',
      );
    }
    return CatalogStatus(
      catalog: catalog,
      importsEnabled: data['imports_enabled'] == true,
      jobStatus: (data['job'] as Map?)?['status'] as String?,
      error: (data['job'] as Map?)?['error'] as String?,
    );
  }

  @override
  Future<Map<OfferRetailer, bool>> status() async {
    final data = await request({'action': 'status'});
    return {
      for (final retailer in OfferRetailer.values)
        retailer: (data['configured'] as Map?)?[retailer.name] == true,
    };
  }

  @override
  Future<MarketSearchResult> search(
    OfferRetailer retailer,
    String query, {
    int page = 1,
  }) async {
    final data = await request({
      'action': 'search',
      'retailer': retailer.name,
      'query': query,
      'page': page,
    });
    return MarketSearchResult(
      (data['markets'] as List)
          .map((e) => OfferMarket.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      nextPage: data['next_page'] as int?,
      notice: data['notice'] as String?,
    );
  }

  @override
  Future<OfferBatch> offers(OfferMarket market) async {
    final data = await request({'action': 'offers', 'market': market.toJson()});
    final batch = OfferBatch.fromJson(data);
    if (batch.market.key != market.key) {
      throw const MarketOffersException(
        'Die Quelle hat Angebote für einen anderen Markt geliefert. Bitte erneut versuchen.',
      );
    }
    return batch;
  }
}
