part of 'planning_page.dart';

enum _ReceiptFilter {
  all('Alle'),
  recognized('Erkannt'),
  review('Zu prüfen'),
  excluded('Abgewählt');

  const _ReceiptFilter(this.label);
  final String label;
}

final _receiptGroceries = {
  for (final name in commonGroceries.keys) productKey(name): name,
};

class _FoodThumbnail extends StatelessWidget {
  const _FoodThumbnail(this.name, {this.size = 46});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final key = productKey(productFamily(name) ?? name);
    final tile = switch (key) {
      'rinderhackfleisch' ||
      'hackfleisch' ||
      'hackfleisch aus rind und schwein roh' ||
      'schweinehackfleisch' => 0,
      'banane' => 1,
      'tomaten' || 'kirschtomaten' => 2,
      'eier' => 3,
      'kartoffeln' => 4,
      'butter' => 5,
      'milch' => 6,
      'salami' || 'baguette salami' => 7,
      'orangen' => 8,
      'zitrone' => 9,
      'limette' => 10,
      'radieschen' => 11,
      'aepfel' => 12,
      'gurke' => 13,
      'brot' || 'vollkornbrot' || 'roggenbrot' => 14,
      'zwiebeln' => 15,
      _ => null,
    };
    final image = switch (key) {
      'spinat' => 'pantry-spinach',
      'champignons' => 'pantry-mushrooms',
      'naturjoghurt' || 'joghurt' => 'pantry-yogurt',
      _ => null,
    };
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: tile != null
          ? ClipRect(
              child: OverflowBox(
                minWidth: size * 4,
                maxWidth: size * 4,
                minHeight: size * 4,
                maxHeight: size * 4,
                alignment: Alignment(
                  (tile % 4) * 2 / 3 - 1,
                  (tile ~/ 4) * 2 / 3 - 1,
                ),
                child: Image.asset(
                  'assets/images/receipt-foods.png',
                  cacheWidth: 768,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                ),
              ),
            )
          : image != null
          ? Image.asset(
              'assets/images/$image.png',
              fit: BoxFit.contain,
              cacheWidth: 180,
              excludeFromSemantics: true,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.inventory_2_outlined,
                color: colors.onSurfaceVariant,
                size: 22,
              ),
            ),
    );
  }
}

extension _ReceiptReview on _PlanningPageState {
  bool get receiptReviewActive =>
      tab == AppSection.pantry &&
      pantryPage == PantryScreen.receipt &&
      cookingSession.page == 0 &&
      !readOnlyPlanning;

  String? _identified(Map<String, dynamic> item) {
    final raw = item['name'] as String;
    if (item['unlinked'] == true || receiptIsDemo) return raw;
    final linked = planningIngredientOptions[item['ingredientId']];
    final family = productFamily(raw);
    if (linked != null) {
      if (family == 'Schlagsahne' && productFamily(linked) == family) {
        return family;
      }
      if (family == 'Eier' && productFamily(linked) == family) return 'Eier';
      if (family == 'Rinderhackfleisch' && productFamily(linked) == family) {
        return family;
      }
      return linked;
    }
    return family ?? _receiptGroceries[productKey(raw)];
  }

  _ReceiptFilter _status(Map<String, dynamic> item) {
    if (item['selected'] == false) return _ReceiptFilter.excluded;
    if (item['quantityConflict'] == true ||
        item['uncertain'] == true ||
        _identified(item) == null) {
      return _ReceiptFilter.review;
    }
    return _ReceiptFilter.recognized;
  }

