part of 'planning_page.dart';

extension _ShoppingListViews on _PlanningPageState {
  bool get realShoppingActive =>
      tab == AppSection.shopping &&
      !shoppingExample &&
      !shoppingOffersVisible &&
      shoppingPage != ShoppingScreen.delivery &&
      cookingSession.page == 0 &&
      !readOnlyShared;

  bool get shoppingAddBlocked =>
      saving ||
      loading ||
      accountLoading ||
      shoppingTransferBusy ||
      loadError != null;

  Widget shoppingListDock() {
    final canTransfer = transferablePurchases.isNotEmpty && !cloudOffline;
    final blocked = shoppingAddBlocked;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Padding(
          key: const ValueKey('shopping-list-dock'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (canTransfer) ...[
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('shopping-finish'),
                    onPressed: blocked ? null : completeShopping,
                    icon: const Icon(Icons.inventory_2_outlined, size: 20),
                    label: const Text(
                      'Einkauf abschließen',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              IconButton.filled(
                key: const ValueKey('shopping-add-item'),
                tooltip: 'Artikel hinzufügen',
                onPressed: blocked ? null : addShoppingItem,
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(48),
                  shape: const CircleBorder(),
                ),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String shoppingEntryCategory(ShoppingPurchase entry) {
    final label =
        this.shoppingCategories[entry.item.ingredientId] ??
        suggestedShoppingCategory(entry.item.name);
    return shoppingCategoryLabels.contains(label) ? label : 'Sonstiges';
  }

  IconData shoppingCategoryIcon(String label) => switch (label) {
    'Gemüse & Obst' => Icons.eco_outlined,
    'Kühlregal' => Icons.kitchen_outlined,
    'Vorratsschrank' => Icons.inventory_2_outlined,
    'Fleisch & Fisch' => Icons.set_meal_outlined,
    _ => Icons.shopping_basket_outlined,
  };

  Widget shoppingEntryRow(ShoppingPurchase entry) {
    final colors = Theme.of(context).colorScheme;
    final done = checked.contains((entry.item.ingredientId, entry.item.unit));
    final recorded = shoppingPurchaseLedger[purchaseLedgerKey(entry.item)] ?? 0;
    final notes = <String>[
      if (entry.stockQuantity > 0)
        '${amountLabel(entry.item.quantity, entry.item.unit)} benötigt · ${amountLabel(entry.stockQuantity, entry.item.unit)} vorhanden',
      if (purchaseQuantity(entry) > entry.quantity + 1e-8)
        '${amountLabel(entry.quantity, entry.item.unit)} kaufen · ${amountLabel(purchaseQuantity(entry) - entry.quantity, entry.item.unit)} übrig',
      if (recorded > 0) 'Bereits in den Vorrat übernommen',
    ];
    Widget quantity() => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: done ? colors.surface : colors.primaryContainer,
        shape: const StadiumBorder(),
      ),
      child: Text(
        done && entry.quantity == 0 && recorded > 0
            ? amountLabel(recorded, entry.item.unit)
            : purchaseLabel(entry),
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: done ? colors.onSurfaceVariant : colors.primary,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: CheckboxListTile(
                key: ValueKey(
                  'shopping-${entry.item.ingredientId}-${entry.item.unit}',
                ),
                contentPadding: const EdgeInsets.only(left: 2),
                controlAffinity: ListTileControlAffinity.leading,
                title: LayoutBuilder(
                  builder: (context, constraints) {
                    final name = Text(
                      entry.item.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done
                            ? colors.onSurfaceVariant
                            : colors.onSurface,
                      ),
                    );
                    if (constraints.maxWidth >= 220 &&
                        MediaQuery.textScalerOf(context).scale(14) <= 18) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: name),
                          const SizedBox(width: 8),
                          quantity(),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, const SizedBox(height: 5), quantity()],
                    );
                  },
                ),
                subtitle: notes.isEmpty
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          notes.join('\n'),
                          style: muted.copyWith(fontSize: 12, height: 1.4),
                        ),
                      ),
                value: done,
                onChanged:
                    saving || loading || loadError != null || readOnlyShared
                    ? null
                    : (value) {
                        final next = Set<(String, String)>.from(checked);
                        final key = (entry.item.ingredientId, entry.item.unit);
                        if (value == true) {
                          next.add(key);
                        } else {
                          next.remove(key);
                        }
                        persist(Map<int, PlannedMeal>.from(plan), next);
                      },
              ),
            ),
            IconButton(
              tooltip: 'Packungsgröße für ${entry.item.name}',
              onPressed: readOnlyPlanning || cloudOffline
                  ? null
                  : () => editShoppingPackage(entry),
              icon: const Icon(Icons.more_horiz, size: 21),
            ),
          ],
        ),
        if (!done && entry.quantity > 0) shoppingOfferSuggestion(entry),
      ],
    );
  }

  Widget shoppingCategoryCard(
    String category,
    List<ShoppingPurchase> entries,
  ) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              Icon(
                shoppingCategoryIcon(category),
                size: 19,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Text('${entries.length}', style: muted.copyWith(fontSize: 12)),
            ],
          ),
        ),
        const Divider(height: 1, indent: 16, endIndent: 16),
        for (var index = 0; index < entries.length; index++) ...[
          if (index > 0) const Divider(height: 1, indent: 54, endIndent: 16),
          shoppingEntryRow(entries[index]),
        ],
      ],
    ),
  );

  Widget shoppingForecast(List<ShoppingPurchase> open) {
    final items = open
        .map(
          (e) => IngredientAmount(
            e.item.ingredientId,
            e.item.name,
            purchaseQuantity(e),
            e.item.unit,
          ),
        )
        .toList();
    final prices = priceHistory;
    final needs = jsonEncode([
      for (final item in items)
        [item.ingredientId, item.name, item.quantity, item.unit],
    ]);
    final forecast = _tabs.forecast.read((
      prices,
      needs,
    ), () => ShoppingForecast.calculate(items, prices));
    final complete = forecast.complete;
    final total = forecast.lines.length;
    final priced = forecast.covered;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PriceCoverage(
          key: ValueKey(marketOffersStorageKey),
          cache: _tabs.regional,
          client: widget.isDemo || cloudOffline ? null : widget.client,
          controller: offersController,
          items: items,
          receipts: prices,
          options: planningOfferOptions,
          pricing: pricingSnapshot,
        ),
        gap(10),
        Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            key: const ValueKey('shopping-forecast'),
            title: Text(
              priced == 0
                  ? 'Persönliche Bonprognose'
                  : 'Bonpreise · ${priced == total ? 'Geschätzt' : 'Teilsumme'} · ${formatEuroCents(forecast.cents)}',
            ),
            subtitle: Text(
              priced == 0
                  ? 'Bonpreise für die Schätzung fehlen'
                  : '$priced von $total Positionen mit Bonpreis',
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Für jede offene Zutat zählt der letzte bekannte Preis pro kg oder Liter. Eingestellte Packungsgrößen sind berücksichtigt. Tagespreise und separate Rabatte können abweichen.',
                style: muted,
              ),
              if (priced == 0)
                const Text(
                  'Importiere im Vorrat einen Bon mit Kaufdatum und ordne den Zutaten Gewicht oder Volumen zu.',
                ),
              if (forecast.markets.isNotEmpty) ...[
                gap(12),
                Text(
                  'Einkauf je Supermarkt',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final market in forecast.markets)
                  Text(
                    '${market.merchant} · ${formatEuroCents(market.cents)}${market.count == total ? '' : ' (Teilsumme für ${market.count}/$total)'}',
                  ),
                if (complete.length < 2)
                  Text(
                    'Für einen Preisvergleich fehlen vollständige Bonpreise von mindestens zwei Märkten.',
                    style: muted,
                  )
                else if (complete.first.cents == complete[1].cents)
                  const Text('Mehrere Märkte sind gleich günstig.')
                else
                  Text(
                    'Bei ${complete.first.merchant} voraussichtlich ${formatEuroCents(complete[1].cents - complete.first.cents)} günstiger als bei ${complete[1].merchant}.',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
              ],
              gap(12),
              Text(
                'Offene Artikel',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final line in forecast.lines) ...[
                gap(6),
                Text(
                  '${line.item.name} · ${amountLabel(line.item.quantity, line.item.unit)}',
                ),
                Text(
                  line.rate == null
                      ? 'Preis offen'
                      : '${formatEuroCents(line.cents!)} · ${line.rate!.merchant} · ${displayDate(DateTime.parse(line.rate!.day))}',
                  style: muted,
                ),
              ],
              TextButton(
                onPressed: showPriceHistory,
                child: const Text('Meine Bonpreise'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> shoppingListView() {
    if (shoppingOffersVisible) {
      return [
        title('Dein Einkauf'),
        gap(8),
        shoppingWeekPicker(),
        gap(16),
        shoppingOffersControls(),
        if (!isGuest) shoppingMarketComparisonButton(),
        gap(16),
        shoppingOfferPlanningAction(),
        OfferBrowser(
          controller: offersController,
          items: isGuest
              ? const <IngredientAmount>[]
              : currentShoppingPurchases
                    .where(
                      (entry) =>
                          entry.quantity > 0 &&
                          !checked.contains((
                            entry.item.ingredientId,
                            entry.item.unit,
                          )),
                    )
                    .map(
                      (entry) => IngredientAmount(
                        entry.item.ingredientId,
                        entry.item.name,
                        entry.quantity,
                        entry.item.unit,
                      ),
                    )
                    .toList(),
          readOnly: readOnlyPlanning || cloudOffline,
          onChoose: (item, offer) async {
            await chooseOfferForIngredient(item, offer);
          },
        ),
      ];
    }
    final entries = currentShoppingPurchases;
    bool done(ShoppingPurchase entry) =>
        checked.contains((entry.item.ingredientId, entry.item.unit));
    final open = entries
        .where((entry) => !done(entry) && entry.quantity > 0)
        .toList();
    final completed = entries.where(done).toList();
    final basket = shoppingBasketItems;
    final catalog = planningIngredientOptions;
    final today = pantryToday;
    final history = jsonEncode([
      shoppingPurchaseLedger,
      pantry,
      basket.map((i) => i.ingredientId).toList(),
    ]);
    final refills = _tabs.refills.read(
      (catalog, today, history),
      () => suggestRefills(
        ledger: shoppingPurchaseLedger,
        catalog: catalog,
        pantry: pantry,
        basket: basket,
        today: today,
      ),
    );
    final covered = entries
        .where((entry) => !done(entry) && entry.quantity == 0)
        .toList();
    final menus = menusThisWeek.where((menu) => menu.confirmed).length;
    final sources = [
      if (plan.isNotEmpty) '${plan.length} Abendessen',
      if (menus > 0) '$menus ${menus == 1 ? 'Menü' : 'Menüs'}',
    ];
    final colors = Theme.of(context).colorScheme;
    return [
      Row(
        children: [
          Expanded(child: kitchenHeading('Dein Einkauf')),
          if (entries.isNotEmpty)
            IconButton.outlined(
              tooltip: 'Einkaufsliste kopieren',
              onPressed: copyShoppingList,
              style: IconButton.styleFrom(
                side: BorderSide(color: colors.outlineVariant),
              ),
              icon: const Icon(Icons.copy_outlined, size: 20),
            ),
        ],
      ),
      if (sources.isNotEmpty)
        Text('Für ${sources.join(' und ')}', style: muted),
      gap(entries.isEmpty ? 2 : 8),
      if (entries.isEmpty)
        weekPicker(compact: true, borderless: true)
      else
        shoppingWeekPicker(),
      gap(entries.isEmpty ? 4 : 16),
      if (saveError != null ||
          liveSyncError != null ||
          loading ||
          saving ||
          loadError != null) ...[
        storageStatus(),
        gap(12),
      ],
      if (menuLoadError != null && activeHouseholdId == null)
        Text(
          'Der Einkauf ist möglicherweise unvollständig: $menuLoadError',
          style: TextStyle(color: colors.error),
        ),
      if (entries.isEmpty) ...[
        emptyKitchenView(
          image: 'assets/images/zutio-shopping.png',
          heading: 'Was möchtest du einkaufen?',
          description: 'Dein Wochenplan bringt die passenden Zutaten direkt auf die Liste.',
          action: 'Wochenplan erstellen',
          icon: Icons.calendar_month_outlined,
          onAction: () => selectTab(AppSection.plan),
          secondary: 'Artikel hinzufügen',
          onSecondary: readOnlyPlanning || readOnlyShared || shoppingAddBlocked
              ? null
              : addShoppingItem,
        ),
      ] else ...[
        Container(
          key: const ValueKey('shopping-progress'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      open.isEmpty
                          ? 'Alles auf der Liste erledigt'
                          : '${open.length} Artikel offen',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    open.isEmpty
                        ? Icons.check_circle_outline
                        : Icons.shopping_bag_outlined,
                    color: colors.primary,
                  ),
                ],
              ),
              gap(5),
              Text(
                '${completed.length} gekauft${covered.isEmpty ? '' : ' · ${covered.length} schon vorhanden'}',
                style: muted,
              ),
              gap(12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (completed.length + covered.length) / entries.length,
                  minHeight: 4,
                  backgroundColor: colors.surface,
                ),
              ),
            ],
          ),
        ),
        if (open.isNotEmpty) ...[gap(10), shoppingForecast(open)],
        gap(16),
        for (final category in shoppingCategoryLabels)
          if (open.any((entry) => shoppingEntryCategory(entry) == category))
            shoppingCategoryCard(
              category,
              open
                  .where((entry) => shoppingEntryCategory(entry) == category)
                  .toList(),
            ),
        gap(12),
        Card(
          margin: EdgeInsets.zero,
          child: SwitchListTile(
            title: const Text('Vorrat berücksichtigen'),
            subtitle: Text(
              shoppingUseStock
                  ? 'Vorhandene Mengen sind abgezogen. Bestand bitte prüfen.'
                  : 'Nur geprüfte Vorräte vom Bedarf abziehen.',
              style: muted.copyWith(fontSize: 12),
            ),
            value: shoppingUseStock,
            onChanged: (value) {
              updateUi(() => shoppingUseStock = value);
              savePreferences();
            },
          ),
        ),
        if (plan.values.any((meal) => meal.shoppingSnapshot != null))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Gericht getauscht: Deine bisherigen Einkaufsmengen und Häkchen bleiben erhalten.',
              style: muted,
            ),
          ),
        gap(12),
        if (covered.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              title: Text('Schon vorhanden (${covered.length})'),
              subtitle: const Text('Kein Einkauf nötig'),
              children: [
                for (final entry in covered)
                  ListTile(
                    title: Text(entry.item.name),
                    trailing: Text(
                      amountLabel(entry.item.quantity, entry.item.unit),
                    ),
                  ),
              ],
            ),
          ),
        if (completed.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              key: const ValueKey('shopping-completed'),
              initiallyExpanded: shoppingShowCompleted,
              onExpansionChanged: (value) => shoppingShowCompleted = value,
              title: Text('Erledigt (${completed.length})'),
              subtitle: const Text('Gekaufte Artikel prüfen oder zurücksetzen'),
              children: [
                for (final entry in completed) shoppingEntryRow(entry),
              ],
            ),
          ),
      ],
      gap(12),
      ExpansionTile(
        dense: true,
        key: const PageStorageKey('shopping-market-options'),
        leading: Icon(Icons.storefront_outlined, color: colors.primary),
        title: const Text('Märkte, Preise & Angebote'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          shoppingOffersControls(showListTab: false),
          if (entries.isNotEmpty) shoppingOfferPriceSummary(entries),
          shoppingMarketComparisonButton(),
        ],
      ),
      if (refills.isNotEmpty)
        Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            key: const PageStorageKey('shopping-assistant'),
            leading: Icon(Icons.lightbulb_outline, color: colors.primary),
            title: const Text('Einkaufsassistent'),
            subtitle: Text('${refills.length} Nachkauf-Tipps'),
            children: [
              for (final suggestion in refills)
                ListTile(
                  title: Text(suggestion.item.name),
                  subtitle: Text(
                    suggestion.stock > 0
                        ? '${amountLabel(suggestion.stock, suggestion.item.unit)} im Vorrat · in ${suggestion.weeks} Wochen gekauft'
                        : 'Kein nutzbarer Vorrat erfasst · in ${suggestion.weeks} Wochen gekauft',
                  ),
                  trailing: IconButton(
                    tooltip: 'Nachkauf übernehmen',
                    onPressed:
                        readOnlyPlanning || cloudOffline || saving || loading
                        ? null
                        : () => addShoppingItem(suggestion: suggestion.item),
                    icon: const Icon(Icons.add_shopping_cart_outlined),
                  ),
                ),
            ],
          ),
        ),
      if (receiptExpensesForWeek.isNotEmpty) ...[
        gap(12),
        budgetCard(compact: true),
      ],
      ListTile(
        dense: true,
        leading: Icon(Icons.repeat, color: colors.primary),
        title: const Text('Wiederkehrende Einkäufe'),
        trailing: const Icon(Icons.chevron_right, size: 20),
        onTap: shoppingTransferBusy ? null : manageRecurringShopping,
      ),
      ExpansionTile(
        title: const Text('Woche & weitere Möglichkeiten'),
        tilePadding: EdgeInsets.zero,
        children: [
          if (plan.containsKey(pantryToday.weekday - 1) &&
              dateKey(week) == dateKey(mondayOf(pantryToday)))
            TextButton.icon(
              onPressed: openTodayCooking,
              icon: const Icon(Icons.restaurant_outlined),
              label: const Text('Heutiges Gericht kochen'),
            ),
          TextButton(
            onPressed: () => updateUi(() {
              if (entries.isEmpty) selectedMarket = 0;
              shoppingExample = true;
              shoppingPage = ShoppingScreen.basket;
            }),
            child: const Text('Händlervergleich ansehen · Demo'),
          ),
          Text(
            'Der Händlervergleich zeigt ausschließlich Beispieldaten.',
            style: muted,
          ),
        ],
      ),
    ];
  }
}
