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

  bool receiptAlreadyImported(String id) =>
      importedReceiptIds.contains(id) ||
      pantry.any(
        (item) => (item['sourceReceiptIds'] as List? ?? []).contains(id),
      );

  String productMappingKey(String retailer, String label) =>
      sha256.convert(utf8.encode('$retailer|${productKey(label)}')).toString();

  Future<RetailIndex> retailIndex() async {
    final products = widget.client == null
        ? <RetailProduct>[]
        : await RetailProductRepository(widget.client!)
              .published(offline: cloudOffline);
    return RetailIndex(products, mounted ? planningIngredientOptions : {});
  }

  void linkReceiptProducts(ParsedReceipt receipt, RetailIndex index) {
    final catalog = planningIngredientOptions;
    final dictionary = IngredientDictionary(catalog);
    for (final item in receipt.items) {
      final label = item['name'] as String;
      final key = productMappingKey(receipt.merchant, label);
      final saved = productMappings[key];
      final known = saved != null && catalog.containsKey(saved);
      final product = index.byLabel(receipt.merchant, label);
      final approved =
          product != null && catalog.containsKey(product.ingredientId);
      final id = known
          ? saved
          : approved
          ? product.ingredientId
          : dictionary.resolve(label);
      final count = item['amount'] as String;
      final printed = receiptWeight(label, count);
      final pack = approved && product.ingredientId == id
          ? product.amountFor(count)
          : null;
      final amount = printed ?? pack;
      if (approved && product.ingredientId == id) {
        item['retailProductId'] = product.id;
        item['retailEan'] = product.ean;
      }
      if (approved && !known) item['reviewed'] = true;
      if (printed == null && pack != null) {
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
        if (item['selected'] == true) {
          item['candidate'] = dictionary.suggest(label) ?? index.suggest(label);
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
        item['ingredientId'] = id.isEmpty ? null : id;
        if (id.isEmpty) {
          item['unlinked'] = true;
        } else {
          item.remove('unlinked');
        }
        item.remove('retailProductId');
        item.remove('retailEan');
        item.remove('reviewed');
        if (item.containsKey('catalogPacks')) {
          item['amount'] = item.remove('catalogPacks');
        }
        item['mappingChanged'] = true;
        item.remove('candidate');
        item.remove('remembered');
        if (id.isNotEmpty) item['selected'] = true;
        receiptResolved = false;
      });

  Future<void> receiptPackSize(Map<String, dynamic> item) async {
    final count = pantryAmount(item)?.$1;
    if (count == null) return;
    String value = '';
    String unit = 'g';
    final form = GlobalKey<FormState>();
    final amount = await showDialog<String>(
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
                gap(10),
                TextFormField(
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Menge pro Packung',
                  ),
                  onChanged: (v) => value = v.trim(),
                  validator: (_) =>
                      parseQuantity('$value $unit')?.$2 ==
                          canonicalQuantityUnit(unit)
                      ? null
                      : 'Bitte eine positive Zahl eingeben.',
                ),
                DropdownButtonFormField<String>(
                  initialValue: unit,
                  decoration: const InputDecoration(labelText: 'Einheit'),
                  items: [
                    for (final u in ['g', 'kg', 'ml', 'l', 'Stück'])
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => refresh(() => unit = v!),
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
                Navigator.pop(context, quantityLabel(size.$1 * count, size.$2));
              },
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || amount == null) return;
    updateUi(() {
      item['amount'] = amount;
      item['quantityMissing'] = false;
      receiptResolved = false;
    });
  }

  Widget receiptLink(Map<String, dynamic> item, Map<String, String> catalog) {
    final linked = catalog[item['ingredientId']];
    final candidate = catalog[item['candidate']];
    final family = productFamily(item['name'] as String);
    final pack = pantryAmount(item)?.$2 == 'Packung';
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
            onPressed: () =>
                assignReceiptIngredient(item, item['candidate'] as String),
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
            onPressed: () => updateUi(() {
              item['amount'] = item.remove('catalogPacks');
              receiptResolved = false;
            }),
          ),
        if (pack)
          TextButton.icon(
            icon: const Icon(Icons.scale_outlined, size: 18),
            onPressed: () => receiptPackSize(item),
            label: const Text('Packungsinhalt ergänzen'),
          ),
        if (catalog.isNotEmpty)
          TextButton.icon(
            onPressed: () => chooseReceiptIngredient(item),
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
    if (receiptAlreadyImported(fingerprint)) {
      throw const FormatException(
        'Dieser Bon wurde bereits übernommen. Dein Vorrat wurde nicht verändert.',
      );
    }
    final parsed = parseReceipt(text);
    if (parsed.items.isEmpty) {
      throw const FormatException(
        'Keine Artikelzeilen mit Preisen erkannt. Bitte einen lesbaren Bon wählen oder den Bontext einfügen.',
      );
    }
    final scope = (widget.user?.id, offlineScope);
    final index = await retailIndex();
    if (!mounted ||
        scope != (widget.user?.id, offlineScope) ||
        receiptAlreadyImported(fingerprint)) {
      return;
    }
    linkReceiptProducts(parsed, index);
    updatePlanning(() {
      receiptDraft = parsed.items;
      receiptMerchant = parsed.merchant;
      receiptMarketKey = null;
      final purchaseDate = receiptPurchaseDate(text, pantryToday);
      receiptDay = purchaseDate == null ? null : dateKey(purchaseDate);
      rememberBonPrices = true;
      receiptRecordExpense = true;
      receiptExpenseAmount = parsed.items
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
      receiptFingerprint = fingerprint;
      receiptResolved = false;
      showAllReceiptItems = false;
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
      final index = await retailIndex();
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
