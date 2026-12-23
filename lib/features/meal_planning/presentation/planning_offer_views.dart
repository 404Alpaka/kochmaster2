part of 'planning_page.dart';

extension _PlanningOfferViews on _PlanningPageState {
  OfferPlanningOptions get planningOfferOptions {
    final options = offersController.planningOptions;
    final today = DateTime(
      pantryToday.year,
      pantryToday.month,
      pantryToday.day,
    );
    final saved = options.purchaseDate;
    final date =
        saved != null &&
            !saved.isBefore(today) &&
            dateKey(mondayOf(saved)) == dateKey(week)
        ? saved
        : (week.isAfter(today) ? week : today);
    final rewe = offersController.markets
        .where((m) => m.retailer == OfferRetailer.rewe)
        .toList();
    return options.copyWith(
      purchaseDate: date,
      marketKey:
          options.marketKey ?? (rewe.length == 1 ? rewe.single.key : null),
    );
  }

  PlanningOffers? get planningOffers {
    final options = planningOfferOptions;
    if (!options.enabled) return null;
    return pricingSnapshot(options, stock: planningResources.stock);
  }

  PlanningOffers pricingSnapshot(
    OfferPlanningOptions options, {
    List<PlanningStock> stock = const [],
  }) {
    return PlanningOffers(
      options: options,
      asOf: offersController.clock(),
      batch: offersController.batches[options.marketKey],
      stock: stock,
      catalog: offersController
          .catalogs['${options.marketKey}:${options.service.name}']
          ?.catalog,
      localApprovals: offersController.catalogApprovals,
      diet:
          planningDiners.any((d) => d.participates && d.diet == 'Vegan') ||
              diet == 'Vegan'
          ? 'Vegan'
          : planningDiners.any((d) => d.participates && d.diet == 'Vegetarisch')
          ? 'Vegetarisch'
          : diet,
      exclusions: {
        ...exclusions,
        ...personalExclusions,
        for (final d in planningDiners.where((d) => d.participates))
          ...d.exclusions,
      },
      budget: planBudget,
    );
  }

  Future<void> preparePlanningOffers() async {
    final market = offersController.markets
        .where(
          (m) =>
              m.key == planningOfferOptions.marketKey &&
              m.retailer == OfferRetailer.rewe,
        )
        .firstOrNull;
    if (market == null) return;
    if (planningOfferOptions.useCatalogPrices) {
      await offersController.refreshCatalog(
        market,
        planningOfferOptions.service,
      );
    }
    final batch = offersController.batches[market.key];
    if (batch == null ||
        offersController.clock().difference(batch.fetchedAt) >
            const Duration(hours: 6)) {
      await offersController.refresh(market);
    }
  }