  Widget receiptHeader() {
    final total = receiptDraft.length;
    final selected = selectedReceiptItems.length;
    final review = receiptDraft
        .where((r) => _status(r) == _ReceiptFilter.review)
        .length;
    final source = receiptIsDemo ? 'Beispiel-Bon' : receiptMerchant;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Zurück zum Vorrat',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () =>
                      updateUi(() => pantryPage = PantryScreen.overview),
                ),
                Expanded(
                  child: Text(
                    'Einkauf überprüfen',
                    style: homeText(
                      22,
                      weight: FontWeight.w700,
                    ).copyWith(letterSpacing: -.6),
                  ),
                ),
                if (!receiptIsDemo)
                  IconButton(
                    tooltip: 'Importoptionen',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed: receiptOptions,
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 11),
              child: Text(
                '$source · $total Artikel · $selected ausgewählt',
                style: muted.copyWith(fontSize: 14),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in _ReceiptFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Material(
                        color: receiptFilter == f
                            ? homeColors.primary
                            : homeColors.surface,
                        shape: StadiumBorder(
                          side: BorderSide(
                            color: receiptFilter == f
                                ? homeColors.primary
                                : homeColors.outlineVariant,
                          ),
                        ),
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => updateUi(() => receiptFilter = f),
                          child: Semantics(
                            selected: receiptFilter == f,
                            button: true,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 11,
                                horizontal: 12,
                              ),
                              child: Text(
                                f == _ReceiptFilter.review
                                    ? '${f.label} $review'
                                    : f.label,
                                style: homeText(
                                  13,
                                  weight: FontWeight.w600,
                                  color: receiptFilter == f
                                      ? homeColors.onPrimary
                                      : homeColors.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> receiptView() {
    final rows = receiptDraft
        .where(
          (r) =>
              receiptFilter == _ReceiptFilter.all ||
              _status(r) == receiptFilter,
        )
        .toList();
    final proposals = <StockRow, ReceiptPackProposal>{
      for (final row in rows)
        if (row['selected'] != false &&
            _status(row) == _ReceiptFilter.recognized)
          row: ?packProposal(row),
    };
    return [
      if (proposals.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.scale_outlined, size: 18),
            label: Text('Packungsgrößen prüfen (${proposals.length})'),
            onPressed: () => reviewPackSizes(proposals),
          ),
        ),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            switch (receiptFilter) {
              _ReceiptFilter.all => 'Keine Artikel auf diesem Bon.',
              _ReceiptFilter.recognized =>
                'Keine ausgewählten Artikel erkannt.',
              _ReceiptFilter.review => 'Keine offenen Produktzuordnungen.',
              _ReceiptFilter.excluded => 'Keine Artikel abgewählt.',
            },
            style: muted,
            textAlign: TextAlign.center,
          ),
        ),
      for (final (i, row) in rows.indexed)
        Builder(
          key: ObjectKey(row),
          builder: (_) => _receiptRow(row, i == 0, i == rows.length - 1),
        ),
      if (receiptFilter == _ReceiptFilter.all && rows.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
          child: Text(
            'Tippe auf einen Artikel, um Menge, Zuordnung und Haltbarkeit zu ändern. Gelb markiert einen offenen Packungsinhalt.',
            style: muted,
          ),
        ),
    ];
  }

