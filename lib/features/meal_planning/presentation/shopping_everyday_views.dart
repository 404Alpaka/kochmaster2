part of 'planning_page.dart';

extension _EverydayShoppingViews on _PlanningPageState {
  List<RecurringShoppingItem> get recurringThisWeek =>
      recurringWeekLists[dateKey(week)] ?? recurringShoppingItems;
  List<IngredientAmount> get shoppingAdditionalItems =>
      shoppingAdditionalItemsFor(week);
  List<IngredientAmount> shoppingAdditionalItemsFor(DateTime target) =>
      mergeIngredientAmounts([
        ...menuShoppingItemsFor(target),
        ...pantryShoppingItems,
        ...recurringAmounts(
          recurringWeekLists[dateKey(target)] ?? recurringShoppingItems,
          dateKey(target),
        ),
      ]);
  void ensureRecurringWeek() {
    if (accountConnected && (!accountReady || accountLoading)) return;
    if (recurringShoppingItems.isEmpty ||
        recurringWeekLists.containsKey(dateKey(week)) ||
        readOnlyPlanning ||
        cloudOffline) {
      return;
    }
    recurringWeekLists[dateKey(week)] = List.from(recurringShoppingItems);
    savePreferences();
  }

  String purchaseLedgerKey(IngredientAmount item) =>
      '${dateKey(week)}:${shoppingItemKey(item)}';
  double purchaseQuantity(ShoppingPurchase entry) => packagedShoppingQuantity(
    entry.quantity,
    shoppingPackageSizes[shoppingItemKey(entry.item)],
  );
  String purchaseLabel(ShoppingPurchase entry) {
    final size = shoppingPackageSizes[shoppingItemKey(entry.item)];
    if (size == null || entry.quantity == 0) {
      return amountLabel(entry.quantity, entry.item.unit);
    }
    final count = (purchaseQuantity(entry) / size).round();
    return '$count × ${amountLabel(size, entry.item.unit)}';
  }

  double pendingTransfer(ShoppingPurchase entry) => pendingShoppingTransfer(
    requirement: entry.item.quantity,
    purchase: purchaseQuantity(entry),
    recordedRequirement:
        shoppingPurchaseLedger['${purchaseLedgerKey(entry.item)}:required'] ??
        0,
    recordedPurchase:
        shoppingPurchaseLedger[purchaseLedgerKey(entry.item)] ?? 0,
    useStock: shoppingUseStock,
  );
  List<ShoppingPurchase> get transferablePurchases => currentShoppingPurchases
      .where(
        (e) =>
            checked.contains((e.item.ingredientId, e.item.unit)) &&
            pendingTransfer(e) > 1e-8,
      )
      .toList();

  Future<void> manageRecurringShopping() async {
    final scope = offlineScope;
    final weekKey = dateKey(week);
    final result = await Navigator.of(context)
        .push<List<RecurringShoppingItem>>(
          MaterialPageRoute(
            builder: (_) => RecurringShoppingPage(
              initial: recurringShoppingItems,
              week: weekKey,
              readOnly: readOnlyPlanning || cloudOffline,
              ingredients: [
                for (final recipe in recipes) ...recipe.ingredients,
              ],
            ),
          ),
        );
    if (result == null ||
        !mounted ||
        scope != offlineScope ||
        weekKey != dateKey(week) ||
        readOnlyPlanning ||
        cloudOffline) {
      return;
    }
    final before = shoppingBasketItems;
    update(() {
      recurringShoppingItems
        ..clear()
        ..addAll(result);
      recurringWeekLists[weekKey] = List.from(result);
    });
    final retained = retainCheckedQuantities(
      before,
      shoppingBasketItems,
      checked,
    );
    await persist(Map.from(plan), retained);
    savePreferences();
  }

  Widget recurringShoppingButton() => OutlinedButton.icon(
    onPressed: shoppingTransferBusy ? null : manageRecurringShopping,
    icon: const Icon(Icons.repeat),
    label: const Text('Wiederkehrende Einkäufe'),
  );

