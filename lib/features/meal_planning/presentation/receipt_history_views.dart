part of 'planning_page.dart';

extension _ReceiptHistoryViews on _PlanningPageState {
  String get priceHistoryKey => 'receipt-prices-v1:$marketOffersStorageKey';
  List<ReceiptPrice> get priceHistory {
    final key = priceHistoryKey;
    final raw = LocalStore.instance.read(key);
    return _tabs.prices.read((key, raw), () => ReceiptPrice.read(raw));
  }

  String? previousBonPrice(
    Map<String, dynamic> item,
    List<ReceiptPrice> history,
  ) {
    if (history.isEmpty) return null;
    final current = ReceiptPrice.record([item], receiptMerchant, receiptDay);
    if (current.isEmpty) return null;
    final old = current.first.previous(history);
    if (old == null) return null;
    return 'Zuletzt für diese Zutat bei ${old.merchant} am ${displayDate(DateTime.parse(old.day!))} · ${old.name} · ${old.label}';
  }

  Future<void> showReceiptArchive() async {
    if (promptGuest(AppSection.pantry)) return;
    final scope = receiptScope;
    final entries = receiptArchive
        .where((entry) => entry.scope == offlineScope)
        .toList();
    final known = entries.map((entry) => entry.id).toSet();
    final prior =
        receiptExpenses.entries
            .where(
              (e) =>
                  !known.contains(e.key) && importedReceiptIds.contains(e.key),
            )
            .map((e) => e.value)
            .toList()
          ..sort(
            (a, b) => b['week'].toString().compareTo(a['week'].toString()),
          );
    final catalog = planningIngredientOptions;
    final canImport = !pantryActionsBlocked && !readOnlyPlanning;
    final result = await showModalBottomSheet<({ArchivedReceipt? receipt, bool remove})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: .85,
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Bonhistorie',
                      style: homeText(25, weight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheet),
                    tooltip: 'Schließen',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                activeHouseholdId == null
                    ? 'Deine Einkäufe im privaten Bereich'
                    : 'Deine Einkäufe für diesen Haushalt',
                style: muted,
              ),
              gap(14),
              if (entries.isEmpty)
                surveyCard(
                  'Noch keine Artikellisten gespeichert',
                  'Importiere einen Bon und aktiviere „Artikel in der Bonhistorie speichern“. Ältere Bons musst du dafür einmal erneut einlesen.',
                  color: AppColors.softGreen,
                ),
              for (final entry in entries) ...[
                Card(
                  child: ExpansionTile(
                    leading: Icon(
                      Icons.receipt_long_outlined,
                      color: homeGreen,
                    ),
                    title: Text(
                      entry.merchant,
                      style: homeText(17, weight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${entry.day == null ? 'Import vom ' : ''}${displayDate(DateTime.parse(entry.day ?? entry.savedOn))} · ${entry.items.length} Artikel',
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final row in entry.items)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            catalog[row['ingredientId']] ??
                                row['name'] as String,
                          ),
                          subtitle: Text(row['amount'] as String),
                        ),
                      if (receiptExpenses[entry.id]?['amountCents']
                          case final num cents)
                        Text(
                          'Im Budget erfasst · ${formatEuroCents(cents.toInt())}',
                          style: muted,
                        ),
                      gap(12),
                      FilledButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Artikel erneut auswählen'),
                        onPressed: canImport
                            ? () => Navigator.pop(sheet, (
                                receipt: entry,
                                remove: false,
                              ))
                            : null,
                      ),
                      TextButton(
                        onPressed: canImport
                            ? () => Navigator.pop(sheet, (
                                receipt: entry,
                                remove: true,
                              ))
                            : null,
                        child: const Text('Artikelliste löschen'),
                      ),
                    ],
                  ),
                ),
                gap(6),
              ],
              if (prior.isNotEmpty) ...[
                gap(12),
                Text(
                  'Bons ohne Artikelliste',
                  style: homeText(18, weight: FontWeight.w700),
                ),
                Text(
                  'Hier ist nur die Budgetbuchung vorhanden. Über den Originalbon kannst du die Artikel erneut einlesen.',
                  style: muted,
                ),
                for (final row in prior)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row['source']?.toString() ?? 'Kassenbon'),
                    subtitle: Text(
                      'Woche ab ${displayDate(DateTime.parse(row['week'] as String))}',
                    ),
                    trailing: Text(
                      formatEuroCents((row['amountCents'] as num).toInt()),
                    ),
                  ),
              ],
              gap(10),
              if (canImport)
                OutlinedButton.icon(
                  onPressed: () =>
                      Navigator.pop(sheet, (receipt: null, remove: false)),
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('Bon aus Datei importieren'),
                )
              else
                Text(
                  'Zum Import brauchst du eine Verbindung und Schreibzugriff auf den Vorrat.',
                  style: muted,
                ),
            ],
          ),
        ),
      ),
    );
    if (result == null ||
        !mounted ||
        scope != receiptScope ||
        pantryActionsBlocked ||
        readOnlyPlanning)
      return;
    final entry = result.receipt;
    if (entry == null) {
      await importReceiptFile();
      return;
    }
    if (!hasArchivedReceipt(entry.id)) return;
    if (result.remove) {
      final remove = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Artikelliste löschen?'),
          content: const Text(
            'Der Vorrat, die Ausgaben, deine Bonpreise und der Duplikatschutz bleiben erhalten. Zum erneuten Einlesen brauchst du wieder den Bon.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Löschen'),
            ),
          ],
        ),
      );
      if (remove != true ||
          !mounted ||
          scope != receiptScope ||
          pantryActionsBlocked ||
          readOnlyPlanning)
        return;
      updateUi(
        () => receiptArchive.removeWhere(
          (e) => e.id == entry.id && e.scope == entry.scope,
        ),
      );
      savePreferences();
      return;
    }
    try {
      await openReceiptReview(
        entry.draft(),
        id: entry.id,
        source: 'Bonhistorie',
        day: entry.day,
        archived: true,
      );
    } catch (error) {
      pantryImportError(error);
    }
  }

  void showPriceHistory() {
    final rows = priceHistory;
    final ingredients = planningIngredientOptions;
    final comparisons = compareReceiptPrices(rows)
      ..sort(
        (a, b) => (ingredients[a.ingredient] ?? a.ingredient).compareTo(
          ingredients[b.ingredient] ?? b.ingredient,
        ),
      );
    var compare = false;
    var query = '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: .88,
          child: StatefulBuilder(
            builder: (context, refresh) {
              final filtered = rows
                  .where(
                    (r) =>
                        '${r.name} ${r.merchant} ${ingredients[r.ingredient] ?? ''}'
                            .toLowerCase()
                            .contains(query),
                  )
                  .toList();
              final matches = compare
                  ? comparisons
                        .where(
                          (c) =>
                              filtered.any((r) => r.ingredient == c.ingredient),
                        )
                        .toList()
                  : const <IngredientComparison>[];
              return ListView.builder(
                padding: const EdgeInsets.all(18),
                itemCount: (compare ? matches.length : filtered.length) + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Meine Bonpreise',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        gap(8),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('Verlauf'),
                              selected: !compare,
                              onSelected: (_) => refresh(() => compare = false),
                            ),
                            ChoiceChip(
                              label: const Text('Preisvergleich'),
                              selected: compare,
                              onSelected: (_) => refresh(() => compare = true),
                            ),
                          ],
                        ),
                        gap(8),
                        if (compare)
                          const Text(
                            'Je Supermarkt zählt der letzte Einkaufstag je Zutat. Mehrere Käufe am selben Tag werden nach Menge gewichtet. Die Preise stammen aus deinen Bons und können heute abweichen. Separate Rabatte bleiben außen vor.',
                          )
                        else
                          Text(
                            rows.isEmpty
                                ? 'Übernimm einen echten Bon, um hier deine Einkaufspreise zu sehen.'
                                : 'Die letzten 1.000 Positionen auf diesem Gerät, zuletzt importierte zuerst. Separate Rabatte sind nicht eingerechnet.',
                          ),
                        if (rows.isNotEmpty)
                          TextField(
                            decoration: const InputDecoration(
                              labelText: 'Produkt, Zutat oder Markt suchen',
                              prefixIcon: Icon(Icons.search),
                            ),
                            onChanged: (v) =>
                                refresh(() => query = v.trim().toLowerCase()),
                          ),
                        if (compare && comparisons.isEmpty)
                          const Text(
                            'Für einen Vergleich brauchst du dieselbe Zutat bei zwei Supermärkten mit Kaufdatum und Gewicht oder Volumen.',
                          )
                        else if ((compare
                                ? matches.isEmpty
                                : filtered.isEmpty) &&
                            rows.isNotEmpty)
                          const Text('Keine passenden Bonpreise.'),
                      ],
                    );
                  }
                  if (compare) {
                    final c = matches[index - 1];
                    final name =
                        ingredients[c.ingredient] ??
                        rows
                            .firstWhere((r) => r.ingredient == c.ingredient)
                            .name;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            for (final rate in c.rates) ...[
                              gap(10),
                              Text(
                                '${rate.merchant} · ${(rate.cents / 100).toStringAsFixed(2).replaceAll('.', ',')} €/${c.unit}',
                                style: TextStyle(
                                  fontWeight: rate.cents == c.rates.first.cents
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                              Text(
                                '${displayDate(DateTime.parse(rate.day))}${rate.cents == c.rates.first.cents ? ' · Günstigster Bonpreis' : ''}',
                                style: muted,
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }
                  final row = filtered[index - 1];
                  final date = row.day == null
                      ? 'Datum unbekannt'
                      : displayDate(DateTime.parse(row.day!));
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row.name),
                    subtitle: Text(
                      '${row.merchant} · $date${row.amount.isEmpty ? '' : ' · ${row.amount}'}\n${row.label}',
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
