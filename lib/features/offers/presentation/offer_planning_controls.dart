import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../meal_planning/domain/planning_offers.dart';
import '../domain/market_offer.dart';
import '../domain/rewe_catalog.dart';
import 'rewe_catalog_page.dart';
import 'market_offers_controller.dart';
import 'market_offers_widgets.dart';

class OfferPlanningControls extends StatelessWidget {
  const OfferPlanningControls({
    super.key,
    required this.controller,
    required this.options,
    required this.onChanged,
    required this.week,
    this.ingredients = const {},
  });
  final MarketOffersController controller;
  final OfferPlanningOptions options;
  final ValueChanged<OfferPlanningOptions> onChanged;
  final DateTime week;
  final Map<String, String> ingredients;

  void refresh(OfferMarket? market) {
    if (market == null) return;
    final batch = controller.batches[market.key];
    if (batch == null ||
        controller.clock().difference(batch.fetchedAt) >
            const Duration(hours: 6)) {
      unawaited(controller.refresh(market));
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final markets = controller.markets
          .where((m) => m.retailer == OfferRetailer.rewe)
          .toList();
      final selected = markets
          .where((m) => m.key == options.marketKey)
          .firstOrNull;
      final date = options.purchaseDate ?? controller.clock();
      final contextOffers = PlanningOffers(
        options: options,
        asOf: controller.clock(),
        batch: selected == null ? null : controller.batches[selected.key],
        catalog: selected == null
            ? null
            : controller
                  .catalogs[controller.catalogKey(selected, options.service)]
                  ?.catalog,
        localApprovals: controller.catalogApprovals,
      );
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                key: const ValueKey('planning-use-rewe-offers'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Nach REWE-Angeboten planen'),
                subtitle: const Text(
                  'Gerichte mit passenden Angeboten bevorzugen und Packungen über mehrere Tage nutzen.',
                ),
                value: options.enabled,
                onChanged: (value) {
                  final market =
                      selected ?? (markets.length == 1 ? markets.first : null);
                  onChanged(
                    options.copyWith(
                      enabled: value,
                      marketKey: market?.key,
                      purchaseDate: date,
                    ),
                  );
                  if (value) refresh(market);
                },
              ),
              if (options.enabled) ...[
                SwitchListTile(
                  key: const ValueKey('planning-use-catalog-prices'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Normalpreise und Angebote aus dem Produktkatalog',
                  ),
                  subtitle: const Text(
                    'Den Einkauf mit bestätigten Produkten der gewählten Filiale berechnen.',
                  ),
                  value: options.useCatalogPrices,
                  onChanged: (value) {
                    onChanged(options.copyWith(useCatalogPrices: value));
                    if (value && selected != null) {
                      unawaited(
                        controller.refreshCatalog(selected, options.service),
                      );
                    }
                  },
                ),
                if (options.useCatalogPrices) ...[
                  DropdownButtonFormField<ReweService>(
                    key: ValueKey(
                      'planning-price-service-${options.service.name}',
                    ),
                    initialValue: options.service,
                    decoration: const InputDecoration(labelText: 'Preise für'),
                    items: [
                      for (final s in ReweService.values)
                        DropdownMenuItem(value: s, child: Text(s.label)),
                    ],
                    onChanged: (s) {
                      if (s == null) return;
                      onChanged(options.copyWith(service: s));
                      if (selected != null) {
                        unawaited(controller.refreshCatalog(selected, s));
                      }
                    },
                  ),
                  TextButton.icon(
                    key: const ValueKey('planning-open-catalog'),
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('Produktkatalog & Zutatenzuordnung'),
                    onPressed: () async {
                      final result = await Navigator.of(context)
                          .push<OfferPlanningOptions>(
                            MaterialPageRoute(
                              builder: (_) => ReweCatalogPage(
                                controller: controller,
                                market: selected,
                                service: options.service,
                                ingredients: ingredients,
                              ),
                            ),
                          );
                      if (context.mounted && result != null) {
                        onChanged(
                          options.copyWith(
                            enabled: true,
                            useCatalogPrices: true,
                            marketKey: result.marketKey,
                            service: result.service,
                          ),
                        );
                      }
                    },
                  ),
                  const Text(
                    'Katalogpreise gelten für den gewählten Online-Service. Fehlende Zuordnungen und Preise bleiben offen.',
                  ),
                ],
                const SizedBox(height: 12),
                if (markets.isNotEmpty)
                  DropdownButtonFormField<String>(
                    key: ValueKey('planning-market-${selected?.key}'),
                    initialValue: selected?.key,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Deine REWE-Filiale',
                    ),
                    items: [
                      for (final market in markets)
                        DropdownMenuItem(
                          value: market.key,
                          child: Text(
                            market.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (key) {
                      onChanged(options.copyWith(marketKey: key));
                      refresh(markets.where((m) => m.key == key).firstOrNull);
                      final market = markets
                          .where((m) => m.key == key)
                          .firstOrNull;
                      if (options.useCatalogPrices && market != null) {
                        unawaited(
                          controller.refreshCatalog(market, options.service),
                        );
                      }
                    },
                  ),
                OutlinedButton.icon(
                  key: const ValueKey('planning-choose-offer-market'),
                  icon: const Icon(Icons.storefront_outlined),
                  label: Text(
                    markets.isEmpty ? 'REWE-Markt wählen' : 'Märkte verwalten',
                  ),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            OfferMarketsPage(controller: controller),
                      ),
                    );
                    if (!context.mounted) return;
                    final current = controller.markets
                        .where((m) => m.retailer == OfferRetailer.rewe)
                        .toList();
                    if (!current.any((m) => m.key == options.marketKey) &&
                        current.length == 1) {
                      onChanged(
                        options.copyWith(marketKey: current.single.key),
                      );
                      refresh(current.single);
                    }
                  },
                ),
                TextButton.icon(
                  key: const ValueKey('planning-offer-purchase-date'),
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text('Einkauf am ${offerDate(date)}'),
                  onPressed: () async {
                    final now = controller.clock();
                    final today = DateTime(now.year, now.month, now.day);
                    final end = week.add(const Duration(days: 6));
                    final last =
                        end.isAfter(today.add(const Duration(days: 90)))
                        ? end
                        : today.add(const Duration(days: 90));
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date.isBefore(today) ? today : date,
                      firstDate: today,
                      lastDate: last,
                    );
                    if (context.mounted && picked != null) {
                      onChanged(options.copyWith(purchaseDate: picked));
                    }
                  },
                ),
                SwitchListTile(
                  key: const ValueKey('planning-include-app-offers'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('REWE-App-Angebote berücksichtigen'),
                  subtitle: const Text(
                    'Nur einschalten, wenn du die jeweiligen App-Bedingungen erfüllen möchtest.',
                  ),
                  value: options.includeAppOffers,
                  onChanged: (value) =>
                      onChanged(options.copyWith(includeAppOffers: value)),
                ),
                if (selected != null &&
                    controller.loading.contains(selected.key))
                  const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Text(
                  options.useCatalogPrices && contextOffers.usesCatalog
                      ? '${contextOffers.offers.length} Produkte mit frischem Preisstand. Bestätigte Zutatenzuordnungen werden für die Planung verwendet.'
                      : contextOffers.available
                      ? '${contextOffers.offers.length} Angebote sind für diesen Einkaufstag gültig.'
                      : 'Für diese Auswahl liegen noch keine frischen, gültigen Angebote vor. Ohne Angebotsdaten wird ein normaler Vorschlag erstellt.',
                ),
                if (selected != null && controller.errors[selected.key] != null)
                  Text(controller.errors[selected.key]!),
                const SizedBox(height: 8),
                const Text(
                  'Vorräte, Essenswünsche und feste Ausschlüsse gelten weiter. Nicht zugeordnete oder fehlende Preise bleiben offen.',
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