  Future<void> editShoppingPackage(ShoppingPurchase entry) async {
    if (readOnlyPlanning || cloudOffline) return;
    final scope = offlineScope;
    final key = shoppingItemKey(entry.item);
    var text = shoppingPackageSizes[key]?.toString() ?? '';
    var category =
        this.shoppingCategories[entry.item.ingredientId] ??
        suggestedShoppingCategory(entry.item.name);
    final form = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(entry.item.name),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: text,
                  decoration: InputDecoration(
                    labelText: 'Inhalt je Packung (${entry.item.unit})',
                    helperText: 'Leer lassen für lose Ware.',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) => text = v.trim(),
                  validator: (_) {
                    final q = double.tryParse(text.replaceAll(',', '.'));
                    return text.isNotEmpty &&
                            (q == null || !q.isFinite || q <= 0)
                        ? 'Bitte eine positive Packungsgröße eingeben.'
                        : null;
                  },
                ),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: category,
                  decoration: const InputDecoration(
                    labelText: 'Einkaufsbereich',
                  ),
                  items: [
                    for (final c in shoppingCategoryLabels)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => category = v!,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Übernehmen'),
          ),
        ],
      ),
    );
    if (accepted != true ||
        !mounted ||
        scope != offlineScope ||
        readOnlyPlanning ||
        cloudOffline) {
      return;
    }
    update(() {
      if (text.isEmpty) {
        shoppingPackageSizes.remove(key);
      } else {
        shoppingPackageSizes[key] = double.parse(text.replaceAll(',', '.'));
      }
      this.shoppingCategories[entry.item.ingredientId] = category;
    });
    savePreferences();
  }

  Future<void> completeShopping() async {
    if (readOnlyPlanning ||
        cloudOffline ||
        shoppingTransferBusy ||
        !await flushAccountData() ||
        !mounted) {
      return;
    }
    final candidates = transferablePurchases;
    if (candidates.isEmpty) return;
    final scope = offlineScope;
    final weekKey = dateKey(week);
    final result = await Navigator.of(context)
        .push<List<PurchasedShoppingAmount>>(
          MaterialPageRoute(
            builder: (_) => PurchaseReviewPage(
              initial: [
                for (final entry in candidates)
                  PurchasedShoppingAmount(
                    item: entry.item,
                    quantity: pendingTransfer(entry),
                    location:
                        suggestedShoppingCategory(entry.item.name) ==
                                'Kühlregal' ||
                            suggestedShoppingCategory(entry.item.name) ==
                                'Fleisch & Fisch'
                        ? 'Kühlschrank'
                        : 'Trocken',
                  ),
              ],
            ),
          ),
        );
    if (result == null ||
        !mounted ||
        scope != offlineScope ||
        weekKey != dateKey(week) ||
        readOnlyPlanning ||
        cloudOffline ||
        shoppingTransferBusy) {
      return;
    }
    update(() {
      shoppingTransferBusy = true;
      pantry = addPurchasedShoppingAmountsToPantry(pantry, result);
      for (final purchase in result) {
        final key = purchaseLedgerKey(purchase.item);
        shoppingPurchaseLedger[key] =
            (shoppingPurchaseLedger[key] ?? 0) + purchase.quantity;
        shoppingPurchaseLedger['$key:required'] = candidates
            .firstWhere(
              (e) => shoppingItemKey(e.item) == shoppingItemKey(purchase.item),
            )
            .item
            .quantity;
      }
    });
    // Stock and its ledger are written together, making retries idempotent.
    savePreferences();
    final success = await flushAccountData();
    if (!mounted) return;
    update(() => shoppingTransferBusy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success ? 'Einkauf in den Vorrat übernommen.' : 'Noch nicht synchronisiert. Bitte über „Erneut speichern“ wiederholen.',
        ),
      ),
    );
  }
}