  Widget _receiptRow(Map<String, dynamic> item, bool first, bool last) {
    final status = _status(item);
    final selected = status != _ReceiptFilter.excluded;
    final raw = item['name'] as String;
    final name = _identified(item) ?? raw;
    final amount = item['amount'] as String;
    final packs = pantryAmount(item);
    final unknownPack = packs?.$2 == 'Packung';
    final approx = packProposal(item)?.total;
    final caution = status == _ReceiptFilter.review;
    final dark = homeColors.brightness == Brightness.dark;
    final label = !selected
        ? 'Abgewählt'
        : caution
        ? (item['quantityConflict'] == true
              ? 'Menge prüfen'
              : 'Zuordnung prüfen')
        : unknownPack
        ? (approx != null
              ? 'ca. $approx'
              : foodProduct(raw)?.parent == 'Ente'
              ? 'Gewicht ergänzen'
              : 'Inhalt offen')
        : null;
    final ink = !selected
        ? homeColors.onSurfaceVariant
        : caution
        ? (dark ? const Color(0xffffb380) : const Color(0xffa8480b))
        : (dark ? const Color(0xffffd66b) : const Color(0xff82600a));
    final radius = BorderRadius.vertical(
      top: Radius.circular(first ? 21 : 0),
      bottom: Radius.circular(last ? 21 : 0),
    );
    return Material(
      color: homeColors.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (!first)
            Divider(
              indent: 70,
              endIndent: 14,
              height: 1,
              color: homeColors.outlineVariant.withValues(alpha: .62),
            ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => receiptDetails(item),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                    child: LayoutBuilder(
                      builder: (_, constraints) {
                        final small =
                            constraints.maxWidth < 250 ||
                            MediaQuery.textScalerOf(context).scale(14) > 17;
                        final info = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: homeText(
                                16,
                                weight: FontWeight.w700,
                                color: selected
                                    ? homeColors.onSurface
                                    : homeColors.onSurfaceVariant,
                              ),
                            ),
                            if (name != raw)
                              Text(
                                raw,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: muted.copyWith(fontSize: 11.5),
                              ),
                          ],
                        );
                        final qty = Column(
                          crossAxisAlignment: small
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.end,
                          children: [
                            Text(
                              amount,
                              style: homeText(14, weight: FontWeight.w600),
                            ),
                            if (label != null)
                              Text(
                                label,
                                style: homeText(
                                  12,
                                  color: ink,
                                  weight: FontWeight.w600,
                                ),
                              ),
                          ],
                        );
                        return Row(
                          children: [
                            if (constraints.maxWidth >= 180) ...[
                              _FoodThumbnail(name),
                              const SizedBox(width: 11),
                            ],
                            if (small)
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [info, qty],
                                ),
                              )
                            else ...[
                              Expanded(child: info),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 112,
                                ),
                                child: qty,
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              Semantics(
                checked: selected,
                child: IconButton(
                  tooltip: selected ? '$name abwählen' : '$name auswählen',
                  icon: Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 25,
                    color: selected ? homeColors.primary : homeColors.outline,
                  ),
                  onPressed: () => updateUi(() => item['selected'] = !selected),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _productSheet(
    List<Widget> Function(BuildContext, StateSetter) content,
  ) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (inner, redraw) {
        void change(VoidCallback action) {
          if (!mounted || !inner.mounted) return;
          updateUi(action);
          redraw(() {});
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              16 + MediaQuery.viewInsetsOf(inner).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: content(inner, change),
            ),
          ),
        );
      },
    ),
  );

  Future<void> receiptOptions() => _productSheet(
    (sheet, change) => [
      Text('Importoptionen', style: homeText(22, weight: FontWeight.w700)),
      Text(receiptSource, style: muted),
      gap(10),
      if (receiptReplay)
        Text(
          'Nur der Vorrat wird ergänzt. Ausgaben und Bonpreise bleiben unverändert.',
          style: muted,
        ),
      if (!receiptIsDemo &&
          receiptFingerprint != null &&
          !hasArchivedReceipt(receiptFingerprint!))
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Artikel in der Bonhistorie speichern'),
          subtitle: const Text(
            'Die ausgewählten Artikel kannst du im Profil erneut hinzufügen. Die Liste bleibt privat.',
          ),
          value: saveReceiptArticles,
          onChanged: (value) => change(() => saveReceiptArticles = value),
        ),
      if (!receiptIsDemo && !receiptReplay) ...[
        receiptBudgetReview(change),
        gap(12),
        SwitchListTile(
          title: const Text('Bonpreise auf diesem Gerät merken'),
          subtitle: const Text(
            'Für deinen persönlichen Preisvergleich. Nur ausgewählte Artikel, maximal 1.000 Positionen.',
          ),
          value: rememberBonPrices,
          onChanged: (value) => change(() => rememberBonPrices = value),
        ),
        if (rememberBonPrices &&
            offersController.markets.any(
              (m) => m.retailer.label == receiptMerchant,
            ))
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Bon-Filiale (optional)',
            ),
            initialValue: receiptMarketKey ?? '',
            items: [
              const DropdownMenuItem(
                value: '',
                child: Text('Keine Filiale zuordnen'),
              ),
              for (final market in offersController.markets)
                if (market.retailer.label == receiptMerchant)
                  DropdownMenuItem(
                    value: market.key,
                    child: Text(
                      '${market.name} · ${market.address}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
            ],
            onChanged: (key) =>
                change(() => receiptMarketKey = key == '' ? null : key),
          ),
      ],
      gap(12),
      Text(
        'Gleiche Vorräte werden bei gleicher Einheit, gleichem Lagerort und gleichem Haltbarkeitsdatum zusammengeführt. Der Originalbon wird nicht gespeichert.',
        style: muted,
      ),
      gap(12),
      FilledButton(
        onPressed: () => Navigator.pop(sheet),
        child: const Text('Fertig'),
      ),
    ],
  );

  Future<void> receiptDetails(Map<String, dynamic> item) async {
    await _productSheet((sheet, change) {
      void refresh() {
        if (sheet.mounted) change(() {});
      }

      final raw = item['name'] as String;
      final name = _identified(item) ?? raw;
      final selected = item['selected'] != false;
      final expiry = DateTime.tryParse(item['expires'] as String? ?? '');
      final photo = _FoodThumbnail(name, size: 60);
      final previous = receiptIsDemo
          ? null
          : previousBonPrice(item, priceHistory);
      return [
        Row(
          children: [
            photo,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: homeText(21, weight: FontWeight.w700)),
                  if (name != raw) Text(raw, style: muted),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Schließen',
              onPressed: () => Navigator.pop(sheet),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        gap(14),
        if (receiptPriceLabel(item) case final price?)
          Text(price, style: homeText(15, weight: FontWeight.w600)),
        if (previous != null) Text(previous, style: muted),
        if (foodProduct(raw)?.parent == 'Ente' &&
            pantryAmount(item)?.$2 == 'Packung')
          Text('Bitte das Gewicht von der Verpackung ergänzen.', style: muted),
        if (item['correctedFrom'] case final String old)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Die frühere Zuordnung „$old“ passt nicht zum Bon. Bitte prüfe die neue Auswahl.',
              style: muted,
            ),
          ),
        if (item['reviewNote'] != null &&
            (!selected ||
                item['quantityConflict'] == true ||
                item['unclearLabel'] == true))
          Text(item['reviewNote'] as String, style: muted),
        gap(12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.edit_outlined),
          title: Text(item['amount'] as String),
          subtitle: Text(
            '${item['location']} · ${expiry == null ? 'Datum ergänzen' : displayDate(expiry)}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await editPantryProduct(item: item, receipt: true);
            if (!mounted || !sheet.mounted) return;
            if (!receiptDraft.contains(item)) {
              Navigator.pop(sheet);
              return;
            }
            refresh();
          },
        ),
        if (!receiptIsDemo)
          receiptLink(item, planningIngredientOptions, refresh),
        gap(10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('In den Vorrat übernehmen'),
          value: selected,
          onChanged: (value) => change(() => item['selected'] = value),
        ),
        gap(8),
        FilledButton(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('Fertig'),
        ),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: homeColors.error),
          onPressed: () {
            updateUi(() => receiptDraft.remove(item));
            Navigator.pop(sheet);
          },
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Artikel entfernen'),
        ),
      ];
    });
  }

  Widget receiptDock() {
    final count = selectedReceiptItems.length;
    final invalid = receiptRecordExpense && validReceiptExpense == null;
    final summary = receiptReplay
        ? 'Nur Vorrat · keine neue Buchung'
        : receiptRecordExpense
        ? (invalid
              ? 'Bonbetrag prüfen'
              : 'Wochenbudget · ${formatEuroCents(validReceiptExpense!)}')
        : 'Ohne Budgetbuchung';
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 3, 16, 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!receiptIsDemo &&
                  (MediaQuery.sizeOf(context).height > 520 || invalid))
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: receiptOptions,
                  child: Text(
                    summary,
                    style: homeText(
                      13,
                      color: invalid
                          ? homeColors.error
                          : homeColors.onSurfaceVariant,
                    ),
                  ),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 54),
                  shape: const StadiumBorder(),
                ),
                onPressed: receiptCanImport ? importReceipt : null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '$count Artikel übernehmen',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.arrow_forward_rounded, size: 21),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