  Widget shoppingOfferPlanningAction() => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: OutlinedButton.icon(
      key: const ValueKey('shopping-plan-rewe-offers'),
      icon: const Icon(Icons.auto_awesome_outlined),
      label: const Text('Wochenplan nach REWE-Angeboten'),
      onPressed: readOnlyPlanning || cloudOffline || loading || saving
          ? null
          : () async {
              if (!await editFoodPreferences(
                    creatingPlan: true,
                    preferReweOffers: true,
                  ) ||
                  !mounted) {
                return;
              }
              updatePlanning(() {
                tab = AppSection.plan;
                shoppingOffersVisible = false;
              });
              await createProposal();
            },
    ),
  );

  PlanningOfferCart? proposalCart(PlanningOffers? pricing) => draft == null
      ? null
      : pricing?.quote(
          {for (final entry in draft!.entries) entry.key: entry.value.recipe},
          {
            for (final entry in draft!.entries)
              entry.key: (
                week.add(Duration(days: entry.key)),
                entry.value.servings,
              ),
          },
          amounts: {
            for (final entry in draft!.entries)
              entry.key: entry.value.shoppingIngredients.toList(),
          },
        );
  Widget rewePlanningSummary(PlanningOffers? pricing, PlanningOfferCart? cart) {
    final valid = pricing?.available == true;
    if (pricing?.usesCatalog == true && cart != null) {
      return catalogPriceSummary(cart);
    }
    if (cart == null || cart.lines.isEmpty || !valid) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: surveyCard(
          'REWE-Angebote noch nicht berücksichtigt',
          'Für deine Filiale und deinen Einkaufstag fehlen frische, passende Angebote. Dieser Vorschlag nutzt deine übrigen Vorgaben.',
          color: AppColors.cream,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Mit REWE-Angeboten geplant',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              gap(6),
              Text(
                '${cart.marketName} · Einkauf am ${offerDate(cart.purchaseDate)}',
                style: muted,
              ),
              gap(8),
              Text(
                '${offerMoney(cart.totalCents)} für ${cart.lines.length} von ${cart.neededItems} benötigten Zutaten. Weitere Preise und Pfand sind offen.',
              ),
              if (cart.sharedItems > 0)
                Text(
                  '${cart.sharedItems} Angebotszutaten werden für mehrere Gerichte verwendet.',
                ),
              if (cart.excludedMeals > 0)
                Text(
                  '${cart.excludedMeals} Gerichte vor dem Einkaufstag sind dabei nicht bewertet.',
                ),
              if (!cart.completeSource)
                Text(
                  'Die Angebotsquelle kann unvollständig sein.',
                  style: muted,
                ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Passende Produkte & Packungen'),
                children: [
                  for (final line in cart.lines)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(line.offer.title),
                      subtitle: Text(
                        '${line.item.name} · ${offerPurchaseNote(line.offer, line.item)}${line.offer.appOnly ? '\nPreis nur mit Händler-App' : ''}',
                      ),
                      onTap: () => openOfferLink(
                        context,
                        line.offer.sourceUrl,
                        line.offer.retailer,
                      ),
                    ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Produktauswahl und Variante vor dem Einkauf prüfen. Die passenden Angebote findest du auf der Einkaufsliste.',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget catalogPriceSummary(PlanningOfferCart cart) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Mit REWE-Katalogpreisen gerechnet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          gap(6),
          Text(
            '${cart.marketName} · ${planningOfferOptions.service.label} · Einkauf ${offerDate(cart.purchaseDate)}',
          ),
          gap(8),
          Text(
            '${cart.estimated ? 'ca. ' : ''}${offerMoney(cart.totalCents)} Warenwert für ${cart.pricedItems} von ${cart.neededItems} benötigten Zutaten.',
          ),
          Text(
            '${offerMoney(cart.depositCents)} bekanntes Pfand · ${offerMoney(cart.checkoutCents)} bekannte Einkaufskosten.',
          ),
          if (!cart.completePricing)
            const Text(
              'Weitere Preise sind offen. Das ist noch kein vollständiger Einkaufspreis.',
            ),
          if (cart.unknownDeposits)
            const Text(
              'Bei einzelnen Produkten ist das Pfand nicht bestätigt.',
            ),
          if (cart.savingsCents > 0)
            Text(
              '${offerMoney(cart.savingsCents)} Ersparnis gegenüber den Normalpreisen derselben Produkte.',
            ),
          if (cart.estimated)
            const Text(
              'Enthält ältere Normalpreise oder Preise für einen künftigen Einkauf. Bitte vor dem Einkauf prüfen.',
            ),
          if (planBudget != null)
            Text(
              cart.checkoutCents > planBudget! * 100
                  ? '${cart.estimated ? 'Die geschätzten Kosten' : 'Die bekannten Kosten'} überschreiten dein Budget von ${offerMoney((planBudget! * 100).round())}.'
                  : cart.completePricing && !cart.unknownDeposits
                  ? '${cart.estimated ? 'Die Schätzung liegt' : 'Der Warenkorb liegt'} innerhalb deines Planbudgets.'
                  : 'Das Budget ist wegen offener Preise noch nicht vollständig prüfbar.',
            ),
          if (cart.excludedMeals > 0)
            Text(
              '${cart.excludedMeals} Gerichte vor dem Einkaufstag sind nicht enthalten.',
            ),
          if (!cart.completeSource)
            const Text(
              'Der gespeicherte Katalog deckt das Sortiment nur teilweise ab.',
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Produkte, Packungen & Preisstand'),
            children: [
              for (final line in cart.lines)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(line.offer.title),
                  subtitle: Text(
                    '${line.packs} Packungen · ${offerMoney(line.costCents)} · ${amountLabel(line.remainder, line.item.unit)} Rest'
                    '${line.offer is CatalogPricedOffer ? '\n${(line.offer as CatalogPricedOffer).promotion ? 'Angebot' : 'Normalpreis'}  ${(line.offer as CatalogPricedOffer).estimated ? '· geschätzt ' : ''}· beobachtet ${offerDate((line.offer as CatalogPricedOffer).observedAt.toLocal())}' : ''}',
                  ),
                  onTap: () => openOfferLink(
                    context,
                    line.offer.sourceUrl,
                    line.offer.retailer,
                  ),
                ),
            ],
          ),
          const Text(
            'Die Berechnung verwendet bestätigte Produktzuordnungen. Produktvariante und Online-Service vor dem Einkauf prüfen.',
          ),
        ],
      ),
    ),
  );

  Widget rewePlanningReason(int day, PlannedMeal meal) {
    if (!planningOfferOptions.enabled) return const SizedBox();
    final names =
        planningOffers?.recipeOfferNames(
          meal.recipe,
          week.add(Duration(days: day)),
          meal.servings,
        ) ??
        [];
    if (names.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.local_offer_outlined,
            size: 17,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${planningOffers?.usesCatalog == true ? 'REWE-Produkt' : 'REWE-Angebot'} passt: ${names.take(2).join(', ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
