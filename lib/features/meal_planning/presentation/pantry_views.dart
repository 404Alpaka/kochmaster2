part of 'planning_page.dart';

extension _PantryViews on _PlanningPageState {
  List<Widget> pantryFlow() => switch (pantryPage) {
    PantryScreen.receipt => receiptView(),
    PantryScreen.expiry => pantryExpiryView(),
    PantryScreen.leftovers => leftoversView(),
    PantryScreen.prepared => preparedMealsView(),
    PantryScreen.storage => preparedStorageView(),
    PantryScreen.replan => preparedReplanView(),
    PantryScreen.suggestions => pantryRecipeSuggestionsView(),
    _ => pantryView(),
  };

  (double, String)? pantryAmount(Map<String, dynamic> item) {
    return PantryItem.fromJson(item).quantity;
  }

  String amountLabel(double value, String unit) =>
      '${formatDecimal(value, fractionDigits: 2)} ${unit == 'Packung' && value != 1 ? 'Packungen' : unit}'
          .trim();
  DateTime get pantryToday {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  int? daysUntilDue(Map<String, dynamic> item) {
    return PantryItem.fromJson(item).daysUntilDue(pantryToday);
  }

  String dueLabel(Map<String, dynamic> item) {
    final days = daysUntilDue(item);
    if (days == null) return 'Haltbarkeit ergänzen';
    if (days < 0) {
      return 'Datum seit ${-days} ${days == -1 ? 'Tag' : 'Tagen'} überschritten';
    }
    if (days == 0) return 'Heute prüfen';
    if (days <= 2) return 'Noch $days ${days == 1 ? 'Tag' : 'Tage'}';
    return 'Bis ${displayDate(DateTime.parse(item['expires'] as String))}';
  }

  List<Map<String, dynamic>> get urgentPantry =>
      pantry
          .where((p) => daysUntilDue(p) != null && daysUntilDue(p)! <= 2)
          .toList()
        ..sort((a, b) => daysUntilDue(a)!.compareTo(daysUntilDue(b)!));

  void showPantryCapture() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, icon, action)
                in <(String, IconData, VoidCallback)>[
                  (
                    'Kassenbon scannen',
                    Icons.receipt_long_outlined,
                    receiptCaptureInfo,
                  ),
                  (
                    'Bon importieren',
                    Icons.file_upload_outlined,
                    () => importReceiptFile(),
                  ),
                  ('Bontext einfügen', Icons.content_paste, pasteReceiptText),
                  ('Meine Bonpreise', Icons.history, showPriceHistory),
                  ('Barcode scannen', Icons.qr_code_scanner, barcodeInfo),
                  ('Manuell hinzufügen', Icons.add, addPantryItem),
                  (
                    'Beispiel-Bon ausprobieren',
                    Icons.receipt_outlined,
                    startReceiptDemo,
                  ),
                  (
                    'Gekochte Mahlzeit erfassen',
                    Icons.restaurant_outlined,
                    () => editPreparedMeal(),
                  ),
                ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () {
                  Navigator.pop(context);
                  action();
                },
              ),
          ],
        ),
      ),
    ),
  );

  List<PantryRecipeMatch> pantryRecipeMatches(int portions) {
    final catalog = eligibleRecipes;
    final today = pantryToday;
    return _tabs.matches.read(
      (catalog, today, portions, jsonEncode(pantry)),
      () => const PantryRecipeMatcher().match(
        recipes: {for (final recipe in catalog) recipe.id: recipe}.values
            .toList(),
        pantry: pantry,
        portions: portions,
        today: today,
      ),
    );
  }

  SnackBarAction? pantryCookingAction() {
    if (readOnlyPlanEdits || pantry.isEmpty) return null;
    return SnackBarAction(label: 'Kochideen', onPressed: openPantryRecipes);
  }

  Future<void> addMissingIngredients(PantryRecipeMatch match) async {
    if (promptGuest(AppSection.shopping)) return;
    if (saving ||
        loading ||
        readOnlyShared ||
        accountLoading ||
        (accountConnected && (!accountReady || accountError != null))) {
      return;
    }
    final before = shoppingBasketItems;
    final extra = mergeIngredientAmounts(pantryShoppingItems);
    var changed = false;
    for (final missing in match.matches.where(
      (m) => m.state != PantryIngredientState.full,
    )) {
      final requiredMissing = missing.missingQuantity;
      if (!requiredMissing.isFinite || requiredMissing <= 0) continue;

      var alreadyListed = 0.0;
      for (final item in buildShoppingList(
        plan.values,
        additionalItems: [...extra, ...menuShoppingItems],
      )) {
        if (item.ingredientId != missing.ingredient.ingredientId) continue;
        if (item.unit == canonicalQuantityUnit(missing.unit)) {
          alreadyListed += item.quantity;
        }
      }
      final toAdd = ((requiredMissing - alreadyListed).clamp(
        0,
        double.infinity,
      )).toDouble();
      if (toAdd <= 0) continue;

      changed = true;
      final existingIndex = extra.indexWhere(
        (item) =>
            item.ingredientId == missing.ingredient.ingredientId &&
            item.unit == canonicalQuantityUnit(missing.unit),
      );
      if (existingIndex >= 0) {
        final existing = extra[existingIndex];
        extra[existingIndex] = IngredientAmount(
          existing.ingredientId,
          existing.name,
          existing.quantity + toAdd,
          existing.unit,
        );
      } else {
        extra.add(
          IngredientAmount(
            missing.ingredient.ingredientId,
            missing.ingredient.name,
            toAdd,
            canonicalQuantityUnit(missing.unit),
          ),
        );
      }
    }
    if (changed) {
      final after = buildShoppingList(
        plan.values,
        additionalItems: [...extra, ...menuShoppingItems],
      );
      final nextChecked = retainCheckedQuantities(before, after, checked);
      if ((nextChecked.length != checked.length ||
              !nextChecked.containsAll(checked)) &&
          !await persist(Map<int, PlannedMeal>.from(plan), nextChecked)) {
        return;
      }
      if (!mounted) return;
      updateUi(
        () => pantryShoppingItems
          ..clear()
          ..addAll(extra),
      );
      savePreferences();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          match.missingCount == 0
              ? 'Dieses Rezept ist bereits vollständig.'
              : changed
              ? 'Fehlmengen wurden zum Korb hinzugefügt.'
              : 'Die Fehlmengen stehen bereits auf deiner Einkaufsliste.',
        ),
      ),
    );
  }

  Future<void> editPantryProduct({
    Map<String, dynamic>? item,
    bool receipt = false,
    Map<String, dynamic>? initial,
  }) async {
    if (promptGuest(AppSection.pantry)) return;
    if (!receipt && pantryActionsBlocked) return;
    var name = (item ?? initial)?['name'] as String? ?? '';
    var ingredientId = (item ?? initial)?['ingredientId'] as String?;
    final ingredientOptions = {...planningIngredientOptions};
    if (item?['unlinked'] != true) {
      ingredientId ??= matchingIngredientId(name, ingredientOptions);
    }
    final originalId = ingredientId;
    if (ingredientId != null && !ingredientOptions.containsKey(ingredientId)) {
      ingredientOptions[ingredientId] = name;
    }
    final ingredientUnits = {
      for (final r in recipes)
        for (final i in r.ingredients) i.ingredientId: i.unit,
    };
    final initialAmount = splitAmountText(
      (item ?? initial)?['amount'] as String? ?? '',
    );
    final nameController = TextEditingController(text: name);
    final amountController = TextEditingController(
      text: initialAmount?.$1 ?? '',
    );
    var unit = initialAmount == null || initialAmount.$2.isEmpty
        ? 'g'
        : initialAmount.$2;
    var unitTouched = initialAmount != null && initialAmount.$2.isNotEmpty;
    var location = (item ?? initial)?['location'] as String? ?? 'Kühlschrank';
    var expires = (item ?? initial)?['expires'] as String?;
    final form = GlobalKey<FormState>();
    final result = await showEditSheet<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Form(
          key: form,
          child: EditSheet(
            eyebrow: receipt ? 'Kassenbon' : 'Vorrat',
            title: item == null
                ? 'Lebensmittel erfassen'
                : 'Lebensmittel bearbeiten',
            primaryLabel: item == null ? 'Hinzufügen' : 'Speichern',
            onPrimary: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, 'save');
              }
            },
            destructiveLabel: item != null ? 'Entfernen' : null,
            onDestructive: () => Navigator.pop(context, 'delete'),
            children: [
              EditField(
                label: 'Was hast du da?',
                hint: ingredientId != null
                    ? 'Mit Rezepten verknüpft: wird in Plan und Einkauf berücksichtigt.'
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: 'Lebensmittel',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: ingredientId != null
                            ? Icon(
                                Icons.restaurant_menu,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                      ),
                      textCapitalization: TextCapitalization.sentences,
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Bitte ein Lebensmittel eingeben.'
                          : receipt ||
                                ingredientId != null ||
                                isKnownProduct(
                                  v,
                                  ingredients: ingredientOptions,
                                )
                          ? null
                          : 'Wähle ein Lebensmittel aus den Vorschlägen.',
                      onChanged: (v) => setDialogState(() {
                        name = v;
                        ingredientId = matchingIngredientId(
                          v,
                          ingredientOptions,
                        );
                      }),
                    ),
                    if (ingredientId == null)
                      ProductSuggestionChips(
                        suggestions: suggestProducts(
                          name,
                          ingredients: ingredientOptions,
                          ingredientUnits: ingredientUnits,
                        ),
                        onSelected: (suggestion) => setDialogState(() {
                          name = suggestion.name;
                          nameController.value = TextEditingValue(
                            text: suggestion.name,
                            selection: TextSelection.collapsed(
                              offset: suggestion.name.length,
                            ),
                          );
                          ingredientId = suggestion.ingredientId;
                          if (!unitTouched && suggestion.unit != null) {
                            unit = suggestion.unit!;
                          }
                        }),
                      ),
                  ],
                ),
              ),
              EditField(
                label: 'Wie viel?',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: amountController,
                      decoration: InputDecoration(
                        labelText: 'Menge',
                        suffixText: unit,
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (v) {
                        final parsed = splitAmountText(v ?? '');
                        final value = double.tryParse(
                          (parsed?.$1 ?? '').replaceAll(',', '.'),
                        );
                        return value == null || value <= 0
                            ? 'Bitte eine Menge eingeben, z. B. 500.'
                            : null;
                      },
                      // „500 g“ direkt ins Feld getippt: Einheit übernehmen.
                      onChanged: (v) {
                        final parsed = splitAmountText(v);
                        if (parsed != null && parsed.$2.isNotEmpty) {
                          setDialogState(() {
                            unit = parsed.$2;
                            unitTouched = true;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    UnitChips(
                      value: unit,
                      onChanged: (value) => setDialogState(() {
                        unit = value;
                        unitTouched = true;
                      }),
                    ),
                  ],
                ),
              ),
              EditField(
                label: 'Wo liegt es?',
                child: PillChoice(
                  options: [
                    for (final value in <String>{
                      'Kühlschrank',
                      'Gefrierfach',
                      'Trocken',
                      location,
                    })
                      value,
                  ],
                  value: location,
                  icons: const {
                    'Kühlschrank': Icons.kitchen_outlined,
                    'Gefrierfach': Icons.ac_unit,
                    'Trocken': Icons.inventory_2_outlined,
                  },
                  onChanged: (value) => setDialogState(() => location = value),
                ),
              ),
              EditField(
                label: 'Haltbar bis',
                child: EditTile(
                  icon: Icons.event_outlined,
                  title: expires == null
                      ? 'Haltbarkeitsdatum ergänzen'
                      : 'Bis ${displayDate(DateTime.parse(expires!))}',
                  trailing: expires == null
                      ? const Icon(Icons.chevron_right, size: 20)
                      : IconButton(
                          tooltip: 'Datum entfernen',
                          onPressed: () => setDialogState(() => expires = null),
                          icon: const Icon(Icons.close, size: 18),
                        ),
                  onTap: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse(expires ?? '') ?? pantryToday,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (date != null && context.mounted) {
                      setDialogState(() => expires = dateKey(date));
                    }
                  },
                ),
              ),
              // Feinzuordnung für Sonderfälle, eingeklappt.
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'Zuordnung zur Rezeptzutat',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('pantry-ingredient-$ingredientId'),
                    borderRadius: BorderRadius.circular(18),
                    initialValue: ingredientId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Zutat für die Wochenplanung (optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('Keine ausdrückliche Zuordnung'),
                      ),
                      for (final entry
                          in ingredientOptions.entries.toList()
                            ..sort((a, b) => a.value.compareTo(b.value)))
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            entry.value,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setDialogState(() => ingredientId = v),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    // Controller nicht sofort freigeben: Der Dialog animiert noch heraus.
    final amountText = amountController.text;
    if (!mounted || result == null) return;
    if (!receipt && pantryActionsBlocked) return;
    updateUi(() {
      if (result == 'delete') {
        (receipt ? receiptDraft : pantry).remove(item);
        return;
      }
      final target = item ?? <String, dynamic>{};
      final oldAmount = target['amount'];
      final number = splitAmountText(amountText)?.$1 ?? '';
      target.addAll({
        'name': name.trim(),
        'amount': '$number $unit'.trim(),
        'location': location,
        'expires': expires,
        'ingredientId': ingredientId,
      });
      if (target['ingredientId'] != null) {
        target.remove('unlinked');
      } else if (originalId != null) {
        target['unlinked'] = true;
      }
      if (receipt && oldAmount != target['amount']) {
        target.remove('catalogPacks');
        final edited = parseQuantity(target['amount'] as String?);
        if (edited != null && {'g', 'ml'}.contains(edited.$2)) {
          target['quantityMissing'] = false;
        }
      }
      if (receipt && originalId != target['ingredientId']) {
        target.remove('reviewed');
        if (target.containsKey('catalogPacks')) {
          target['amount'] = target.remove('catalogPacks');
        }
        target['mappingChanged'] = true;
        target.remove('candidate');
        target.remove('remembered');
      }
      if (initial?['mappingKey'] != null) {
        final key = initial!['mappingKey'] as String;
        if (target['ingredientId'] == null) {
          productMappings.remove(key);
        } else {
          productMappings[key] = target['ingredientId'] as String;
        }
      }
      if (item == null) pantry.add(target);
    });
    if (!receipt) savePreferences();
  }

  void startReceiptDemo() => updateUi(() {
    pantryPage = PantryScreen.receipt;
    receiptIsDemo = true;
    receiptRecordExpense = false;
    receiptSource = 'Beispiel-Bon';
    receiptFingerprint = null;
    receiptResolved = false;
    showAllReceiptItems = false;
    receiptDraft = [
      {'name': 'Basmatireis', 'amount': '500 g', 'location': 'Trocken'},
      {'name': 'Kichererbsen', 'amount': '2 Dosen', 'location': 'Trocken'},
      {
        'name': 'Joghurt, laktosefrei',
        'amount': '500 g',
        'location': 'Kühlschrank',
        'expires': dateKey(pantryToday),
      },
      {
        'name': 'Zucchini',
        'amount': '2 Stück',
        'location': 'Kühlschrank',
        'expires': dateKey(pantryToday.add(const Duration(days: 2))),
      },
      {
        'name': 'Babyspinat',
        'amount': '100 g',
        'location': 'Kühlschrank',
        'expires': dateKey(pantryToday.add(const Duration(days: 1))),
      },
      {'name': 'Haferflocken', 'amount': '500 g', 'location': 'Trocken'},
      {
        'name': 'Cherrytomaten',
        'amount': '250 g',
        'location': 'Kühlschrank',
        'uncertain': true,
      },
    ];
  });

  List<Map<String, dynamic>> get selectedReceiptItems =>
      receiptDraft.where((item) => item['selected'] != false).toList();
  bool get receiptCanImport =>
      selectedReceiptItems.isNotEmpty &&
      (!receiptRecordExpense || validReceiptExpense != null) &&
      (receiptIsDemo
          ? receiptResolved || !receiptDraft.any((p) => p['uncertain'] == true)
          : receiptResolved);

  List<Widget> receiptView() {
    final catalog = planningIngredientOptions;
    final history = receiptIsDemo ? <ReceiptPrice>[] : priceHistory;
    return [
      proposalBack(
        'Zurück zum Vorrat',
        () => updateUi(() => pantryPage = PantryScreen.overview),
      ),
      gap(14),
      title('Einkauf erkannt.'),
      gap(8),
      Text(receiptSource, style: muted),
      gap(18),
      surveyCard(
        '${receiptDraft.length} Positionen erkannt · ${selectedReceiptItems.length} ausgewählt',
        receiptIsDemo
            ? 'Beispieldaten. Mengen und Lagerorte vor dem Übernehmen prüfen.'
            : 'Wähle die Lebensmittel für deinen Vorrat. Haushaltsartikel und unklare Namen sind abgewählt. Stückzahlen zählen Packungen. Bitte ergänze den Inhalt. Bonpreise gelten für die gesamte Zeile. Separate Rabatte sind nicht eingerechnet. Haltbarkeitsdaten werden nicht geschätzt.',
        color: AppColors.softGreen,
      ),
      gap(18),
      for (final item
          in (showAllReceiptItems ? receiptDraft : receiptDraft.take(4))) ...[
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: item['selected'] != false,
                onChanged: (value) => updateUi(() {
                  item['selected'] = value ?? false;
                  receiptResolved = false;
                }),
                title: Text(
                  item['name'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${item['amount']} · ${item['location']}',
                  style: muted,
                ),
              ),
              if (!receiptIsDemo) ...[
                if (receiptPriceLabel(item) case final label?)
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                if (previousBonPrice(item, history) case final comparison?)
                  Text(comparison, style: muted),
                receiptLink(item, catalog),
              ],
              if (item['reviewNote'] != null &&
                  (item['selected'] == false || receiptIsDemo))
                Text(
                  item['reviewNote'] as String,
                  style: muted.copyWith(fontSize: 12),
                ),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () async {
                      await editPantryProduct(item: item, receipt: true);
                      if (mounted) updateUi(() => receiptResolved = false);
                    },
                    child: const Text('Ändern'),
                  ),
                  TextButton(
                    onPressed: () => updateUi(() {
                      receiptDraft.remove(item);
                      receiptResolved = false;
                    }),
                    child: const Text('Entfernen'),
                  ),
                ],
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        ),
        gap(10),
      ],
      if (receiptDraft.length > 4)
        TextButton(
          onPressed: () =>
              updateUi(() => showAllReceiptItems = !showAllReceiptItems),
          child: Text(
            showAllReceiptItems
                ? 'Weniger anzeigen ↑'
                : '${receiptDraft.length - 4} weitere Produkte anzeigen ↓',
          ),
        ),
      gap(12),
      if (!receiptIsDemo) ...[
        receiptBudgetReview(),
        gap(12),
        SwitchListTile(
          title: const Text('Bonpreise auf diesem Gerät merken'),
          subtitle: const Text(
            'Für deinen persönlichen Preisvergleich. Nur ausgewählte Artikel, maximal 1.000 Positionen.',
          ),
          value: rememberBonPrices,
          onChanged: (value) => updateUi(() => rememberBonPrices = value),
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
                updateUi(() => receiptMarketKey = key == '' ? null : key),
          ),
      ],
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          receiptIsDemo
              ? 'Zuordnung bestätigen'
              : 'Auswahl, Mengen und Lagerorte geprüft',
        ),
        subtitle: const Text(
          'Erst nach deiner Bestätigung werden die ausgewählten Produkte gespeichert.',
        ),
        value: receiptResolved,
        onChanged: (value) => updateUi(() => receiptResolved = value ?? false),
      ),
      gap(18),
      Text(
        'Gleiche Artikel mit gleicher Einheit, gleichem Lagerort und gleichem Haltbarkeitsdatum werden zusammengeführt. Der Originalbon wird nicht gespeichert.',
        style: muted,
      ),
    ];
  }

  void importReceipt() {
    if (!receiptCanImport) {
      return;
    }
    if (receiptFingerprint != null &&
        receiptAlreadyImported(receiptFingerprint!)) {
      pantryImportError(
        const FormatException('Dieser Bon wurde bereits übernommen.'),
      );
      return;
    }
    final count = selectedReceiptItems.length;
    updateUi(() {
      if (receiptRecordExpense &&
          !receiptIsDemo &&
          receiptFingerprint != null) {
        receiptExpenses.putIfAbsent(
          receiptFingerprint!,
          () => {
            'id': receiptFingerprint!,
            'week': dateKey(receiptExpenseWeek ?? week),
            'amountCents': validReceiptExpense!,
            'source': receiptSource,
          },
        );
      }
      final catalog = planningIngredientOptions;
      final receiptAmounts = <String, double>{};
      final recordedDate = dateKey(mondayOf(receiptExpenseWeek ?? week));
      for (final raw in selectedReceiptItems) {
        final key = raw['mappingKey'] as String?;
        final id = raw['ingredientId'] as String?;
        if (key != null && raw['mappingChanged'] == true) {
          if (id == null) {
            productMappings.remove(key);
          } else {
            productMappings[key] = id;
          }
        }
        final item = Map<String, dynamic>.from(raw)
          ..removeWhere(
            (key, _) => [
              'reviewed',
              'catalogPacks',
              'retailProductId',
              'retailEan',
              'mappingKey',
              'candidate',
              'mappingChanged',
              'remembered',
              'uncertain',
              'selected',
              'reviewNote',
              'quantityMissing',
              'price',
            ].contains(key),
          );
        if (!receiptIsDemo && id != null) {
          item['name'] = catalog[id] ?? item['name'];
        } else if (!receiptIsDemo && raw['mappingChanged'] != true) {
          final family = productFamily(item['name'] as String);
          if (family != null &&
              productKey(family) != productKey(item['name'] as String)) {
            item['name'] = family;
          }
        }
        if (receiptFingerprint != null) {
          item['sourceReceiptIds'] = [receiptFingerprint];
        }
        final amount = pantryAmount(item);
        if (!receiptIsDemo &&
            receiptFingerprint != null &&
            id != null &&
            catalog.containsKey(id) &&
            amount != null &&
            raw['quantityMissing'] != true) {
          final normalized = normalizeQuantity(amount.$1, amount.$2);
          if (normalized != null) {
            final key =
                '$receiptLedgerPrefix$recordedDate:$id|${normalized.$2}';
            receiptAmounts.update(
              key,
              (old) => old + normalized.$1,
              ifAbsent: () => normalized.$1,
            );
          }
        }
        Map<String, dynamic>? existing;
        for (final p in pantry) {
          final old = pantryAmount(p);
          if ((p['name'] as String).toLowerCase() ==
                  (item['name'] as String).toLowerCase() &&
              p['ingredientId'] == item['ingredientId'] &&
              p['unlinked'] == item['unlinked'] &&
              p['location'] == item['location'] &&
              p['expires'] == item['expires'] &&
              amount != null &&
              old != null &&
              old.$2.toLowerCase() == amount.$2.toLowerCase()) {
            existing = p;
            break;
          }
        }
        if (existing == null) {
          pantry.add(item);
        } else {
          if (receiptFingerprint != null) {
            existing['sourceReceiptIds'] = {
              ...List<String>.from(existing['sourceReceiptIds'] as List? ?? []),
              receiptFingerprint!,
            }.toList();
          }
          existing['amount'] = amountLabel(
            pantryAmount(existing)!.$1 + amount!.$1,
            amount.$2,
          );
        }
      }
      for (final entry in receiptAmounts.entries) {
        shoppingPurchaseLedger.update(
          entry.key,
          (old) => old + entry.value,
          ifAbsent: () => entry.value,
        );
      }
      final cutoff = dateKey(pantryToday.subtract(const Duration(days: 70)));
      shoppingPurchaseLedger.removeWhere(
        (key, _) =>
            key.startsWith(receiptLedgerPrefix) &&
            key.length >= receiptLedgerPrefix.length + 10 &&
            key
                    .substring(
                      receiptLedgerPrefix.length,
                      receiptLedgerPrefix.length + 10,
                    )
                    .compareTo(cutoff) <
                0,
      );
      if (receiptFingerprint != null) {
        importedReceiptIds.add(receiptFingerprint!);
      }
      if (!receiptIsDemo && rememberBonPrices && receiptFingerprint != null) {
        final prices = ReceiptPrice.record(
          selectedReceiptItems,
          receiptMerchant,
          receiptDay,
          marketKey: receiptMarketKey,
        );
        if (prices.isNotEmpty) {
          LocalStore.instance.writeLater(
            priceHistoryKey,
            jsonEncode([...prices, ...priceHistory].take(1000).toList()),
          );
        }
      }
      receiptDraft = [];
      pantryPage = PantryScreen.overview;
      pantryFilter = 'Alle';
    });
    savePreferences();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$count ${count == 1 ? 'Produkt' : 'Produkte'} zum Vorrat hinzugefügt.',
        ),
        action: pantryCookingAction(),
      ),
    );
  }

  String pantryName(String name) => name
      .toLowerCase()
      .replaceAll('babyspinat', 'spinat')
      .replaceAll('basmatireis', 'reis')
      .trim();
  int pantryMatches(Recipe recipe) => recipe.ingredients
      .where(
        (i) => pantry.any(
          (p) => pantryName(p['name'] as String) == pantryName(i.name),
        ),
      )
      .length;
  List<Recipe> get leftoverRecipes {
    final matches = eligibleRecipes.where((r) => pantryMatches(r) > 0).toList();
    matches.sort((a, b) => pantryMatches(b).compareTo(pantryMatches(a)));
    return matches;
  }

  Recipe? get selectedLeftover => leftoverRecipes.isEmpty
      ? null
      : leftoverRecipes[leftoverRecipeIndex % leftoverRecipes.length];

  List<Widget> leftoversView() {
    final recipe = selectedLeftover;
    return [
      proposalBack(
        'Zurück zum Vorrat',
        () => updateUi(() => pantryPage = PantryScreen.overview),
      ),
      gap(14),
      title('Gutes bleibt nicht übrig.'),
      gap(8),
      Text('Aus deinem Vorrat. Für heute Abend.', style: muted),
      gap(18),
      if (urgentPantry.isNotEmpty) ...[
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Diese ${urgentPantry.length} haben Vorrang',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              gap(10),
              for (final p in urgentPantry.take(5)) ...[
                costRow('${p['name']} · ${p['amount']}', dueLabel(p)),
                gap(8),
              ],
            ],
          ),
          color: AppColors.warningBackground,
          padding: const EdgeInsets.all(16),
        ),
        gap(18),
      ],
      costRow('Dein Vorrat kann das.', '$servings Personen'),
      gap(16),
      if (recipe == null)
        surveyCard(
          'Noch kein passendes Resterezept',
          'Erfasse Vorräte oder passe deine Planungsvorgaben an. Deine festen Ausschlüsse und die Kochzeit bleiben berücksichtigt.',
          color: AppColors.cream,
        )
      else
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NUTZT ${pantryMatches(recipe)} DEINER ZUTATEN',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.sage,
                  fontWeight: FontWeight.w600,
                ),
              ),
              gap(12),
              title(recipe.name),
              gap(10),
              Text(mealDescription(recipe, servings), style: muted),
              gap(14),
              surveyCard(
                'Dein Vorrat kocht mit.',
                'Abgleich nach Zutatennamen. Bitte Mengen prüfen; Zusatzkosten sind ohne Preise noch nicht berechnet.',
                color: AppColors.softGreen,
              ),
              gap(14),
              const Text(
                'So kommt dein Rest auf den Tisch',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              gap(12),
              for (var i = 0; i < recipe.steps.length; i++) ...[
                Text(
                  '${i + 1}  ${renderRecipeStep(recipe, recipe.steps[i], portions: servings)}',
                  style: muted,
                ),
                gap(8),
              ],
              TextButton(
                onPressed: () {
                  selectTab(AppSection.recipes);
                  details(recipe);
                },
                child: const Text('Rezept ansehen →'),
              ),
            ],
          ),
          padding: const EdgeInsets.all(18),
        ),
      gap(18),
      surveyCard(
        'Für morgen mitgedacht',
        'Passe die Portionen beim Einplanen an deinen Bedarf an. Vorräte werden erst nach deiner eigenen Prüfung verändert.',
        color: AppColors.softGreen,
      ),
    ];
  }

  Widget pantryActionBar() {
    if (pantryPage == PantryScreen.suggestions) return pantryListDock();
    if (pantryPage.isPreparedFlow) return preparedActionBar();
    final receipt = pantryPage == PantryScreen.receipt;
    final recipe = selectedLeftover;
    final enabled = receipt
        ? receiptCanImport
        : recipe != null && !saving && !loading && loadError == null;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed: !enabled
                      ? null
                      : () {
                          if (receipt) {
                            importReceipt();
                          } else {
                            addRecipe(recipe!, portions: servings);
                          }
                        },
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(
                    receipt
                        ? '${selectedReceiptItems.length} ${selectedReceiptItems.length == 1 ? 'Produkt' : 'Produkte'} zum Vorrat hinzufügen'
                        : 'In deinen Wochenplan aufnehmen',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              if (receipt) ...[
                gap(8),
                Text(
                  'Erst prüfen, dann übernehmen.',
                  textAlign: TextAlign.center,
                  style: muted.copyWith(fontSize: 12),
                ),
              ] else
                TextButton(
                  onPressed: leftoverRecipes.length > 1
                      ? () => updateUi(() => leftoverRecipeIndex++)
                      : null,
                  child: const Text('Andere Resterezepte entdecken →'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
