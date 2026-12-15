import '../../shopping/domain/ingredient_dictionary.dart';
import '../../../core/quantities.dart';
import '../../recipes/domain/recipe.dart';

enum OfferRetailer {
  rewe('REWE', 'https://www.rewe.de/angebote/'),
  edeka('EDEKA', 'https://www.edeka.de/maerkte/suche/');

  const OfferRetailer(this.label, this.searchUrl);
  final String label, searchUrl;
}

Uri? officialOfferUri(String? value, OfferRetailer retailer) {
  final uri = Uri.tryParse(value ?? '');
  return uri != null &&
          uri.scheme == 'https' &&
          uri.userInfo.isEmpty &&
          !uri.hasPort &&
          {'${retailer.name}.de', 'www.${retailer.name}.de'}.contains(uri.host)
      ? uri
      : null;
}

class OfferMarket {
  const OfferMarket({
    required this.retailer,
    required this.id,
    required this.name,
    this.address = '',
    required this.offersUrl,
    required this.flyerUrl,
  });
  final OfferRetailer retailer;
  final String id, name, address, offersUrl, flyerUrl;
  String get key => '${retailer.name}:$id';

  factory OfferMarket.fromJson(Map<String, dynamic> row) {
    final retailer = OfferRetailer.values.byName(row['retailer'] as String);
    final id = row['id'] as String;
    if (!(retailer == OfferRetailer.edeka
                ? RegExp(r'^\d{6}$')
                : RegExp(r'^\d{3,12}$'))
            .hasMatch(id) ||
        officialOfferUri(row['offers_url'] as String?, retailer) == null ||
        officialOfferUri(row['flyer_url'] as String?, retailer) == null) {
      throw const FormatException('Ungültiger Markt.');
    }
    return OfferMarket(
      retailer: retailer,
      id: id,
      name: row['name'] as String,
      address: row['address'] as String? ?? '',
      offersUrl: row['offers_url'] as String,
      flyerUrl: row['flyer_url'] as String,
    );
  }

  static OfferMarket? fromLink(String value, {String name = ''}) {
    for (final retailer in OfferRetailer.values) {
      final uri = officialOfferUri(value.trim(), retailer);
      if (uri == null) continue;
      final parts = uri.pathSegments;
      final valid = retailer == OfferRetailer.edeka
          ? parts.length >= 2 && parts.first == 'maerkte'
          : parts.isNotEmpty &&
                {'angebote', 'marktseite'}.contains(parts.first);
      if (!valid) continue;
      final pattern = retailer == OfferRetailer.edeka
          ? RegExp(r'^\d{6}$')
          : RegExp(r'^\d{3,12}$');
      final ids = parts.where(pattern.hasMatch).toList();
      if (ids.length != 1) continue;
      final id = ids.single;
      final base = retailer == OfferRetailer.edeka
          ? 'https://www.edeka.de/maerkte/$id/'
          : 'https://www.rewe.de/angebote/$id/';
      return OfferMarket(
        retailer: retailer,
        id: id,
        name: name.trim().isEmpty ? '${retailer.label} · $id' : name.trim(),
        offersUrl: retailer == OfferRetailer.edeka ? '${base}angebote/' : base,
        flyerUrl: retailer == OfferRetailer.edeka ? '${base}prospekte/' : base,
      );
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'retailer': retailer.name,
    'id': id,
    'name': name,
    'address': address,
    'offers_url': offersUrl,
    'flyer_url': flyerUrl,
  };
}

class MarketOffer {
  const MarketOffer({
    required this.id,
    required this.marketId,
    required this.retailer,
    required this.title,
    required this.description,
    required this.priceCents,
    required this.validFrom,
    required this.validTo,
    required this.sourceUrl,
    this.appOnly = false,
    this.unitPrice = '',
    this.category = '',
    this.imageUrl,
    this.packQuantity,
    this.packUnit,
    this.bonusCents,
  });
  final String id, marketId, title, description, sourceUrl, unitPrice, category;
  final OfferRetailer retailer;
  final int priceCents;
  final int? bonusCents;
  final DateTime validFrom, validTo;
  final bool appOnly;
  final String? imageUrl, packUnit;
  final double? packQuantity;
  String get key =>
      '${retailer.name}:$marketId:$id:$priceCents:$appOnly:'
      '${_date(validFrom)}:${_date(validTo)}:$packQuantity:$packUnit:$title:$description';
  bool activeOn(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    return !date.isBefore(validFrom) && !date.isAfter(validTo);
  }

