import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/market_offer.dart';
import '../domain/rewe_catalog.dart';
import 'market_offers_controller.dart';
import 'market_offers_widgets.dart';

String nutritionLabel(dynamic raw) {
  if (raw is List) {
    final parts = <String>[];
    for (final section in raw.whereType<Map>()) {
      final values = section['values'];
      if (values is List) {
        parts.add(
          'Je ${section['per'] ?? '100 g/ml'}: ${values.whereType<Map>().map((v) => '${v['name'] ?? ''} ${v['value'] ?? ''} ${v['unit'] ?? ''}').join(' · ')}',
        );
      }
    }
    if (parts.isNotEmpty) return parts.join('\n');
  }
  return 'Ausführliche Nährwertangaben im Originalprodukt.';
}

class ReweCatalogPage extends StatefulWidget {
  const ReweCatalogPage({
    super.key,
    required this.controller,
    this.market,
    this.service = ReweService.pickup,
    this.ingredients = const {},
  });
  final MarketOffersController controller;
  final OfferMarket? market;
  final ReweService service;
  final Map<String, String> ingredients;
  @override
  State<ReweCatalogPage> createState() => _ReweCatalogPageState();
}

class _ReweCatalogPageState extends State<ReweCatalogPage> {
  late OfferMarket? market = widget.market;
  late ReweService service = widget.service;
  String query = '';
  String? ingredient;
  int limit = 30, polls = 0;
  Timer? timer;
  MarketOffersController get controller => widget.controller;
  @override
  void initState() {
    super.initState();
    market ??= controller.markets
        .where((m) => m.retailer == OfferRetailer.rewe)
        .firstOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted &&
          polls++ < 12 &&
          market != null &&
          controller
                  .catalogs[controller.catalogKey(market!, service)]
                  ?.pending ==
              true) {
        load();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load({bool request = false}) async {
    final selected = market;
    if (selected == null) return;
    await controller.refreshCatalog(selected, service, requestImport: request);
  }

  Future<void> approve(CatalogProduct product, bool active) async {
    if (ingredient == null) return;
    if (!active) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            'Als ${widget.ingredients[ingredient] ?? ingredient} verwenden?',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.name),
                Text(
                  '${product.packQuantity ?? '?'} ${product.packUnit ?? ''}',
                ),
                if (product.data['ingredients_text'] != null)
                  Text('Zutaten: ${product.data['ingredients_text']}'),
                Text(
                  'Allergene: ${product.allergens?.join(', ') ?? 'nicht bestätigt'}',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Bitte Produktart, Zutaten und Packungsinhalt prüfen. Diese Auswahl gilt für deine Preisplanung. Geänderte Produktangaben benötigen eine neue Bestätigung.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Zuordnung bestätigen'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    controller.approveCatalogProduct(ingredient!, product, !active);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final markets = controller.markets
          .where((m) => m.retailer == OfferRetailer.rewe)
          .toList();
      if (!markets.any((m) => m.key == market?.key)) market = null;
      final key = market == null ? '' : controller.catalogKey(market!, service);
      final status = controller.catalogs[key];
      final catalog = status?.catalog;
      final options = widget.ingredients.isNotEmpty
          ? widget.ingredients
          : {for (final id in catalog?.candidates.keys ?? <String>[]) id: id};
      final products =
          catalog?.products.values
              .where(
                (p) =>
                    '${p.name} ${p.brand}'.toLowerCase().contains(
                      query.toLowerCase(),
                    ) &&
                    (ingredient == null ||
                        catalog.candidates[ingredient]?.contains(p.id) == true),
              )
              .toList() ??
          <CatalogProduct>[];
      return Scaffold(
        appBar: AppBar(title: const Text('REWE-Produktkatalog')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (markets.isNotEmpty)
                  DropdownButtonFormField<String>(
                    key: ValueKey('catalog-market-${market?.key}'),
                    initialValue: market?.key,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Deine REWE-Filiale',
                    ),
                    items: [
                      for (final m in markets)
                        DropdownMenuItem(
                          value: m.key,
                          child: Text(
                            '${m.name} ${m.address}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (key) {
                      setState(() {
                        market = markets.firstWhere((m) => m.key == key);
                        limit = 30;
                      });
                      load();
                    },
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Filiale per PLZ oder Ort wählen'),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            OfferMarketsPage(controller: controller),
                      ),
                    );
                    if (!mounted) return;
                    setState(() {
                      market ??= controller.markets
                          .where((m) => m.retailer == OfferRetailer.rewe)
                          .firstOrNull;
                    });
                    await load();
                  },
                ),
                DropdownButtonFormField<ReweService>(
                  key: ValueKey('catalog-service-${service.name}'),
                  initialValue: service,
                  decoration: const InputDecoration(labelText: 'Einkaufsart'),
                  items: [
                    for (final s in ReweService.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (s) {
                    if (s == null) return;
                    setState(() => service = s);
                    load();
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Onlinepreise gelten für die gewählte Filiale und den gewählten Service. Preise an der Ladenkasse können abweichen.',
                ),
                if (controller.catalogLoading.contains(key))
                  const LinearProgressIndicator(),
                if (controller.catalogErrors[key] case final error?)
                  Text(error),
                if (status?.pending == true)
                  const Text(
                    'Der Katalog wird im Hintergrund eingelesen. Du kannst die App währenddessen weiter verwenden.',
                  ),
                if (status?.jobStatus == 'failed')
                  Text(
                    status?.error ?? 'Import unterbrochen. Der vorherige Stand bleibt erhalten.',
                  ),
                if (catalog != null)
                  Text(
                    '${catalog.products.length} Produkte · Stand ${offerDate(catalog.fetchedAt)} · ${catalog.complete ? 'gewählter Importbereich durchlaufen' : 'teilweise eingelesen'}',
                  ),
                if (catalog != null && catalog.products.isNotEmpty)
                  Text(
                    '${catalog.products.values.where((p) => p.scopeMatches && p.available && p.regularUsable(controller.clock(), controller.clock())).length} nutzbare Normalpreise · ${catalog.products.values.where((p) => p.reviewDue(controller.clock())).length} zur Prüfung fällig',
                  ),
                if (catalog == null && status?.pending != true)
                  const Text(
                    'Für diese Filiale und Einkaufsart ist noch kein Produktkatalog gespeichert.',
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      key: const ValueKey('catalog-refresh'),
                      onPressed:
                          market == null ||
                              controller.catalogLoading.contains(key)
                          ? null
                          : () => load(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Stand laden'),
                    ),
                    if (status?.importsEnabled == true)
                      TextButton.icon(
                        key: const ValueKey('catalog-request'),
                        onPressed:
                            market == null ||
                                status?.pending == true ||
                                controller.catalogLoading.contains(key)
                            ? null
                            : () {
                                polls = 0;
                                load(request: true);
                              },
                        icon: const Icon(Icons.cloud_download_outlined),
                        label: const Text(
                          'Katalog für diese Filiale aktualisieren',
                        ),
                      ),
                  ],
                ),
                if (status != null && !status.importsEnabled)
                  const Text(
                    'Neue Katalogimporte sind auf dem Server noch nicht freigeschaltet.',
                  ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('catalog-search'),
                  decoration: const InputDecoration(
                    labelText: 'Produkt suchen',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (s) => setState(() {
                    query = s;
                    limit = 30;
                  }),
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey('catalog-ingredient-$ingredient'),
                  initialValue: ingredient,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Rezeptzutat zuordnen',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('Alle Zutaten'),
                    ),
                    for (final e in options.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (id) => setState(() {
                    ingredient = id;
                    limit = 30;
                  }),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Suchtreffer werden erst nach bestätigter Zuordnung für Rezeptpreise verwendet.',
                  ),
                ),
                for (final p in products.take(limit))
                  Card(
                    child: ExpansionTile(
                      title: Text(p.name),
                      subtitle: Text(
                        '${p.packQuantity ?? '?'} ${p.packUnit ?? ''} · Normalpreis ${p.regularCents == null ? 'offen' : offerMoney(p.regularCents!)} · ${p.priceStatus(controller.clock())}',
                      ),
                      childrenPadding: const EdgeInsets.all(16),
                      children: [
                        if (p.regularCents != null)
                          Text(
                            'Normalpreis vom ${offerDate(p.regularObservedAt.toLocal())} · ${p.policy.label} · Prüfung nach ${p.policy.reviewDays} Tagen · Schätzung bis maximal ${p.policy.maxDays} Tage',
                          ),
                        if (p.currentCents != null)
                          Text(
                            'Zuletzt beobachteter Preis: ${offerMoney(p.currentCents!)}',
                          ),
                        if (p.offerTo != null)
                          Text(
                            'Angebot bis ${offerDate(p.offerTo!)}${p.appOnly ? ' · nur mit Händler-App' : ''}',
                          ),
                        Text(
                          'Pfand: ${p.depositCents == null ? 'nicht bestätigt' : offerMoney(p.depositCents!)}',
                        ),
                        if (p.data['ingredients_text'] != null)
                          Text('Zutaten: ${p.data['ingredients_text']}'),
                        Text(
                          'Allergene: ${p.allergens?.join(', ') ?? 'nicht bestätigt'}',
                        ),
                        if (p.data['nutrition'] != null)
                          Text(nutritionLabel(p.data['nutrition'])),
                        TextButton(
                          onPressed: () => openOfferLink(
                            context,
                            p.sourceUrl,
                            OfferRetailer.rewe,
                          ),
                          child: const Text('Originalprodukt öffnen'),
                        ),
                        if (ingredient != null)
                          Builder(
                            builder: (context) {
                              final own = controller
                                  .catalogApprovals['$ingredient:${p.id}'];
                              final active =
                                  own != '!${p.fingerprint}' &&
                                  (own == p.fingerprint ||
                                      catalog!.approved[ingredient]?.contains(
                                            p.id,
                                          ) ==
                                          true);
                              return OutlinedButton(
                                key: ValueKey('catalog-map-${p.id}'),
                                onPressed: () => approve(p, active),
                                child: Text(
                                  active
                                      ? 'Zuordnung aufheben'
                                      : 'Für ${options[ingredient]} bestätigen',
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                if (products.length > limit)
                  TextButton(
                    onPressed: () => setState(() => limit += 30),
                    child: const Text('Weitere Produkte anzeigen'),
                  ),
                if (catalog != null && products.isEmpty)
                  const Text('Keine passenden Produkte in diesem Datenstand.'),
              ],
            ),
          ),
        ),
        bottomNavigationBar: market == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton(
                    key: const ValueKey('catalog-use-prices'),
                    onPressed: () => Navigator.pop(
                      context,
                      controller.planningOptions.copyWith(
                        enabled: true,
                        useCatalogPrices: true,
                        marketKey: market!.key,
                        service: service,
                      ),
                    ),
                    child: const Text('Mit diesen Katalogpreisen planen'),
                  ),
                ),
              ),
      );
    },
  );
}
