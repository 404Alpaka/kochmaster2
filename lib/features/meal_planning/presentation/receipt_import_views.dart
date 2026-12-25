part of 'planning_page.dart';

extension _ReceiptImportViews on _PlanningPageState {
  Future<T> pantryTask<T>(Future<T> Function() action, String label) async {
    final future = action();
    final navigator = Navigator.of(context);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LinearProgressIndicator(),
              gap(18),
              Text(label),
              gap(8),
              const Text('Die erste Fotoerkennung kann etwas länger dauern.'),
            ],
          ),
        ),
      ),
    );
    unawaited(navigator.push(route));
    try {
      return await future.timeout(const Duration(minutes: 4));
    } finally {
      if (route.isActive) navigator.removeRoute(route);
    }
  }

  void pantryImportError(Object error) {
    if (!mounted) return;
    final message = error is PlatformException
        ? error.message ?? 'Die Erkennung konnte nicht abgeschlossen werden.'
        : error is FormatException
        ? error.message
        : error.toString().replaceFirst(
            RegExp(r'^(?:Error|Bad state|Exception|Unsupported operation):\s*'),
            '',
          );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 8)),
      );
  }

  (String?, String) get receiptScope => (widget.user?.id, offlineScope);

  List<Map<String, dynamic>> stockFromReceipt(String id) => pantry
      .where((item) => (item['sourceReceiptIds'] as List? ?? []).contains(id))
      .toList();

  bool receiptAlreadyImported(String id) =>
      importedReceiptIds.contains(id) ||
      receiptExpenses.containsKey(id) ||
      receiptArchive.any((entry) => entry.id == id) ||
      stockFromReceipt(id).isNotEmpty;

  bool hasArchivedReceipt(String id) => receiptArchive.any(
    (entry) => entry.id == id && entry.scope == offlineScope,
  );

  Future<bool> confirmReceiptRepeat(List<Map<String, dynamic>> stock) async {
    final names = stock.take(3).map((item) => item['name']).join(', ');
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Bon bereits übernommen'),
            scrollable: true,
            content: Text(
              'Noch im Vorrat: $names${stock.length > 3 ? ' und weitere' : ''}. '
              'Wenn du diese Artikel erneut auswählst, werden die Mengen addiert. '
              'Ausgaben und Bonpreise bleiben unverändert.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Abbrechen'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Erneut importieren'),
              ),
            ],
          ),
        ) ??
        false;
  }

  String productMappingKey(String retailer, String label) =>
      sha256.convert(utf8.encode('$retailer|${productKey(label)}')).toString();

  Future<RetailIndex> retailIndex({bool barcode = false}) async {
    if (widget.client == null) return RetailIndex([], planningIngredientOptions);
    final repository = RetailProductRepository(widget.client!);
    final (products, aliases) = await (
      repository.published(offline: cloudOffline),
      barcode ? Future.value(const <String,String>{}) : repository.receiptAliases(offline: cloudOffline),
    ).wait;
    return RetailIndex(products, mounted ? planningIngredientOptions : {}, aliases: aliases);
  }

  void linkReceiptProducts(
    ParsedReceipt receipt,
    RetailIndex index, {
    bool archived = false,
  }) {
    final catalog = planningIngredientOptions;
    final dictionary = IngredientDictionary(catalog, aliases: index.aliases);
    for (final item in receipt.items) {
      final label = item['name'] as String;
      if (archived && item['unlinked'] == true) continue;
      final priorId = archived ? item.remove('ingredientId') as String? : null;
      final key = productMappingKey(receipt.merchant, label);
      final saved = productMappings[key];
      final product = index.byLabel(receipt.merchant, label);
      final approved =
          product != null && catalog.containsKey(product.ingredientId);
      final exact = dictionary.resolve(label);
      final family = productFamily(label);
      // A receipt that explicitly identifies the meat must never inherit
      // another species from a remembered, archived or retailer mapping.
      bool incompatible(String? other) {
        if (other == null || !catalog.containsKey(other) || other == exact) {
          return false;
        }
        final otherFamily = productFamily(catalog[other]!);
        if (isSpecificMince(label) || foodProduct(label)?.parent == 'Ente') {
          return otherFamily != family;
        }
        return exact != null &&
            family != null &&
            otherFamily != null &&
            otherFamily != family;
      }

      final known =
          saved != null && catalog.containsKey(saved) && !incompatible(saved);
      final id = known
          ? saved
          : approved && !incompatible(product.ingredientId)
          ? product.ingredientId
          : exact ??
                (catalog.containsKey(priorId) && !incompatible(priorId)
                    ? priorId
                    : null);
      if (incompatible(saved) ||
          incompatible(priorId) ||
          (approved && incompatible(product.ingredientId))) {
        item['correctedFrom'] =
            catalog[incompatible(saved)
                ? saved
                : incompatible(priorId)
                ? priorId
                : product?.ingredientId];
        if (incompatible(saved)) item['mappingChanged'] = true;
      }
      final count = item['amount'] as String;
      // Old receipts may still store counts for labels such as "Eier 6er".
      // Already converted rows are never multiplied a second time.
      final printed = receiptWeight(label, count);
      final pack = !archived && approved && product.ingredientId == id
          ? product.amountFor(count)
          : null;
      if (printed != null &&
          pack != null &&
          parseQuantity(printed) != parseQuantity(pack)) {
        item['quantityConflict'] = true;
        item['selected'] = false;
        item['reviewNote'] =
            'Aufdruck und Katalog unterscheiden sich ($printed oder $pack). Bitte die Gesamtmenge prüfen.';
      }
      final conflict = item['quantityConflict'] == true;
      final amount = conflict ? null : printed ?? pack;
      if (!conflict && approved && product.ingredientId == id) {
        item['retailProductId'] = product.id;
        item['retailEan'] = product.ean;
      }
      if (approved && !known && product.ingredientId == id) {
        item['reviewed'] = true;
      }
      if (!conflict && printed == null && pack != null) {
        item['catalogPacks'] = count;
      }
      if (amount != null) {
        item['amount'] = amount;
        item['quantityMissing'] = false;
      }

      if (receipt.merchant != 'Kassenbon') item['mappingKey'] = key;
      if (id != null) {
        item['ingredientId'] = id;
        item['remembered'] = known;
      } else {
        if (item['selected'] == true && !conflict && item['unclearLabel'] != true) {
          final candidate = dictionary.suggestReceipt(
            label, nearest: (key) => index.suggest(key, retailer: receipt.merchant),
          );
          if (candidate != null) item['candidate'] = candidate;
        }
      }
    }
  }

  Future<void> chooseReceiptIngredient(Map<String, dynamic> item) async {
    final catalog = planningIngredientOptions;
    final choices = catalog.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    var query = '';
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: .78,
          child: StatefulBuilder(
            builder: (context, refresh) {
              final filtered = choices
                  .where((e) => productKey(e.value).contains(query))
                  .toList();
              return SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Rezeptzutat suchen',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (v) => refresh(() => query = productKey(v)),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return ListTile(
                              title: const Text('Ohne Zuordnung übernehmen'),
                              onTap: () => Navigator.pop(context, ''),
                            );
                          }
                          final entry = filtered[index - 1];
                          return ListTile(
                            title: Text(entry.value),
                            selected: item['ingredientId'] == entry.key,
                            onTap: () => Navigator.pop(context, entry.key),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    if (id == null || !mounted) return;
    assignReceiptIngredient(item, id);
  }

  void assignReceiptIngredient(Map<String, dynamic> item, String id) =>
      updateUi(() {
        clearReceiptPackDecision(item);
        item['ingredientId'] = id.isEmpty ? null : id;
        if (id.isEmpty) {
          item['unlinked'] = true;
        } else {
          item.remove('unlinked');
        }
        item.remove('retailProductId');
        item.remove('retailEan');
        item.remove('reviewed');
        item.remove('correctedFrom');
        item.remove('uncertain');
        if (item.containsKey('catalogPacks')) {
          item['amount'] = item.remove('catalogPacks');
        }
        item['mappingChanged'] = true;
        item.remove('candidate');
        item.remove('remembered');
        if (id.isNotEmpty) item['selected'] = true;
      });

  // The key includes merchant, original receipt label and recipe ID.
  // Never apply a historical package size without another confirmation.
  String? packHintKey(Map<String, dynamic> item) {
    final key = item['mappingKey'];
    final name = foodProduct(item['name'] as String)?.name;
    // Keep existing keys valid. Recognized groceries without a recipe ID
    // can still learn their own retailer-specific package size.
    final id = item['ingredientId'] ?? (name == null ? null : 'food:$name');
    if (key is! String ||
        id is! String ||
        item['unclearLabel'] == true ||
        item['quantityConflict'] == true) {
      return null;
    }
    return sha256.convert(utf8.encode('$key|$id')).toString();
  }

  void clearReceiptPackDecision(Map<String, dynamic> item) {
    item.remove('manualPacks');
    item.remove('manualSize');
    item.remove('rememberSize');
  }

  void setReceiptSize(
    Map<String, dynamic> item,
    (double, String) size, {
    required bool remember,
  }) {
    final packs = pantryAmount(item);
    if (packs == null || packs.$2 != 'Packung' || packs.$1 % 1 != 0) return;
    item['manualPacks'] = item['amount'];
    item['manualSize'] = quantityLabel(size.$1, size.$2);
    item['rememberSize'] = remember;
    item['amount'] = quantityLabel(packs.$1 * size.$1, size.$2);
    item['quantityMissing'] = false;
  }

  Future<void> receiptPackSize(
    Map<String, dynamic> item, {
    bool inStock = false,
  }) async {
    final original = pantryAmount(item);
    final scope = receiptScope;
    final proposal = packProposal(item, inStock: inStock);
    final answer = await askPackSize(
      item,
      proposal: proposal,
      canRemember: !inStock,
    );
    final amount = answer?.size;
    if (!mounted ||
        amount == null ||
        scope != receiptScope ||
        original == null ||
        original != pantryAmount(item)) {
      return;
    }
    if (inStock) {
      if (pantryActionsBlocked ||
          !pantry.contains(item) ||
          original.$2 != 'Packung') {
        return;
      }
      updateUi(
        () =>
            item['amount'] = quantityLabel(original.$1 * amount.$1, amount.$2),
      );
      savePreferences();
      return;
    }
    if (!receiptDraft.contains(item)) return;
    updateUi(() => setReceiptSize(item, amount, remember: answer!.remember));
  }

  Future<({(double, String) size, bool remember})?> askPackSize(
    StockRow item, {
    required ReceiptPackProposal? proposal,
    required bool canRemember,
  }) async {
    final hintKey = canRemember ? packHintKey(item) : null;
    bool remember = hintKey != null;
    String value = proposal == null ? '' : formatDecimal(proposal.size.$1);
    final food = foodProduct(item['name'] as String);
    final eggs = food?.name == 'Eier';
    final count = pantryAmount(item)?.$1 ?? 1;
    var revision = 0;
    String unit =
        proposal?.size.$2 ??
        (const {'Stück', 'ml', 'g'}.contains(food?.unit) ? food!.unit : 'g');
    final form = GlobalKey<FormState>();
    final amount = await showDialog<(double, String)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Inhalt pro Packung'),
          scrollable: true,
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${item['name']} · ${item['amount']}'),
                if (eggs) ...[
                  gap(8),
                  const Text('Wie viele Eier sind in einer Packung?'),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final n in [4, 6, 10, 12, 15, 18])
                        ChoiceChip(
                          label: Text('${n}er'),
                          selected: unit == 'Stück' && value == '$n',
                          onSelected: (_) => refresh(() {
                            value = '$n';
                            unit = 'Stück';
                            revision++;
                          }),
                        ),
                    ],
                  ),
                  if (unit == 'Stück' && (int.tryParse(value) ?? 0) > 0)
                    Text(
                      '${formatDecimal(count)} × $value = ${formatDecimal(count * int.parse(value))} Eier',
                    ),
                ],
                gap(10),
                TextFormField(
                  key: ValueKey(revision),
                  initialValue: value,
                  autofocus: !eggs,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Menge pro Packung',
                  ),
                  onChanged: (v) => refresh(() => value = v.trim()),
                  validator: (_) {
                    final n = double.tryParse(value.replaceAll(',', '.'));
                    if (n == null ||
                        n <= 0 ||
                        !n.isFinite ||
                        parseQuantity('$value $unit') == null) {
                      return 'Bitte eine positive Zahl eingeben.';
                    }
                    if (unit == 'Stück' && n % 1 != 0) {
                      return 'Bitte ganze Stücke eingeben.';
                    }
                    return null;
                  },
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey('unit-$revision'),
                  initialValue: unit,
                  decoration: const InputDecoration(labelText: 'Einheit'),
                  items: [
                    for (final u in ['g', 'kg', 'ml', 'l', 'Stück'])
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => refresh(() => unit = v!),
                ),
                if (hintKey != null)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Beim nächsten Bon vorschlagen'),
                    subtitle: const Text(
                      'Privat für diesen Händler und Artikel merken.',
                    ),
                    value: remember,
                    onChanged: (v) => refresh(() => remember = v ?? false),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                final size = parseQuantity('$value $unit')!;
                Navigator.pop(context, size);
              },
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
    return amount == null ? null : (size: amount, remember: remember);
  }

  Widget receiptLink(
    Map<String, dynamic> item,
    Map<String, String> catalog,
    VoidCallback refresh,
  ) {
    final linked = catalog[item['ingredientId']];
    final candidate = catalog[item['candidate']];
    final family = productFamily(item['name'] as String);
    final pack = pantryAmount(item)?.$2 == 'Packung';
    final hint = packProposal(item);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (linked != null)
          Text(
            '${item['remembered'] == true
                ? 'Gemerkte Zutat'
                : item['reviewed'] == true
                ? 'Geprüfte Zutat'
                : 'Rezeptzutat'} · $linked',
            style: homeText(14, color: homeGreen, weight: FontWeight.w700),
          )
        else if (candidate != null)
          TextButton.icon(
            onPressed: () {
              assignReceiptIngredient(item, item['candidate'] as String);
              refresh();
            },
            icon: const Icon(Icons.check),
            label: Text('Als $candidate zuordnen?'),
          )
        else if (item['unlinked'] == true)
          Text('Ohne Rezeptzuordnung', style: muted)
        else if (family != null)
          Text(
            '$family · Keine eindeutige Zutat im Rezeptkatalog',
            style: muted,
          )
        else
          Text('Keine eindeutige Rezeptzutat', style: muted),
        if (item['catalogPacks'] != null)
          TextButton.icon(
            icon: const Icon(Icons.undo, size: 18),
            label: Text('Katalogmenge · zurück auf ${item['catalogPacks']}'),
            onPressed: () {
              updateUi(() {
                item['amount'] = item.remove('catalogPacks');
              });
              refresh();
            },
          ),
        if (item['manualPacks'] != null)
          TextButton.icon(
            icon: const Icon(Icons.undo, size: 18),
            label: Text(
              "${item['manualPacks']} × ${item['manualSize']} · ändern",
            ),
            onPressed: () {
              updateUi(() {
                item['amount'] = item['manualPacks'];
                item['quantityMissing'] = true;
                clearReceiptPackDecision(item);
              });
              refresh();
            },
          ),
        if (hint != null && needsVolume(item, hint.size.$2))
          Text(
            'Manche Rezepte verwenden ml. Falls auf dem Becher eine Füllmenge in ml steht, kannst du sie unter „Packungsgröße ändern“ eintragen.',
            style: muted,
          ),
        if (hint != null)
          TextButton.icon(
            icon: Icon(
              hint.personal ? Icons.history : Icons.scale_outlined,
              size: 18,
            ),
            label: Text(
              '${hint.personal ? 'Wie zuletzt' : 'Geschätzt'} · ${hint.explanation} übernehmen',
            ),
            onPressed: () {
              updateUi(
                () => setReceiptSize(item, hint.size, remember: hint.personal),
              );
              refresh();
            },
          ),
        if (pack && item['quantityConflict'] != true)
          TextButton.icon(
            icon: const Icon(Icons.scale_outlined, size: 18),
            onPressed: () async {
              await receiptPackSize(item);
              refresh();
            },
            label: Text(
              hint == null ? 'Packungsinhalt ergänzen' : 'Packungsgröße ändern',
            ),
          ),
        if (catalog.isNotEmpty)
          TextButton.icon(
            onPressed: () async {
              await chooseReceiptIngredient(item);
              refresh();
            },
            icon: const Icon(Icons.link, size: 18),
            label: Text(
              linked == null ? 'Zutat auswählen' : 'Zuordnung ändern',
            ),
          ),
        if (item['mappingChanged'] == true && item['mappingKey'] != null)
          Text(
            linked == null
                ? 'Die gemerkte Zuordnung wird beim Import gelöscht.'
                : 'Beim Import für diesen Händler privat merken.',
            style: muted.copyWith(fontSize: 12),
          ),
      ],
    );
  }

  Future<void> previewReceiptText(
    String text, {
    required String source,
    String? fingerprint,
  }) async {
    fingerprint ??= sha256
        .convert(utf8.encode(text.replaceAll(RegExp(r'\s+'), ' ').trim()))
        .toString();
    final parsed = parseReceipt(text);
    if (parsed.items.isEmpty) {
      throw const FormatException(
        'Keine Artikelzeilen mit Preisen erkannt. Bitte einen lesbaren Bon wählen oder den Bontext einfügen.',
      );
    }
    final purchaseDate = receiptPurchaseDate(text, pantryToday);
    final scanKey = receiptScanKey(text, parsed);
    // Keep historical IDs for files imported before scan recognition.
    var previous = scanKey == null ? null : receiptScanIds[scanKey];
    // Before counter weights were decoded, each of these rows was a pack.
    // Keep existing duplicate detection for a second scan of an older PDF.
    if (previous == null &&
        scanKey != null &&
        text.toLowerCase().contains('handeingabe')) {
      final oldText = text.replaceAll(
        RegExp(
          r'^[ \t]*Handeingabe\s+E[- ]?Bon[^\r\n]*',
          multiLine: true,
          caseSensitive: false,
        ),
        '',
      );
      previous = receiptScanIds[receiptScanKey(text, parseReceipt(oldText))];
    }
    await openReceiptReview(
      parsed,
      scanKey: scanKey,
      id: previous == null || receiptAlreadyImported(fingerprint)
          ? fingerprint
          : previous,
      source: source,
      day: purchaseDate == null ? null : dateKey(purchaseDate),
    );
  }

  Future<void> openReceiptReview(
    ParsedReceipt parsed, {
    required String id,
    required String source,
    required String? day,
    String? scanKey,
    bool archived = false,
  }) async {
    if (pantryActionsBlocked || readOnlyPlanning) return;
    final scope = receiptScope;
    final index = await retailIndex();
    if (!mounted ||
        receiptScope != scope ||
        pantryActionsBlocked ||
        readOnlyPlanning) {
      return;
    }
    final stock = stockFromReceipt(id);
    final acknowledged = jsonEncode(stock);
    if (stock.isNotEmpty && !await confirmReceiptRepeat(stock)) return;
    if (!mounted ||
        receiptScope != scope ||
        pantryActionsBlocked ||
        readOnlyPlanning) {
      return;
    }
    final repeat = archived || receiptAlreadyImported(id);
    linkReceiptProducts(parsed, index, archived: archived);
    final purchaseDate = day == null ? null : DateTime.tryParse(day);
    updatePlanning(() {
      receiptDraft = parsed.items;
      receiptMerchant = parsed.merchant;
      receiptMarketKey = null;
      receiptDraftScope = scope;
      pendingScanKey = scanKey;
      receiptAcknowledgedStock = acknowledged;
      receiptReplay = repeat;
      saveReceiptArticles = !hasArchivedReceipt(id);
      receiptDay = day;
      rememberBonPrices = !repeat;
      receiptRecordExpense = !repeat;
      receiptExpenseAmount = repeat
          ? ''
          : parsed.items
                .fold<double>(
                  0,
                  (total, item) => total + (item['price'] as num).toDouble(),
                )
                .toStringAsFixed(2)
                .replaceAll('.', ',');
      receiptExpenseWeek = mondayOf(purchaseDate ?? week);
      receiptIsDemo = false;
      receiptSource = parsed.merchant == 'Kassenbon'
          ? source
          : '${parsed.merchant} · $source';
      receiptFingerprint = id;
      receiptFilter = _ReceiptFilter.all;
      pantryPage = PantryScreen.receipt;
      tab = AppSection.pantry;
    });
  }

  Future<void> importReceiptFile({bool camera = false}) async {
    if (promptGuest(AppSection.pantry)) return;
    try {
      final document = await pantryTask(
        () => readReceiptFile(camera: camera),
        camera ? 'Bonfoto wird gelesen …' : 'Digitaler Bon wird gelesen …',
      );
      if (document == null || !mounted) return;
      await previewReceiptText(
        document['text'] as String,
        source: document['name'] as String,
        fingerprint: document['fingerprint'] as String,
      );
    } catch (error) {
      pantryImportError(error);
    }
  }

  void receiptCaptureInfo() => importReceiptFile(camera: true);

  Future<void> pasteReceiptText() async {
    String text = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bontext einfügen'),
        content: SizedBox(
          width: 500,
          child: TextField(
            key: const ValueKey('receipt-paste-text'),
            onChanged: (value) => text = value,
            minLines: 6,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText:
                  'Artikel und Preise aus deinem digitalen Bon hier einfügen',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, text),
            child: const Text('Artikel erkennen'),
          ),
        ],
      ),
    );
    if (result == null || result.trim().isEmpty || !mounted) return;
    try {
      await previewReceiptText(result, source: 'Eingefügter Bontext');
    } catch (error) {
      pantryImportError(error);
    }
  }

  Future<void> barcodeInfo() async {
    String number = '';
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Barcode erfassen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Scanne den Produktbarcode oder gib seine Nummer ein. Produktdaten werden bei Open Food Facts abgefragt.',
            ),
            gap(16),
            TextField(
              onChanged: (value) => number = value,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'EAN / Barcode'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'photo'),
            child: const Text('Barcode-Foto'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'camera'),
            child: const Text('Kamera'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, number.trim()),
            child: const Text('Produkt suchen'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    try {
      final code = choice == 'camera' || choice == 'photo'
          ? await pantryTask(
              () => scanProductBarcode(camera: choice == 'camera'),
              'Barcode wird erkannt …',
            )
          : choice;
      if (code == null || !mounted) return;
      if (!validProductBarcode(code)) {
        throw const FormatException(
          'Bitte eine gültige EAN mit 8, 12, 13 oder 14 Ziffern eingeben.',
        );
      }
      final mappingKey = productMappingKey('EAN', code);
      final known = productMappings[mappingKey];
      final scope = (widget.user?.id, offlineScope);
      final index = await retailIndex(barcode: true);
      if (!mounted || scope != (widget.user?.id, offlineScope)) return;
      final approved = index.byBarcode(code);
      final linked = planningIngredientOptions.containsKey(known)
          ? known
          : planningIngredientOptions.containsKey(approved?.ingredientId)
          ? approved?.ingredientId
          : null;
      final amount = approved?.ingredientId == linked
          ? approved?.amountFor('1 Packung')
          : null;
      Map<String, dynamic>? product;
      if (amount == null) {
        try {
          product = await pantryTask(
            () => lookupProductBarcode(code),
            'Produkt wird gesucht …',
          );
        } catch (_) {
          if (linked == null) rethrow;
        }
      }
      if (!mounted || scope != (widget.user?.id, offlineScope)) return;
      if (product == null && linked == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Produkt nicht gefunden. Bitte die Angaben manuell ergänzen.',
            ),
          ),
        );
      }
      await editPantryProduct(
        initial: {
          'mappingKey': mappingKey,
          'ingredientId': linked,
          'name': linked != null
              ? planningIngredientOptions[linked]
              : (product?['product_name_de'] as String?)?.trim().isNotEmpty ==
                    true
              ? product!['product_name_de']
              : product?['product_name'] ?? '',
          'amount':
              amount ??
              ((product?['quantity'] as String?)?.isNotEmpty == true
                  ? product!['quantity']
                  : '1 Packung'),
          'location': 'Kühlschrank',
        },
      );
    } catch (error) {
      pantryImportError(error);
    }
  }
}
