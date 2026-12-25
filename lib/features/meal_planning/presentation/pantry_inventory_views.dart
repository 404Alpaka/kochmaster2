part of 'planning_page.dart';

extension _PantryInventoryViews on _PlanningPageState {
  void resetPantryView() {
    pantrySearch.clear();
    selectedStock.clear();
    collapsedStorage.clear();
    pantryFilter = 'Alle';
  }

  void _openDates() => updateUi(() {
    selectedStock.clear();
    pantryPage = PantryScreen.expiry;
  });

  List<Widget> populatedPantry() {
    final query = pantrySearch.text.trim();
    final stock = PantryInventory(
      items: pantry,
      receipts: receiptArchive.where((r) => r.scope == offlineScope),
      lastImport: recentReceiptId,
      today: pantryToday,
      filter: pantryFilter,
      search: query,
      ingredients: planningIngredientOptions,
      order: stockOrder,
    );
    final meals = preparedMeals
        .where(
          (meal) =>
              (pantryFilter == 'Alle' || pantryFilter == 'Gekocht') &&
              productKey(meal.name).contains(productKey(query)),
        )
        .toList();
    final selecting = selectedStock.isNotEmpty;
    final packs = <StockRow, ReceiptPackProposal>{
      if (!selecting)
        for (final items in stock.groups.values)
          for (final item in items) item: ?packProposal(item, inStock: true),
    };
    final labels = {
      'Alle',
      ...stock.locations,
      'Gekocht',
      if (stock.hasRecent) PantryInventory.recentLabel,
      pantryFilter,
    };
    final count = stock.groups.values.fold<int>(
      meals.length,
      (n, items) => n + items.length,
    );
    return [
      Row(
        children: [
          Expanded(child: kitchenHeading('Dein Vorrat')),
          IconButton(
            tooltip: 'Haltbarkeit verwalten',
            onPressed: _openDates,
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          IconButton.outlined(
            tooltip: 'Haltbarkeit & Erinnerungen',
            onPressed: showPantryReminderSettings,
            icon: const Icon(Icons.notifications_none_outlined, size: 21),
          ),
        ],
      ),
      Text(
        '${pantry.length} Lebensmittel${preparedMeals.isEmpty ? '' : ' · ${preparedMeals.length} gekocht'}',
        style: muted,
      ),
      gap(14),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('pantry-search'),
              controller: pantrySearch,
              textInputAction: TextInputAction.search,
              onChanged: (_) => updateUi(() {
                selectedStock.clear();
                collapsedStorage.clear();
              }),
              decoration: InputDecoration(
                filled: true,
                fillColor: homeColors.surface,
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Lebensmittel suchen',
                hintMaxLines: 1,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide(color: homeColors.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide(color: homeColors.primary),
                ),
                suffixIcon: pantrySearch.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Suche löschen',
                        onPressed: () => updateUi(() {
                          selectedStock.clear();
                          pantrySearch.clear();
                        }),
                        icon: const Icon(Icons.close, size: 20),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          PopupMenuButton<StockOrder>(
            tooltip: 'Sortieren · ${stockOrder.label}',
            icon: Icon(Icons.sort_rounded, color: homeColors.primary),
            initialValue: stockOrder,
            onSelected: (order) => updateUi(() => stockOrder = order),
            itemBuilder: (_) => [
              for (final value in StockOrder.values)
                CheckedPopupMenuItem(
                  value: value,
                  checked: stockOrder == value,
                  child: Text(value.label),
                ),
            ],
          ),
        ],
      ),
      gap(8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final label in labels)
              Padding(
                padding: const EdgeInsets.only(right: 7),
                child: ChoiceChip(
                  label: Text(label),
                  selected: pantryFilter == label,
                  showCheckmark: false,
                  selectedColor: homeColors.primary,
                  backgroundColor: homeColors.surface,
                  labelStyle: homeText(
                    13,
                    weight: FontWeight.w600,
                    color: pantryFilter == label
                        ? homeColors.onPrimary
                        : homeColors.onSurface,
                  ),
                  onSelected: (_) => updateUi(() {
                    selectedStock.clear();
                    collapsedStorage.remove(label);
                    pantryFilter = label;
                  }),
                ),
              ),
          ],
        ),
      ),
      if (query.isNotEmpty) ...[
        gap(10),
        Text('$count Treffer', style: muted),
      ] else if (pantry.isNotEmpty && pantryFilter != 'Gekocht') ...[
        gap(10),
        _pantryCookLink(),
        if (stock.urgent.isNotEmpty) _urgentStrip(stock.urgent),
      ],
      if (packs.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.scale_outlined, size: 19),
            label: Text('Packungsgrößen prüfen (${packs.length})'),
            onPressed: pantryActionsBlocked
                ? null
                : () => reviewPackSizes(packs, inStock: true),
          ),
        ),
      for (final location in stock.locations)
        if (stock.groups[location] case final items?) ...[
          gap(14),
          _stockHeading(location, items.length),
          if (!collapsedStorage.contains(location))
            for (final item in items)
              Builder(
                key: ObjectKey(item),
                builder: (_) => _stockTile(item, item == items.last),
              ),
        ],
      if (meals.isNotEmpty) ...[
        gap(14),
        _stockHeading('Gekocht', meals.length),
        if (!collapsedStorage.contains('Gekocht'))
          for (final meal in meals)
            Material(
              color: homeColors.surface,
              borderRadius: _bottomCorners(meal == meals.last),
              child: ListTile(
                title: Text(meal.name),
                subtitle: Text('${meal.portions} Portionen · ${meal.location}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: selecting ? null : openPreparedMeals,
              ),
            ),
      ],
      if (count == 0)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Text(
            query.isEmpty
                ? 'Hier ist noch Platz. Füge neue Vorräte hinzu.'
                : 'Keine Treffer. Prüfe deinen Suchbegriff oder den Lagerort.',
            style: muted,
          ),
        ),
      if (!selecting &&
          query.isEmpty &&
          pantryFilter == 'Alle' &&
          (pantry.isNotEmpty ||
              preparedMeals.any((m) => preparedReserved(m) == 0))) ...[
        gap(22),
        FilledButton.icon(
          onPressed: pantryActionsBlocked ? null : clearPantry,
          style: FilledButton.styleFrom(
            backgroundColor: homeColors.error,
            foregroundColor: homeColors.onError,
          ),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Vorrat leeren'),
        ),
      ],
    ];
  }

  Widget _pantryCookLink() {
    final matches = pantryRecipeMatches(servings);
    final ready = matches.where((m) => m.immediatelyCookable).length;
    final close = matches
        .where((m) => m.availableCount > 0 && m.missingCount == 1)
        .length;
    return Material(
      key: const ValueKey('pantry-cook'),
      color: homeColors.primaryContainer,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: homeColors.surface,
          child: Icon(
            Icons.restaurant_menu_rounded,
            color: homeColors.primary,
            size: 20,
          ),
        ),
        title: Text(
          'Was kann ich kochen?',
          style: homeText(
            17,
            weight: FontWeight.w700,
            color: homeColors.onPrimaryContainer,
          ),
        ),
        subtitle: Text(
          ready > 0
              ? '$ready ${ready == 1 ? 'Rezept' : 'Rezepte'} sofort kochbar'
              : close > 0
              ? '$close ${close == 1 ? 'Rezept' : 'Rezepte'} mit nur einer fehlenden Zutat'
              : 'Passende Rezepte aus deinem Vorrat.',
          style: muted.copyWith(fontSize: 13),
        ),
        trailing: const Icon(Icons.chevron_right_rounded, size: 20),
        onTap: selectedStock.isEmpty ? openPantryRecipes : null,
      ),
    );
  }

  Widget _urgentStrip(List<StockRow> items) {
    final scale = MediaQuery.textScalerOf(context);
    final compact =
        MediaQuery.sizeOf(context).width < 380 || scale.scale(14) > 17;
    final canCook = items.any((item) => (daysUntilDue(item) ?? -1) >= 0);
    return Column(
      key: const ValueKey('pantry-urgent'),
      children: [
        gap(10),
        Row(
          children: [
            Expanded(
              child: Text(
                canCook ? 'Bald verbrauchen' : 'Datum prüfen',
                style: homeText(18, weight: FontWeight.w700),
              ),
            ),
            if (canCook)
              IconButton(
                tooltip: 'Resteverwertung',
                icon: Icon(Icons.eco_outlined, color: homeColors.primary),
                onPressed: selectedStock.isEmpty
                    ? () => openPantryRecipes(urgent: true)
                    : null,
              ),
            if (compact)
              IconButton(
                tooltip: 'Alle anzeigen',
                onPressed: _openDates,
                icon: const Icon(Icons.chevron_right_rounded),
              )
            else
              TextButton(
                onPressed: _openDates,
                child: const Text('Alle anzeigen'),
              ),
          ],
        ),
        SizedBox(
          height: 82 + 2.7 * scale.scale(14) + 1.5 * scale.scale(12),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final item = items[i], name = item['name'] as String;
              final overdue = (daysUntilDue(item) ?? 0) < 0;
              return SizedBox(
                width: 108 + scale.scale(14) * 1.5,
                child: Material(
                  color: selectedStock.contains(item)
                      ? homeColors.primaryContainer
                      : overdue
                      ? pantryUrgentSurface
                      : homeColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: selectedStock.isEmpty
                        ? () => showStockProduct(item)
                        : () => _toggleStock(item),
                    onLongPress: pantryActionsBlocked
                        ? null
                        : () => _toggleStock(item),
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: Column(
                        children: [
                          _FoodThumbnail(name, size: 48),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Center(
                              child: Text(
                                name,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: homeText(
                                  14,
                                  weight: FontWeight.w600,
                                ).copyWith(height: 1.2),
                              ),
                            ),
                          ),
                          Text(
                            pantryExpiryBadge(item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: homeText(
                              12,
                              weight: FontWeight.w700,
                              color: overdue
                                  ? homeColors.error
                                  : pantryUrgentInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  BorderRadius _bottomCorners(bool last) =>
      BorderRadius.vertical(bottom: Radius.circular(last ? 22 : 0));

  Widget _stockHeading(String location, int count) {
    final closed = collapsedStorage.contains(location);
    return Material(
      color: homeColors.surface,
      borderRadius: BorderRadius.vertical(
        top: const Radius.circular(22),
        bottom: Radius.circular(closed ? 22 : 0),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(pantryStorageIcon(location), color: homeColors.primary),
        title: Text(location, style: homeText(17, weight: FontWeight.w700)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$count', style: muted),
            Icon(closed ? Icons.expand_more : Icons.expand_less),
          ],
        ),
        onTap: () => updateUi(() {
          if (closed) {
            collapsedStorage.remove(location);
          } else {
            collapsedStorage.add(location);
          }
        }),
      ),
    );
  }

  void _toggleStock(StockRow item) {
    if (pantryActionsBlocked || !pantry.contains(item)) return;
    updateUi(() {
      if (!selectedStock.remove(item)) selectedStock.add(item);
    });
  }

  Widget _stockTile(StockRow item, bool last) {
    final name = item['name'] as String;
    final days = daysUntilDue(item);
    final selected = selectedStock.contains(item);
    final selecting = selectedStock.isNotEmpty;
    final disabled = pantryActionsBlocked;
    void toggle() => _toggleStock(item);
    final pack = selecting ? null : packProposal(item, inStock: true);
    final detail = days != null
        ? pantryExpiryBadge(item)
        : asksForPrintedDate(item)
        ? 'Verbrauchsdatum prüfen'
        : null;
    final amount = Text(
      item['amount'] as String? ?? '',
      style: homeText(14, weight: FontWeight.w600, color: homeColors.primary),
    );
    final editAmount = TextButton(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 5),
      ),
      onPressed: disabled
          ? null
          : selecting
          ? toggle
          : () => changePantryAmount(item),
      child: Tooltip(message: 'Menge ändern: $name', child: amount),
    );
    final compact =
        MediaQuery.textScalerOf(context).scale(14) > 18 ||
        MediaQuery.sizeOf(context).width < 365;
    final tile = Material(
      color: selected ? homeColors.primaryContainer : homeColors.surface,
      child: InkWell(
        onTap: selecting
            ? (disabled ? null : toggle)
            : () => showStockProduct(item),
        onLongPress: disabled ? null : toggle,
        child: Column(
          children: [
            Divider(
              height: 1,
              indent: 68,
              endIndent: 14,
              color: homeColors.outlineVariant.withValues(alpha: .62),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 10, 12, 10),
              child: Row(
                children: [
                  if (selecting)
                    Icon(
                      selected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: homeColors.primary,
                    )
                  else
                    _FoodThumbnail(name, size: 44),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: homeText(15, weight: FontWeight.w600),
                        ),
                        if (compact) editAmount,
                        if (pack != null)
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: disabled
                                ? null
                                : () => receiptPackSize(item, inStock: true),
                            child: Text('Größe prüfen · ca. ${pack.total}'),
                          ),
                        if (detail != null)
                          Text(
                            detail,
                            style: muted.copyWith(
                              fontSize: 12,
                              color: days != null && days < 0
                                  ? homeColors.error
                                  : days == null || days <= 2
                                  ? pantryUrgentInk
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 98),
                      child: editAmount,
                    ),
                  ],
                  if (!selecting)
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 19,
                      color: homeColors.outline,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return ClipRRect(
      borderRadius: _bottomCorners(last),
      child: Dismissible(
        key: ObjectKey(item),
        direction: disabled || selecting
            ? DismissDirection.none
            : DismissDirection.endToStart,
        background: Container(
          color: homeColors.primary,
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 18),
          child: Icon(Icons.done_rounded, color: homeColors.onPrimary),
        ),
        confirmDismiss: (_) async {
          if (mounted && pantry.contains(item) && selectedStock.isEmpty) {
            consumePantryItem(item);
          }
          // The model removes the row and owns undo, including household changes.
          return false;
        },
        child: tile,
      ),
    );
  }

  Widget stockSelectionDock() => SafeArea(
    top: false,
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: homeColors.surface,
        elevation: 3,
        borderRadius: BorderRadius.circular(26),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Auswahl aufheben',
              onPressed: () => updateUi(selectedStock.clear),
              icon: const Icon(Icons.close),
            ),
            Expanded(
              child: Text(
                '${selectedStock.length} ausgewählt',
                style: homeText(14, weight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: 'Lagerort ändern',
              onPressed: pantryActionsBlocked
                  ? null
                  : () => editStockSelection(selectedStock),
              icon: Icon(
                Icons.drive_file_move_outline,
                color: homeColors.primary,
              ),
            ),
            IconButton(
              tooltip: 'Auswahl entfernen',
              onPressed: pantryActionsBlocked
                  ? null
                  : () => editStockSelection(selectedStock, remove: true),
              icon: Icon(Icons.delete_outline, color: homeColors.error),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> editStockSelection(
    Iterable<StockRow> selection, {
    bool remove = false,
  }) async {
    final rows = selection.toList();
    final scope = receiptScope;
    if (pantryActionsBlocked || rows.isEmpty) return;
    final before = jsonEncode(rows);
    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                remove
                    ? '${rows.length} Artikel entfernen?'
                    : 'Lagerort ändern',
                style: homeText(20, weight: FontWeight.w700),
              ),
              gap(10),
              if (remove) ...[
                Text(
                  activeHouseholdId == null
                      ? 'Die Auswahl wird aus deinem Vorrat entfernt.'
                      : 'Die Auswahl wird für alle aus dem gemeinsamen Vorrat entfernt.',
                  style: muted,
                ),
                gap(14),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: homeColors.error,
                    foregroundColor: homeColors.onError,
                  ),
                  onPressed: () => Navigator.pop(sheet, 'delete'),
                  child: const Text('Entfernen'),
                ),
              ] else
                for (final location in {
                  'Kühlschrank',
                  'Gefrierfach',
                  'Trocken',
                  ...pantry.map(pantryStorage),
                })
                  ListTile(
                    leading: Icon(pantryStorageIcon(location)),
                    title: Text(location),
                    onTap: () => Navigator.pop(sheet, location),
                  ),
              TextButton(
                onPressed: () => Navigator.pop(sheet),
                child: const Text('Abbrechen'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted ||
        result == null ||
        scope != receiptScope ||
        pantryActionsBlocked) {
      return;
    }
    if (!rows.every(pantry.contains) || jsonEncode(rows) != before) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Der Vorrat hat sich geändert. Bitte erneut auswählen.',
          ),
        ),
      );
      return;
    }
    updateUi(() {
      if (remove) {
        final removals = rows.toSet();
        pantry.removeWhere(removals.contains);
      } else {
        for (final row in rows) {
          row['location'] = result;
        }
        collapsedStorage.remove(result);
      }
      selectedStock.clear();
    });
    savePreferences();
  }
}