  factory MarketOffer.fromJson(Map<String, dynamic> row) {
    final retailer = OfferRetailer.values.byName(row['retailer'] as String);
    final price = row['price_cents'];
    final from = _parseDate(row['valid_from'] as String);
    final to = _parseDate(row['valid_to'] as String);
    if (price is! int ||
        price <= 0 ||
        price > 1000000 ||
        to.isBefore(from) ||
        officialOfferUri(row['source_url'] as String?, retailer) == null) {
      throw const FormatException('Ungültiges Angebot.');
    }
    final pack = (row['pack_quantity'] as num?)?.toDouble();
    final unit = row['pack_unit'] as String?;
    return MarketOffer(
      id: row['id'] as String,
      marketId: row['market_id'] as String,
      retailer: retailer,
      title: row['title'] as String,
      description: row['description'] as String? ?? '',
      priceCents: price,
      validFrom: from,
      validTo: to,
      sourceUrl: row['source_url'] as String,
      appOnly: row['app_only'] == true,
      unitPrice: row['unit_price'] as String? ?? '',
      category: row['category'] as String? ?? '',
      imageUrl: row['image_url'] as String?,
      packQuantity:
          pack != null &&
              pack.isFinite &&
              pack > 0 &&
              {'g', 'ml', 'Stück'}.contains(unit)
          ? pack
          : null,
      packUnit: unit,
      bonusCents: row['bonus_cents'] as int?,
    );
  }

  double? packageFor(IngredientAmount item) {
    final normalized = normalizeQuantity(1, item.unit);
    if (normalized == null ||
        packUnit != normalized.$2 ||
        packQuantity == null) {
      return null;
    }
    return packQuantity! / normalized.$1;
  }

  int? packsFor(IngredientAmount item) {
    final pack = packageFor(item);
    if (pack == null || !item.quantity.isFinite || item.quantity <= 0) {
      return null;
    }
    final count = (item.quantity / pack - 1e-9).ceil();
    return count > 1000000 ? null : count.clamp(1, 1000000);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'market_id': marketId,
    'retailer': retailer.name,
    'title': title,
    'description': description,
    'price_cents': priceCents,
    'valid_from': _date(validFrom),
    'valid_to': _date(validTo),
    'source_url': sourceUrl,
    'app_only': appOnly,
    'unit_price': unitPrice,
    'category': category,
    'image_url': imageUrl,
    'pack_quantity': packQuantity,
    'pack_unit': packUnit,
    'bonus_cents': bonusCents,
  };
}

String _date(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

DateTime _parseDate(String value) {
  final date = DateTime.parse(value);
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) || _date(date) != value) {
    throw const FormatException('Ungültiger Angebotszeitraum.');
  }
  return date;
}

class OfferBatch {
  const OfferBatch({
    required this.market,
    required this.offers,
    required this.fetchedAt,
    required this.complete,
    this.notice,
  });
  final OfferMarket market;
  final List<MarketOffer> offers;
  final DateTime fetchedAt;
  final bool complete;
  final String? notice;
  bool staleAt(DateTime now) =>
      now.difference(fetchedAt) > const Duration(hours: 48) ||
      fetchedAt.isAfter(now.add(const Duration(minutes: 5)));
  factory OfferBatch.fromJson(Map<String, dynamic> row) {
    final market = OfferMarket.fromJson(
      Map<String, dynamic>.from(row['market'] as Map),
    );
    final offers = <MarketOffer>[];
    var complete = row['complete'] == true;
    for (final item in row['offers'] as List) {
      try {
        final offer = MarketOffer.fromJson(
          Map<String, dynamic>.from(item as Map),
        );
        if (offer.marketId == market.id && offer.retailer == market.retailer) {
          offers.add(offer);
        } else {
          complete = false;
        }
      } catch (_) {
        complete = false;
      }
    }
    return OfferBatch(
      market: market,
      offers: offers,
      fetchedAt: DateTime.parse(row['fetched_at'] as String),
      complete: complete,
      notice: row['notice'] as String?,
    );
  }
  Map<String, dynamic> toJson() => {
    'market': market.toJson(),
    'offers': offers.map((e) => e.toJson()).toList(),
    'fetched_at': fetchedAt.toIso8601String(),
    'complete': complete,
    'notice': notice,
  };
}

String offerWords(String value) => value
    .toLowerCase()
    .replaceAll('ä', 'a')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u')
    .replaceAll('ß', 'ss')
    .replaceAll(RegExp('[^a-z0-9]+'), ' ')
    .trim();

