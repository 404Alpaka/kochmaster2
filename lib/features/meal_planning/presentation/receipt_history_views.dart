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
