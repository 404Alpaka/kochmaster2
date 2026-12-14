import 'package:material_ui/material_ui.dart';

import '../../../core/formatters.dart';
import '../../../core/quantities.dart';
import '../../meal_planning/domain/receipt_parser.dart';
import '../domain/ingredient_dictionary.dart';
import '../domain/retail_products.dart';
import '../data/retail_product_repository.dart';

class RetailAdminPage extends StatefulWidget {
  const RetailAdminPage({
    super.key,
    required this.repository,
    required this.ingredients,
  });
  final RetailProductRepository repository;
  final Map<String, String> ingredients;
  @override
  State<RetailAdminPage> createState() => _RetailAdminPageState();
}

class _RetailAdminPageState extends State<RetailAdminPage> {
  late Future<List<RetailProduct>> rows;
  String search = '';
  bool drafts = false;
  @override
  void initState() {
    super.initState();
    rows = widget.repository.load(review: true);
  }

  final selected = <RetailProduct>{};
  bool busy = false;
  void refresh() => setState(() {
    selected.clear();
    rows = widget.repository.load(review: true);
  });

  String details(RetailProduct p) => [
    widget.ingredients[p.ingredientId] ?? p.ingredientId,
    if (p.pack != null)
      quantityLabel(p.pack!.$1, p.pack!.$2)
    else
      'Menge offen',
    if (p.ean != null) 'EAN ${p.ean}',
  ].join(' · ');

