part of 'planning_page.dart';

// Keep online services, local shops and historical estimates separate.
typedef _ShopPrice = ({int cents, String source, DateTime date, bool estimate});
typedef _PriceColumn = ({String name, List<_ShopPrice?> lines});

typedef _RegionData = (List<Map<String, dynamic>>, List<RetailProduct>);

class _RegionalFeed {
  Future<_OpenEstimates>? _open;
  SupabaseClient? _openClient;
  DateTime? _openAt;
  Future<_OpenEstimates> estimates(
    SupabaseClient client, {
    bool refresh = false,
  }) {
    final now = DateTime.now();
    if (refresh ||
        _open == null ||
        client != _openClient ||
        now.difference(_openAt!) >= const Duration(hours: 1)) {
      _openAt = now;
      _openClient = client;
      _open = _OpenEstimates.fetch(client);
    }
    return _open!;
  }

  List<Map<String, dynamic>> national = const [];
  Future<_RegionData>? request;
  DateTime? last;
  SupabaseClient? owner;
  Future<_RegionData> read(SupabaseClient client, bool refresh) {
    final now = DateTime.now();
    if (refresh ||
        request == null ||
        owner != client ||
        now.difference(last!) >= const Duration(hours: 1)) {
      owner = client;
      last = now;
      request = fetch(client);
    }
    return request!;
  }

  Future<_RegionData> fetch(SupabaseClient client) async {
    national = const [];
    try {
      final rows = await client
          .from('retail_reference_prices')
          .select(
            'product,pack_quantity,pack_unit,price_cents,observed_on,ingredient_names,source_url',
          )
          .eq('retailer', 'REWE')
          .eq('country', 'DE')
          .eq('currency', 'EUR')
          .order('observed_on', ascending: false)
          .limit(500)
          .timeout(const Duration(seconds: 5));
      if (owner == client) national = rows;
    } on Exception {
      // Keep other independent price sources usable.
    }
    final rows = await client
        .from('open_price_observations')
        .select('source_id,ean,cents,observed_on,store,postcode,discounted')
        .order('observed_on', ascending: false)
        .limit(100)
        .timeout(const Duration(seconds: 8));
    final products = rows.isEmpty
        ? <RetailProduct>[]
        : await RetailProductRepository(client)
              .load()
              .timeout(const Duration(seconds: 10));
    return (rows, products);
  }
}

class _PriceCoverage extends StatefulWidget {
  const _PriceCoverage({
    super.key,
    required this.client,
    required this.items,
    required this.receipts,
    required this.controller,
    required this.options,
    required this.cache,
    required this.pricing,
  });
  final SupabaseClient? client;
  final List<IngredientAmount> items;
  final List<ReceiptPrice> receipts;
  final MarketOffersController controller;
  final OfferPlanningOptions options;
  final _RegionalFeed cache;
  final PlanningOffers Function(OfferPlanningOptions) pricing;
  @override
  State<_PriceCoverage> createState() => _PriceCoverageState();
}

