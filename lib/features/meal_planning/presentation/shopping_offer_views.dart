part of 'planning_page.dart';

extension _ShoppingOfferViews on _PlanningPageState {
  String get marketOffersStorageKey =>
      'mise-market-offers:${Uri.encodeComponent(widget.client?.rest.url ?? (widget.isDemo ? 'demo' : AppConfig.url))}:${widget.user?.id ?? 'guest'}';
  String get offerSelectionScope => '$offlineScope:${dateKey(week)}';

  MarketOffersController get offersController {
    _marketOffers ??= MarketOffersController(
      repository:
          widget.offersRepository ??
          (widget.client != null
              ? SupabaseMarketOffersRepository(widget.client!)
              : HttpMarketOffersRepository(
                  endpoint: Uri.parse(
                    '${AppConfig.url}/functions/v1/market-offers',
                  ),
                  publicKey: AppConfig.publishableKey,
                )),
      storageKey: marketOffersStorageKey,
    )..addListener(offersChanged);
    return _marketOffers!;
  }

  Widget shoppingOffersControls({bool showListTab = true}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('shopping-choose-markets'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => OfferMarketsPage(controller: offersController),
            ),
          ),
          icon: const Icon(Icons.storefront_outlined),
          label: Text(
            offersController.markets.isEmpty
                ? 'Märkte wählen'
                : 'Deine Märkte (${offersController.markets.length})',
          ),
        ),
      ),
      TextButton.icon(
        key: const ValueKey('shopping-open-rewe-catalog'),
        icon: const Icon(Icons.inventory_2_outlined),
        label: const Text('REWE-Produktkatalog & Normalpreise'),
        onPressed: () async {
          if (promptGuest(AppSection.shopping)) return;
          final result = await Navigator.of(context).push<OfferPlanningOptions>(
            MaterialPageRoute(
              builder: (_) => ReweCatalogPage(
                controller: offersController,
                service: planningOfferOptions.service,
                ingredients: planningIngredientOptions,
              ),
            ),
          );
          if (mounted && result != null) {
            offersController.updatePlanning(result);
          }
        },
      ),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          if (showListTab)
            ChoiceChip(
              key: const ValueKey('shopping-list-tab'),
              label: const Text('Einkaufsliste'),
              selected: !shoppingOffersVisible,
              onSelected: (_) => updateUi(() => shoppingOffersVisible = false),
            ),
          ChoiceChip(
            key: const ValueKey('shopping-offers-tab'),
            label: const Text('Angebote'),
            selected: shoppingOffersVisible,
            onSelected: (_) => updateUi(() => shoppingOffersVisible = true),
          ),
        ],
      ),
    ],
  );

  MarketOffer? selectedShoppingOffer(IngredientAmount item) {
    final offer = offersController.selected(offerSelectionScope, item);
    if (offer == null) return null;
    final size = shoppingPackageSizes[shoppingItemKey(item)];
    final pack = offer.packageFor(item);
    return size != null && pack != null && sameQuantity(size, pack)
        ? offer
        : null;
  }

  Future<bool> chooseOfferForIngredient(
    IngredientAmount item,
    MarketOffer offer,
  ) async {
    if (promptGuest(AppSection.shopping)) return false;
    if (readOnlyPlanning || cloudOffline || saving || loading) return false;
    final scope = offerSelectionScope;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Für ${item.name} wählen?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(offer.title, style: Theme.of(context).textTheme.titleMedium),
              if (offer.description.isNotEmpty) Text(offer.description),
              const SizedBox(height: 12),
              Text(offerPurchaseNote(offer, item)),
              const SizedBox(height: 12),
              const Text(
                'Bitte Variante und Packungsinhalt mit deiner benötigten Zutat abgleichen.',
              ),
              if (offer.appOnly)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Dieser Preis gilt nur mit der Händler-App und ihren Angebotsbedingungen.',
                  ),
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
            child: const Text('Für Einkauf wählen'),
          ),
        ],
      ),
    );
    if (accepted != true ||
        !mounted ||
        scope != offerSelectionScope ||
        readOnlyPlanning ||
        cloudOffline ||
        saving ||
        loading) {
      return false;
    }
    final current = currentShoppingPurchases
        .where(
          (entry) =>
              entry.item.ingredientId == item.ingredientId &&
              entry.item.unit == item.unit &&
              entry.quantity > 0 &&
              !checked.contains((entry.item.ingredientId, entry.item.unit)),
        )
        .firstOrNull;
    if (current == null ||
        !sameQuantity(current.quantity, item.quantity) ||
        !offersController.activeOffers.any((o) => o.key == offer.key) ||
        !offerMatches(offer, item)) {
      return false;
    }
    final pack = offer.packageFor(item);
    if (pack == null) return false;
    offersController.select(scope, item, offer);
    updateUi(() => shoppingPackageSizes[shoppingItemKey(item)] = pack);
    savePreferences();
    return true;
  }

  Widget shoppingOfferSuggestion(ShoppingPurchase entry) {
    final item = IngredientAmount(
      entry.item.ingredientId,
      entry.item.name,
      entry.quantity,
      entry.item.unit,
    );
    final selected = selectedShoppingOffer(item);
    final matches = offersController.matches(item);
    if (selected == null && matches.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(48, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (selected != null) ...[
            Text(
              '${selected.retailer.label} · ${selected.title}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Text(
              offerPurchaseNote(selected, item),
              style: muted.copyWith(fontSize: 12),
            ),
            if (selected.appOnly)
              Text(
                'Preis nur mit Händler-App',
                style: muted.copyWith(fontSize: 12),
              ),
          ],
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: readOnlyPlanning || cloudOffline || saving || loading
                    ? null
                    : () => chooseShoppingOffer(item),
                icon: const Icon(Icons.local_offer_outlined, size: 16),
                label: Text(
                  selected == null
                      ? (matches.length == 1
                            ? '1 passendes Angebot'
                            : '${matches.length} passende Angebote')
                      : 'Angebot ändern',
                ),
              ),
              if (selected != null)
                TextButton(
                  onPressed: readOnlyPlanning || cloudOffline
                      ? null
                      : () => offersController.select(
                          offerSelectionScope,
                          item,
                          null,
                        ),
                  child: const Text('Auswahl lösen'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> chooseShoppingOffer(IngredientAmount item) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(title: Text('Angebote für ${item.name}')),
          body: AnimatedBuilder(
            animation: offersController,
            builder: (context, _) {
              final matches = offersController.matches(item);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('${amountLabel(item.quantity, item.unit)} benötigt'),
                  gap(12),
                  if (matches.isEmpty)
                    const Text(
                      'Aktuell sind keine passenden Angebote verfügbar.',
                    ),
                  for (final offer in matches)
                    MarketOfferCard(
                      offer: offer,
                      market: offersController.markets.firstWhere(
                        (m) =>
                            m.id == offer.marketId &&
                            m.retailer == offer.retailer,
                      ),
                      quantityNote: offerPurchaseNote(offer, item),
                      onChoose: () async {
                        final chosen = await chooseOfferForIngredient(
                          item,
                          offer,
                        );
                        if (chosen && routeContext.mounted) {
                          Navigator.pop(routeContext);
                        }
                      },
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget shoppingMarketComparisonButton() => TextButton.icon(
    key: const ValueKey('shopping-market-comparison'),
    onPressed: () {
      final controller = offersController;
      final items = [
        for (final entry in currentShoppingPurchases)
          if (entry.quantity > 0 &&
              !checked.contains((entry.item.ingredientId, entry.item.unit)))
            IngredientAmount(
              entry.item.ingredientId,
              entry.item.name,
              entry.quantity,
              entry.item.unit,
            ),
      ];
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Zurück',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(context),
              ),
              title: const Text('Angebote vergleichen'),
            ),
            body: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                final markets = controller.markets.toList();
                final rows = [
                  for (final item in items)
                    (
                      item,
                      compareIngredientOffers(
                        item: item,
                        markets: markets,
                        batches: controller.batches,
                        now: controller.clock(),
                      ),
                    ),
                ];
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                      'Preise für die ganze benötigte Packungsmenge. '
                      'Ähnliche Angebote je Filiale, kein Vergleich der '
                      'Normalpreise. App-Rabatte, Bonus und Pfand sind nicht berücksichtigt.',
                    ),
                    if (markets.length < 2)
                      const ListTile(
                        title: Text('Wähle mindestens zwei Märkte.'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              OfferMarketsPage(controller: controller),
                        ),
                      ),
                      child: const Text('Märkte wählen'),
                    ),
                    if (markets.length >= 2 && items.isEmpty)
                      const ListTile(
                        title: Text(
                          'Keine offenen Artikel auf deiner Einkaufsliste.',
                        ),
                      ),
                    if (markets.length >= 2 && items.isNotEmpty) ...[
                      TextButton.icon(
                        onPressed: controller.loading.isNotEmpty || cloudOffline
                            ? null
                            : controller.refreshAll,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          controller.loading.isNotEmpty
                              ? 'Angebote werden geladen …'
                              : 'Angebote aktualisieren',
                        ),
                      ),
                      for (final market in markets)
                        ListTile(
                          title: Text(
                            '${market.retailer.label} · ${market.name}',
                          ),
                          subtitle: Text(
                            '${rows.where((row) => row.$2[market.key] != null).length}'
                            ' von ${items.length} Artikeln mit Angebotspreis',
                          ),
                        ),
                      for (final (item, prices) in rows)
                        ExpansionTile(
                          title: Text(item.name),
                          subtitle: Text(
                            '${amountLabel(item.quantity, item.unit)} benötigt'
                            ' · ${prices.values.whereType<ComparedMarketOffer>().length}'
                            ' von ${markets.length} Märkten mit Preis',
                          ),
                          children: [
                            for (final market in markets)
                              if (prices[market.key] case final quote?)
                                ListTile(
                                  title: Text(
                                    '${market.retailer.label} · ${market.name}',
                                  ),
                                  subtitle: Text(
                                    '${quote.offer.title} · ${quote.packs} × '
                                    '${amountLabel(quote.offer.packageFor(item)!, item.unit)}'
                                    ' · gültig bis ${offerDate(quote.offer.validTo)}',
                                  ),
                                  trailing: Text(offerMoney(quote.totalCents)),
                                  onTap: () => openOfferLink(
                                    context,
                                    quote.offer.sourceUrl,
                                    quote.offer.retailer,
                                  ),
                                )
                              else
                                ListTile(
                                  title: Text(
                                    '${market.retailer.label} · ${market.name}',
                                  ),
                                  subtitle: const Text(
                                    'Kein vergleichbarer aktueller Preis',
                                  ),
                                ),
                          ],
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
    icon: const Icon(Icons.compare_arrows),
    label: const Text('Angebote vergleichen'),
  );

  Widget shoppingOfferPriceSummary(List<ShoppingPurchase> entries) {
    final catalogPricing = planningOffers;
    if (catalogPricing?.usesCatalog == true) {
      final items = [
        for (final entry in entries)
          if (entry.quantity > 0)
            IngredientAmount(
              entry.item.ingredientId,
              entry.item.name,
              entry.quantity,
              entry.item.unit,
            ),
      ];
      final recipe = Recipe(
        id: 'shopping-cost',
        name: 'Einkauf',
        minutes: 1,
        servings: 1,
        ingredients: items,
        steps: const ['Einkaufen.'],
      );
      return catalogPriceSummary(
        catalogPricing!.quote(
          {0: recipe},
          {0: (catalogPricing.purchaseDate, 1)},
          useStock: false,
        ),
      );
    }
    final required = entries.where((e) => e.quantity > 0).toList();
    var count = 0, cents = 0;
    for (final entry in required) {
      final item = IngredientAmount(
        entry.item.ingredientId,
        entry.item.name,
        entry.quantity,
        entry.item.unit,
      );
      final offer = selectedShoppingOffer(item);
      final packs = offer?.packsFor(item);
      if (offer != null && packs != null) {
        count++;
        cents += offer.priceCents * packs;
      }
    }
    if (count == 0) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${offerMoney(cents)} für ausgewählte Angebote',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              gap(4),
              Text(
                '$count von ${required.length} Artikeln mit Angebotspreis. ${count < required.length ? 'Weitere Preise sind offen.' : 'Weitere Einkäufe und Pfand kommen gegebenenfalls hinzu.'}',
                style: muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
