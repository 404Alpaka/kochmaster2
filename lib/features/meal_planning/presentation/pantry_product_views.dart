part of 'planning_page.dart';

extension _PantryProductViews on _PlanningPageState {
  ReceiptPrice? _knownPrice(StockRow item) {
    final id = item['ingredientId'];
    final name = productKey(item['name'] as String);
    ReceiptPrice? latest;
    for (final price in priceHistory) {
      if (id != null && price.ingredient != null
          ? price.ingredient != id
          : productKey(price.name) != name) {
        continue;
      }
      if (latest == null || (price.day ?? '').compareTo(latest.day ?? '') > 0) {
        latest = price;
      }
    }
    return latest;
  }

  Future<void> showStockProduct(StockRow item) async {
    if (!pantry.contains(item)) return;
    final scope = receiptScope;
    bool valid() => mounted && scope == receiptScope && pantry.contains(item);
    final price = _knownPrice(item);
    FocusScope.of(context).unfocus();
    await _productSheet((sheet, change) {
      if (!valid()) return [const Text('Der Vorrat hat sich geändert.')];
      final name = item['name'] as String;
      final quantity = pantryAmount(item);
      final blocked = pantryActionsBlocked;
      final suggestion = suggestedStockDate(
        item,
        receiptArchive.where((r) => r.scope == offlineScope),
      );
      final packs = quantity?.$2 == 'Packung' && quantity!.$1 % 1 == 0;
      final step = switch (quantity?.$2) {
        'g' => 50,
        'ml' => 100,
        _ => 1,
      };
      void adjust(int delta) {
        if (!valid() ||
            pantryActionsBlocked ||
            quantity == null ||
            pantryAmount(item) != quantity) {
          return;
        }
        final amount = quantity.$1 + delta;
        if (amount <= 0) return;
        change(() => item['amount'] = amountLabel(amount, quantity.$2));
        savePreferences();
      }

      void leave(VoidCallback action) {
        Navigator.pop(sheet);
        if (valid() && !pantryActionsBlocked) action();
      }

      Future<void> edit(Future<void> Function() action) async {
        if (!valid() || pantryActionsBlocked) return;
        await action();
        if (!sheet.mounted) return;
        if (!valid()) {
          Navigator.pop(sheet);
        } else {
          change(() {});
        }
      }

      Widget line(
        IconData icon,
        String label,
        VoidCallback? action, {
        String? subtitle,
      }) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: homeColors.primary),
        title: Text(label, style: homeText(15, weight: FontWeight.w600)),
        subtitle: subtitle == null
            ? null
            : Text(subtitle, style: muted.copyWith(fontSize: 13)),
        trailing: const Icon(Icons.chevron_right_rounded, size: 20),
        onTap: action,
        enabled: action != null,
      );
      return [
        Row(
          children: [
            _FoodThumbnail(name, size: 62),
            const SizedBox(width: 12),
            Expanded(
              child: Text(name, style: homeText(21, weight: FontWeight.w700)),
            ),
            IconButton(
              tooltip: 'Schließen',
              onPressed: () => Navigator.pop(sheet),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        gap(14),
        Material(
          color: homeColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Um $step ${quantity?.$2 ?? ''} reduzieren',
                onPressed: blocked || quantity == null || quantity.$1 <= step
                    ? null
                    : () => adjust(-step),
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: TextButton(
                  onPressed: blocked
                      ? null
                      : () => edit(() => changePantryAmount(item)),
                  child: Text(
                    item['amount'] as String? ?? 'Menge ergänzen',
                    textAlign: TextAlign.center,
                    style: homeText(17, weight: FontWeight.w700),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Um $step ${quantity?.$2 ?? ''} erhöhen',
                onPressed: blocked || quantity == null
                    ? null
                    : () => adjust(step),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
        if (packs)
          line(
            Icons.scale_outlined,
            'Packungsinhalt ergänzen',
            blocked
                ? null
                : () => edit(() => receiptPackSize(item, inStock: true)),
            subtitle: 'Für den Abgleich mit Rezeptmengen',
          ),
        line(
          Icons.kitchen_outlined,
          pantryStorage(item),
          blocked ? null : () => edit(() => editStockSelection([item])),
          subtitle: 'Lagerort',
        ),
        line(
          Icons.calendar_today_outlined,
          dueLabel(item),
          blocked ? null : () => edit(() => changeExpiry(item)),
          subtitle: suggestion != null
              ? 'Geschätzt aus früheren Einkäufen · ${displayDate(suggestion)}. Verpackung prüfen.'
              : asksForPrintedDate(item)
              ? 'Bitte das Verbrauchsdatum der Verpackung prüfen.'
              : 'Datum auf der Verpackung',
        ),
        if (price != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.receipt_long_outlined,
              color: homeColors.primary,
            ),
            title: Text(
              price.label,
              style: homeText(15, weight: FontWeight.w600),
            ),
            subtitle: Text(
              [
                'Letzter gespeicherter Preis',
                price.merchant,
                price.name,
                if (price.amount.isNotEmpty) price.amount,
                if (price.day != null) displayDate(DateTime.parse(price.day!)),
              ].join(' · '),
            ),
          ),
        gap(6),
        FilledButton.icon(
          onPressed: blocked
              ? null
              : () => leave(() => openPantryRecipes(product: item)),
          icon: const Icon(Icons.restaurant_menu_rounded, size: 19),
          label: const Text(
            'Rezepte damit finden',
            textAlign: TextAlign.center,
          ),
        ),
        gap(6),
        line(
          Icons.done_rounded,
          'Verbraucht',
          blocked ? null : () => leave(() => consumePantryItem(item)),
          subtitle: 'Gesamten Bestand dieses Eintrags entfernen',
        ),
        line(
          Icons.add_shopping_cart_rounded,
          'Auf die Einkaufsliste',
          blocked || readOnlyPlanning || saving || loading
              ? null
              : () => leave(() {
                  final suggestion = IngredientAmount(
                    item['ingredientId'] as String? ??
                        'manual:${name.toLowerCase()}',
                    name,
                    quantity?.$1 ?? 1,
                    quantity?.$2 ?? 'Stück',
                  );
                  addShoppingItem(suggestion: suggestion, fromStock: true);
                }),
        ),
        line(
          Icons.edit_outlined,
          'Lebensmittel bearbeiten',
          blocked ? null : () => leave(() => editPantryProduct(item: item)),
        ),
        line(
          Icons.checklist_rounded,
          'Mehrere auswählen',
          blocked
              ? null
              : () => leave(() => updateUi(() => selectedStock.add(item))),
        ),
        TextButton.icon(
          onPressed: blocked
              ? null
              : () => leave(() => editStockSelection([item], remove: true)),
          style: TextButton.styleFrom(foregroundColor: homeColors.error),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Artikel entfernen'),
        ),
      ];
    });
  }
}