/// Suggestions only: narrow product identities prevent soup, ketchup and milk
/// alternatives from becoming an automatic match for fresh vegetables or milk.
bool offerMatches(MarketOffer offer, IngredientAmount item) {
  if (IngredientDictionary({item.ingredientId: item.name})
          .resolve(offer.title) !=
      null) {
    return offer.packageFor(item) != null;
  }
  final name = offerWords(item.name);
  final product = offerWords(offer.title);
  final tokens = product.split(' ').toSet();
  const aliases = <String, Set<String>>{
    'tomaten': {
      'tomaten',
      'tomate',
      'rispentomaten',
      'cherrytomaten',
      'cocktailtomaten',
      'strauchtomaten',
      'datteltomaten',
      'romatomaten',
      'fleischtomaten',
    },
    'kartoffeln': {'kartoffeln', 'speisekartoffeln'},
    'karotten': {'karotten', 'mohren'},
    'zwiebel': {'zwiebeln', 'zwiebel', 'speisezwiebeln'},
    'zwiebeln': {'zwiebeln', 'zwiebel', 'speisezwiebeln'},
    'reis': {'reis', 'basmatireis', 'jasminreis'},
    'nudeln': {'nudeln', 'spaghetti', 'penne', 'fusilli'},
    'hafermilch': {'haferdrink', 'hafermilch'},
  };
  final allowed = aliases[name] ?? {name};
  if (!allowed.any(
    (word) => word.contains(' ') ? product == word : tokens.contains(word),
  )) {
    return false;
  }
  // A single tomato token can describe a flavour or filling. Require a
  // produce label, allowing common variety, origin and packaging terms.
  if (name == 'tomaten' || name == 'tomate') {
    const descriptors = {
      'bio',
      'rewe',
      'beste',
      'wahl',
      'edeka',
      'gut',
      'gunstig',
      'ja',
      'demeter',
      'frisch',
      'frische',
      'rote',
      'gelbe',
      'bunte',
      'lose',
      'mini',
      'cherry',
      'cocktail',
      'rispen',
      'roma',
      'dattel',
      'strauch',
      'am',
      'strauchreif',
      'aus',
      'deutschland',
      'spanien',
      'italien',
      'niederlande',
      'den',
      'niederlanden',
      'marokko',
      'klasse',
      'kl',
      'i',
      'ii',
      'je',
      'ca',
      'g',
      'kg',
      'schale',
      'packung',
    };
    if (tokens.any(
      (word) =>
          !allowed.contains(word) &&
          !descriptors.contains(word) &&
          !RegExp(r'^\d+(g|kg)?$').hasMatch(word),
    )) {
      return false;
    }
  }
  const prepared = {
    'aufstrich',
    'pesto',
    'tortellini',
    'tortelloni',
    'suppe',
    'sauce',
    'sosse',
    'ketchup',
    'gewurz',
    'fix',
    'salat',
    'pizza',
    'eintopf',
    'chips',
    'pueree',
    'puree',
    'drink',
    'waffeln',
    'passiert',
    'passierte',
    'gehackt',
    'gehackte',
    'getrocknet',
    'getrocknete',
    'getrockneten',
    'pulver',
    'mark',
    'konserve',
  };
  if (tokens.any(
    (word) => prepared.contains(word) && !name.split(' ').contains(word),
  )) {
    return false;
  }
  return offer.packageFor(item) != null;
}

class ComparedMarketOffer {
  const ComparedMarketOffer(this.market, this.offer, this.packs);
  final OfferMarket market;
  final MarketOffer offer;
  final int packs;
  int get totalCents => offer.priceCents * packs;
}

/// Comparable offers for the required quantity, not estimates of regular prices.
/// Each market remains represented even if no valid pack price can be verified.
Map<String, ComparedMarketOffer?> compareIngredientOffers({
  required IngredientAmount item,
  required List<OfferMarket> markets,
  required Map<String, OfferBatch> batches,
  required DateTime now,
}) {
  final prices = <String, ComparedMarketOffer?>{};
  for (final market in markets) {
    prices[market.key] = null;
    final batch = batches[market.key];
    if (batch == null || batch.market.key != market.key || batch.staleAt(now)) {
      continue;
    }
    for (final offer in batch.offers) {
      final pack = offer.packageFor(item);
      if (offer.marketId != market.id ||
          offer.retailer != market.retailer ||
          offer.appOnly ||
          offer.bonusCents != null ||
          offer.priceCents <= 0 ||
          !offer.activeOn(now) ||
          officialOfferUri(offer.sourceUrl, offer.retailer) == null ||
          pack == null ||
          !pack.isFinite ||
          pack <= 0 ||
          !offerMatches(offer, item)) {
        continue;
      }
      final packs = offer.packsFor(item);
      if (packs == null) continue;
      final candidate = ComparedMarketOffer(market, offer, packs);
      final previous = prices[market.key];
      if (previous == null || candidate.totalCents < previous.totalCents) {
        prices[market.key] = candidate;
      }
    }
  }
  return prices;
}