class _PriceCoverageState extends State<_PriceCoverage> {
  List<Map<String, dynamic>> observations = const [];
  RetailIndex? index;
  bool busy = false, failed = false;
  Timer? timer;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(hours: 1), (_) {
      if (!busy) load();
    });
  }

  @override
  void didUpdateWidget(_PriceCoverage old) {
    super.didUpdateWidget(old);
    if (old.client != widget.client) load();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  _OpenEstimates? openEstimates;
  Future<void> load({bool refresh = false}) async {
    final client = widget.client;
    final request = ++generation;
    setState(() {
      busy = client != null;
      failed = false;
      openEstimates = null;
      observations = const [];
      index = null;
    });
    if (client == null) return;
    unawaited(
      widget.cache.estimates(client, refresh: refresh).then((value) {
        if (mounted && request == generation)
          setState(() => openEstimates = value);
      }),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && request == generation)
        unawaited(widget.controller.checkDueCatalogs());
    });
    try {
      final (rows, products) = await widget.cache.read(client, refresh);
      if (!mounted || generation != request) return;
      setState(() {
        observations = rows;
        index = RetailIndex(products, {});
        busy = false;
      });
    } catch (_) {
      if (mounted && generation == request)
        setState(() {
          failed = true;
          busy = false;
        });
    }
  }

  _ShopPrice? receipt(IngredientAmount item, DateTime now, {String? market}) {
    final need = normalizeQuantity(item.quantity, item.unit);
    if (need == null) return null;
    final rates = <double>[];
    DateTime? latest;
    for (final row in widget.receipts) {
      if (row.ingredient != item.ingredientId ||
          row.day == null ||
          market != null && row.marketKey != market)
        continue;
      final date = DateTime.tryParse(row.day!);
      final amount = parseQuantity(row.amount);
      if (date == null ||
          amount == null ||
          amount.$2 != need.$2 ||
          amount.$1 <= 0)
        continue;
      final age = calendarDay(now) - calendarDay(date);
      if (age < 0 || age > (market == null ? 180 : 30)) continue;
      if (market != null && latest != null) {
        if (date.isBefore(latest)) continue;
        if (date.isAfter(latest)) rates.clear();
      }
      if (latest == null || date.isAfter(latest)) latest = date;
      rates.add(row.cents / amount.$1);
    }
    if (latest == null) return null;
    final cost = need.$1 * rates.reduce((a, b) => a + b) / rates.length;
    if (!cost.isFinite || cost < .5) return null;
    return (
      cents: cost.round(),
      source: market == null
          ? 'Bonmittel · ${rates.length} Positionen bis'
          : 'Filialbon',
      date: latest,
      estimate: true,
    );
  }

  _ShopPrice? reference(IngredientAmount item, DateTime now) {
    final need = normalizeQuantity(item.quantity, item.unit);
    if (widget.client == null ||
        need == null ||
        need.$1 <= 0 ||
        !need.$1.isFinite)
      return null;
    final name = item.name.trim().toLowerCase();
    for (final row in widget.cache.national) {
      if (row['pack_unit'] != need.$2 ||
          !(row['ingredient_names'] as List).contains(name))
        continue;
      final date = DateTime.parse(row['observed_on'] as String);
      final product = row['product'] as String;
      if (!PricePolicy.forProduct(product).usable(date, now, now)) continue;
      final pack = row['pack_quantity'] as int;
      final count = (need.$1 / pack - 1e-9).ceil();
      if (count < 1) continue;
      final source = Uri.tryParse(row['source_url'] as String)?.host;
      return (
        cents: count * (row['price_cents'] as int),
        source:
            'REWE Deutschland · $count × $product ($pack ${need.$2}) · $source',
        date: date,
        estimate: true,
      );
    }
    return null;
  }

  _ShopPrice? regional(IngredientAmount item, DateTime now) {
    final need = normalizeQuantity(item.quantity, item.unit);
    if (need == null) return null;
    for (final row in observations) {
      final product = index?.byBarcode(row['ean'] as String);
      final pack = product?.pack;
      if (product == null ||
          product.ingredientId != item.ingredientId ||
          pack == null ||
          pack.$2 != need.$2 ||
          row['discounted'] == true)
        continue;
      final date = DateTime.parse(row['observed_on'] as String);
      final age = calendarDay(now) - calendarDay(date);
      if (age < 0 || age > 90) continue;
      final count = (need.$1 / pack.$1 - 1e-9).ceil();
      if (count < 1) continue;
      return (
        cents: count * (row['cents'] as int),
        source:
            'Open Prices · ${row['store']} ${row['postcode']} · $count × ${product.label}',
        date: date,
        estimate: true,
      );
    }
    return null;
  }

  _ShopPrice? catalogPrice(PlanningOffers source, IngredientAmount item) {
    _ShopPrice? best;
    if (!source.usesCatalog) return null;
    for (final product
        in source.matches(item).whereType<CatalogPricedOffer>()) {
      final count = product.packsFor(item);
      if (count == null) continue;
      final cost = count * product.priceCents;
      if (best == null || cost < best.cents) {
        best = (
          cents: cost,
          source:
              '${product.promotion ? 'Angebot' : 'Normalpreis'} · $count × ${product.title}',
          date: product.observedAt.toLocal(),
          estimate: product.estimated,
        );
      }
    }
    return best;
  }

  List<_PriceColumn> columns(DateTime now) {
    final ctl = widget.controller;
    final markets = ctl.markets;
    final active = [
      for (final item in widget.items)
        compareIngredientOffers(
          item: item,
          markets: markets,
          batches: ctl.batches,
          now: now,
        ),
    ];
    final result = <_PriceColumn>[];
    for (final market in markets) {
      final name =
          '${market.name} · ${market.address.isEmpty ? market.id : market.address}';
      final lines = <_ShopPrice?>[];
      for (var i = 0; i < widget.items.length; i++) {
        final deal = active[i][market.key];
        lines.add(
          deal == null
              ? receipt(widget.items[i], now, market: market.key)
              : (
                  cents: deal.totalCents,
                  source: 'Angebot · ${deal.packs} × ${deal.offer.title}',
                  date: ctl.batches[market.key]!.fetchedAt,
                  estimate: false,
                ),
        );
      }
      result.add((name: name, lines: lines));
      if (market.retailer != OfferRetailer.rewe) continue;
      for (final service in ReweService.values) {
        if (ctl.catalogs[ctl.catalogKey(market, service)]?.catalog == null)
          continue;
        final source = widget.pricing(
          widget.options.copyWith(
            enabled: true,
            marketKey: market.key,
            service: service,
            useCatalogPrices: true,
            purchaseDate: now,
            includeAppOffers: false,
          ),
        );
        result.add((
          name: '$name · ${service.label}',
          lines: [for (final item in widget.items) catalogPrice(source, item)],
        ));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final now = widget.controller.clock();
      final shops = columns(now);
      final items = widget.items;
      final regionalAllowed = widget.controller.markets.any(
        (m) => RegExp(r'\b14548\b').hasMatch(m.address),
      );
      final fallback = [
        for (final item in items)
          (regionalAllowed ? regional(item, now) : null) ??
              receipt(item, now) ??
              reference(item, now) ??
              openEstimates?.purchase(item),
      ];
      final basket = [
        for (var i = 0; i < items.length; i++)
          fallback[i] ??
              shops
                  .map((shop) => shop.lines[i])
                  .whereType<_ShopPrice>()
                  .firstOrNull,
      ];
      final priced = basket.whereType<_ShopPrice>().toList();
      final sum = priced.fold<int>(0, (n, p) => n + p.cents);
      final covered = List.generate(
        items.length,
        (i) => shops.any((s) => s.lines[i] != null) || fallback[i] != null,
      );
      final count = covered.where((v) => v).length;
      final stores = shops.where((s) => s.lines.any((p) => p != null)).toList();
      final common = [
        for (var i = 0; i < items.length; i++)
          if (stores.length >= 2 && stores.every((s) => s.lines[i] != null)) i,
      ];
      int sharedCost(_PriceColumn shop) =>
          common.fold<int>(0, (n, i) => n + shop.lines[i]!.cents);
      if (common.isNotEmpty)
        stores.sort((a, b) => sharedCost(a).compareTo(sharedCost(b)));
      final color = Theme.of(context).colorScheme.primary;
      Widget row(int i, _ShopPrice? p) => ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(items[i].name),
        subtitle: p == null
            ? null
            : Text('${p.source} · ${formatDisplayDate(p.date)}'),
        trailing: Text(
          p == null
              ? 'Offen'
              : '${p.estimate ? '≈ ' : ''}${formatEuroCents(p.cents)}',
        ),
      );
      return Card(
        margin: EdgeInsets.zero,
        child: ExpansionTile(
          leading: Icon(Icons.storefront_outlined, color: color),
          title: const Text('Preise vergleichen'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$count von ${items.length} Artikeln mit Preis oder Schätzung',
              ),
              if (priced.isNotEmpty)
                Text(
                  '${priced.length == items.length ? 'Einkauf' : 'Teilsumme'} ≈ ${formatEuroCents(sum)}',
                ),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: items.isEmpty ? 0 : count / items.length,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Warenwerte ohne Pfand. ≈ kennzeichnet Schätzungen. Teilsummen können unterschiedliche Artikel enthalten.',
            ),
            if (priced.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Berechnung der Einkaufsschätzung'),
                subtitle: const Text(
                  'Orientierungspreise, ergänzt um den ersten verfügbaren Marktpreis je Artikel. Verschiedene Märkte möglich.',
                ),
                children: [
                  for (var i = 0; i < items.length; i++) row(i, basket[i]),
                ],
              ),
            if (shops.isEmpty)
              const Text(
                'Wähle unter „Märkte, Preise & Angebote“ deine Filialen aus.',
              ),
            if (common.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Gleiche Einkaufsliste · ${common.length} von ${items.length} Artikeln',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(common.map((i) => items[i].name).join(', ')),
              for (final store in stores)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(store.name),
                  trailing: Text(
                    '${common.any((i) => store.lines[i]!.estimate) ? '≈ ' : ''}${formatEuroCents(sharedCost(store))}',
                  ),
                ),
              const Divider(),
            ] else if (stores.length >= 2)
              const Text(
                'Noch keine gemeinsamen Artikel mit vergleichbaren Preisen.',
              ),
            for (final shop in shops) shopTile(shop, row),
            if (openEstimates?.skippedCodes.isNotEmpty ?? false)
              Text(
                '${openEstimates!.skippedCodes.length} Produkte im Preisbestand wegen widersprüchlicher EAN- oder Packungsdaten ausgelassen.',
              ),
            const Text(_openCredit),
            if (count < items.length)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'Preis offen: ${[for (var i = 0; i < items.length; i++)
                    if (!covered[i]) items[i].name].join(', ')}',
                ),
              ),
            if (busy) const LinearProgressIndicator(),
            if (widget.client != null && regionalAllowed)
              TextButton.icon(
                onPressed: busy ? null : () => load(refresh: true),
                icon: const Icon(Icons.sync, size: 18),
                label: Text(
                  failed
                      ? 'Regionalpreise erneut laden'
                      : 'Regionalpreise aktualisieren',
                ),
              ),
            Text(
              'Open Prices · Open Food Facts · ODbL 1.0\nprices.openfoodfacts.org · Pilot 14548 Geltow (25 km). Nur für ausgewählte Filialen mit PLZ 14548 und bestätigter EAN. Bonmittel bis 180 Tage, Filialbons bis 30 Tage.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    },
  );

  Widget shopTile(_PriceColumn shop, Widget Function(int, _ShopPrice?) row) {
    final priced = shop.lines.whereType<_ShopPrice>().toList();
    final sum = priced.fold<int>(0, (n, p) => n + p.cents);
    final complete = priced.length == shop.lines.length;
    final estimate = priced.any((p) => p.estimate);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(shop.name),
      subtitle: Text(
        '${priced.length}/${shop.lines.length} · ${priced.isEmpty ? 'Keine Preise' : "${complete ? 'Warenwert' : 'Teilsumme'} ${estimate ? '≈ ' : ''}${formatEuroCents(sum)}"}',
      ),
      children: [
        for (var i = 0; i < shop.lines.length; i++) row(i, shop.lines[i]),
      ],
    );
  }
}
