part of 'planning_page.dart';

extension _ReceiptPackReview on _PlanningPageState {
  ReceiptPackProposal? packProposal(StockRow item, {bool inStock = false}) {
    if (!inStock && receiptIsDemo) return null;
    if (inStock && stockQuantity(item)?.$2 != 'Packung') return null;
    return ReceiptPackProposal.forItem(
      item,
      remembered: receiptPackHints[packHintKey(item)],
      linkedName: planningIngredientOptions[item['ingredientId']],
    );
  }

  // The catalogue can use volume for cream while the label gives a mass.
  // Never interpret a gram as a millilitre.
  bool needsVolume(StockRow item, String unit) {
    final id = item['ingredientId'];
    return id != null &&
        unit == 'g' &&
        productFamily(item['name'] as String) == 'Schlagsahne' &&
        recipes.any(
          (recipe) => recipe.ingredients.any(
            (i) =>
                i.ingredientId == id && canonicalQuantityUnit(i.unit) == 'ml',
          ),
        );
  }

  /// A receipt stays a draft. Existing lots change only on confirmation.
  Future<void> reviewPackSizes(
    Map<StockRow, ReceiptPackProposal> proposals, {
    bool inStock = false,
  }) async {
    final scope = receiptScope;
    final draft = receiptDraft;
    final items = proposals.keys.toList();
    final selected = inStock ? <StockRow>{} : items.toSet();
    final originals = {
      for (final row in items)
        row: (row['name'], row['ingredientId'], row['amount']),
    };
    final edited = <StockRow, bool>{};
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, redraw) {
          final all = selected.length == items.length;
          return SafeArea(
            top: false,
            child: FractionallySizedBox(
              heightFactor: .84,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      children: [
                        Text(
                          'Packungsgrößen prüfen',
                          style: homeText(22, weight: FontWeight.w700),
                        ),
                        gap(6),
                        Text(
                          inStock
                              ? 'Wähle passende Größen aus. Mit dem Stift kannst du sie ändern. Nur bestätigte Mengen werden im Vorrat umgerechnet.'
                              : 'Prüfe die Vorschläge anhand der Verpackungen. Ohne Bestätigung zählt Zutio nur die Packungen.',
                          style: muted,
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => redraw(() {
                              if (all) {
                                selected.clear();
                              } else {
                                selected.addAll(items);
                              }
                            }),
                            child: Text(
                              all ? 'Alle abwählen' : 'Alle auswählen',
                            ),
                          ),
                        ),
                        for (final item in items)
                          Builder(
                            builder: (context) {
                              final proposal = proposals[item]!;
                              return CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  _identified(item) ?? item['name'] as String,
                                ),
                                subtitle: Text(
                                  '${edited.containsKey(item)
                                      ? 'Korrigiert'
                                      : proposal.personal
                                      ? 'Wie zuletzt'
                                      : 'Geschätzt'} · ${proposal.explanation}'
                                  "${needsVolume(item, proposal.size.$2) ? '\nRezepte verwenden ml. Über den Stift kannst du die Angabe vom Becher eintragen.' : ''}",
                                ),
                                value: selected.contains(item),
                                onChanged: (on) => redraw(() {
                                  if (on == true) {
                                    selected.add(item);
                                  } else {
                                    selected.remove(item);
                                  }
                                }),
                                secondary: IconButton(
                                  tooltip: 'Packungsgröße ändern',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () async {
                                    final adjusted = await askPackSize(
                                      item,
                                      proposal: proposal,
                                      canRemember: !inStock,
                                    );
                                    if (adjusted == null || !context.mounted) {
                                      return;
                                    }
                                    redraw(() {
                                      proposals[item] = ReceiptPackProposal(
                                        proposal.count,
                                        adjusted.size,
                                        personal: true,
                                      );
                                      edited[item] = adjusted.remember;
                                      selected.add(item);
                                    });
                                  },
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                    child: FilledButton(
                      onPressed: selected.isEmpty
                          ? null
                          : () => Navigator.pop(sheet, true),
                      child: Text(
                        '${selected.length} ${selected.length == 1 ? 'Menge' : 'Mengen'} bestätigen',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (!mounted ||
        accepted != true ||
        scope != receiptScope ||
        (!inStock && !identical(draft, receiptDraft)) ||
        pantryActionsBlocked) {
      return;
    }
    updateUi(() {
      for (final row in selected) {
        final choice = proposals[row]!;
        if (inStock) {
          if (pantry.contains(row) &&
              originals[row] ==
                  (row['name'], row['ingredientId'], row['amount']) &&
              packProposal(row, inStock: true)?.count == choice.count) {
            row['amount'] = choice.total;
          }
          continue;
        }
        if (!receiptDraft.contains(row) ||
            row['selected'] == false ||
            packProposal(row)?.count != choice.count) {
          continue;
        }
        setReceiptSize(
          row,
          choice.size,
          remember: edited[row] ?? choice.personal,
        );
      }
    });
    if (inStock) savePreferences();
  }
}