  Future<void> reviewSelection() async {
    final batch = selected.toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Für alle freigeben?'),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Prüfe jede Zuordnung. Fehlende Mengen kannst du später ergänzen.',
              ),
              for (final p in batch)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${p.retailer} · ${p.label}'),
                  subtitle: Text(details(p)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text('${batch.length} freigeben'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    var count = 0;
    try {
      count = await widget.repository.approveDrafts(batch);
    } finally {
      if (mounted) {
        busy = false;
        refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$count von ${batch.length} Freigaben bestätigt.'
              '${count == batch.length ? "" : " Bitte übrige Einträge erneut prüfen."}',
            ),
          ),
        );
      }
    }
  }

  Future<void> edit([RetailProduct? product]) async {
    final form = GlobalKey<FormState>();
    var retailer = product?.retailer ?? supportedRetailers.first;
    var label = product?.label ?? '';
    var ean = product?.ean ?? '';
    var amount = product?.pack == null ? '' : formatDecimal(product!.pack!.$1);
    var unit = product?.pack?.$2 ?? 'g';
    var ingredient = product?.ingredientId;
    var approved = product?.approved ?? false;
    var saving = false;
    String? error;
    final ingredients = widget.ingredients.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) {
          void change(VoidCallback action) => update(() {
            action();
            approved = false;
            error = null;
          });
          return PopScope(
            canPop: !saving,
            child: AlertDialog(
              title: Text(
                product == null ? 'Produkt anlegen' : 'Produkt prüfen',
              ),
              scrollable: true,
              content: SizedBox(
                width: 440,
                child: AbsorbPointer(
                  absorbing: saving,
                  child: Form(
                    key: form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: retailer,
                          decoration: const InputDecoration(
                            labelText: 'Händler',
                          ),
                          items: [
                            for (final name in supportedRetailers)
                              DropdownMenuItem(value: name, child: Text(name)),
                          ],
                          onChanged: (v) => change(() => retailer = v!),
                        ),
                        TextFormField(
                          initialValue: label,
                          decoration: const InputDecoration(
                            labelText: 'Bezeichnung auf dem Bon',
                          ),
                          maxLength: 120,
                          validator: (_) => productKey(label).length < 2
                              ? 'Produktnamen eingeben'
                              : null,
                          onChanged: (v) => change(() => label = v.trim()),
                        ),
                        TextFormField(
                          initialValue: ean,
                          decoration: const InputDecoration(
                            labelText: 'EAN (optional)',
                          ),
                          keyboardType: TextInputType.number,
                          validator: (_) =>
                              ean.isEmpty || validProductBarcode(ean)
                              ? null
                              : 'Prüfziffer oder Länge ungültig',
                          onChanged: (v) => change(() => ean = v.trim()),
                        ),
                        DropdownButtonFormField<String>(
                          initialValue:
                              widget.ingredients.containsKey(ingredient)
                              ? ingredient
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Rezeptzutat',
                          ),
                          items: [
                            for (final e in ingredients)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(
                                  e.value,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          validator: (v) =>
                              v == null ? 'Zutat auswählen' : null,
                          onChanged: (v) => change(() => ingredient = v),
                        ),
                        TextFormField(
                          initialValue: amount,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Menge je Packung (optional)',
                          ),
                          validator: (_) {
                            if (amount.isEmpty) return null;
                            final n = double.tryParse(
                              amount.replaceAll(',', '.'),
                            );
                            if (n == null ||
                                !n.isFinite ||
                                n <= 0 ||
                                n > 100000 ||
                                unit == 'Stück' && n % 1 != 0) {
                              return 'Menge prüfen';
                            }
                            return null;
                          },
                          onChanged: (v) => change(() => amount = v.trim()),
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: unit,
                          decoration: const InputDecoration(
                            labelText: 'Einheit',
                          ),
                          items: [
                            for (final u in ['g', 'ml', 'Stück'])
                              DropdownMenuItem(value: u, child: Text(u)),
                          ],
                          onChanged: (v) => change(() => unit = v!),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: approved,
                          onChanged: (v) => update(() => approved = v),
                          title: const Text('Für alle freigeben'),
                          subtitle: const Text(
                            'Nur eindeutige, geprüfte Angaben veröffentlichen. Keine personenbezogenen Daten eintragen.',
                          ),
                        ),
                        if (error != null)
                          Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialog),
                  child: const Text('Abbrechen'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          if (!form.currentState!.validate()) return;
                          update(() => saving = true);
                          try {
                            await widget.repository.save(
                              RetailProduct(
                                id: product?.id,
                                retailer: retailer,
                                label: label,
                                ingredientId: ingredient!,
                                ean: ean.isEmpty ? null : ean,
                                pack: amount.isEmpty
                                    ? null
                                    : (
                                        double.parse(
                                          amount.replaceAll(',', '.'),
                                        ),
                                        unit,
                                      ),
                                approved: approved,
                              ),
                            );
                            if (dialog.mounted) Navigator.pop(dialog, true);
                          } catch (_) {
                            if (dialog.mounted) {
                              update(() {
                                saving = false;
                                error = 'Speichern fehlgeschlagen. Prüfe Verbindung, Rechte und doppelte Bonbezeichnungen.';
                              });
                            }
                          }
                        },
                  child: Text(
                    approved ? 'Veröffentlichen' : 'Als Entwurf speichern',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (mounted && saved == true) refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Produktkatalog'),
      actions: [
        IconButton(
          onPressed: busy ? null : () => edit(),
          tooltip: 'Produkt anlegen',
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Händler, Produkt, EAN oder Zutat',
                  ),
                  enabled: !busy,
                  onChanged: (v) => setState(() {
                    selected.clear();
                    search = productKey(v);
                  }),
                ),
              ),
              SwitchListTile(
                title: const Text('Nur Entwürfe'),
                value: drafts,
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        selected.clear();
                        drafts = v;
                      }),
              ),
              if (busy)
                const LinearProgressIndicator()
              else if (selected.isNotEmpty)
                FilledButton.icon(
                  onPressed: reviewSelection,
                  icon: const Icon(Icons.checklist),
                  label: Text('Auswahl prüfen (${selected.length})'),
                ),
              Expanded(
                child: FutureBuilder<List<RetailProduct>>(
                  future: rows,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: TextButton(
                          onPressed: refresh,
                          child: const Text(
                            'Katalog nicht verfügbar. Erneut laden',
                          ),
                        ),
                      );
                    }
                    if (snapshot.connectionState != ConnectionState.done ||
                        !snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final codes = <String, RetailProduct>{};
                    final conflicts = <String>{};
                    for (final p in snapshot.data!) {
                      final code = p.ean;
                      if (code == null) continue;
                      final other = codes.putIfAbsent(code, () => p);
                      if (other.ingredientId != p.ingredientId ||
                          other.pack != p.pack) {
                        conflicts.add(code);
                      }
                    }
                    final visible = snapshot.data!
                        .where(
                          (p) =>
                              (!drafts || !p.approved) &&
                              productKey(
                                '${p.retailer} ${p.label} ${p.ean ?? ''} ${widget.ingredients[p.ingredientId] ?? p.ingredientId}',
                              ).contains(search),
                        )
                        .toList();
                    if (visible.isEmpty) {
                      return const Center(
                        child: Text('Keine passenden Produkte.'),
                      );
                    }
                    return ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (context, i) {
                        final p = visible[i];
                        final issue = conflicts.contains(p.ean)
                            ? 'EAN-Konflikt'
                            : !widget.ingredients.containsKey(p.ingredientId)
                            ? 'Zutat prüfen'
                            : null;
                        return ListTile(
                          leading: p.approved || issue != null || p.id == null
                              ? null
                              : Checkbox(
                                  value: selected.contains(p),
                                  onChanged: busy
                                      ? null
                                      : (v) => setState(() {
                                          if (v == true) {
                                            selected.add(p);
                                          } else {
                                            selected.remove(p);
                                          }
                                        }),
                                ),
                          onTap: busy ? null : () => edit(p),
                          title: Text('${p.retailer} · ${p.label}'),
                          subtitle: Text(
                            [
                              details(p),
                              p.approved ? 'Freigegeben' : 'Entwurf',
                              ?issue,
                            ].join(' · '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
