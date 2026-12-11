import 'package:material_ui/material_ui.dart';

import '../../../core/quantities.dart';
import '../../recipes/domain/recipe.dart';
import '../domain/everyday_shopping.dart';

class RecurringShoppingPage extends StatefulWidget {
  const RecurringShoppingPage({
    super.key,
    required this.initial,
    required this.week,
    required this.ingredients,
    this.readOnly = false,
  });
  final List<RecurringShoppingItem> initial;
  final String week;
  final List<IngredientAmount> ingredients;
  final bool readOnly;
  @override
  State<RecurringShoppingPage> createState() => _RecurringShoppingPageState();
}

class _RecurringShoppingPageState extends State<RecurringShoppingPage> {
  late final entries = List<RecurringShoppingItem>.from(widget.initial);
  Future<void> edit([int? index]) async {
    final old = index == null ? null : entries[index];
    final form = GlobalKey<FormState>();
    var name = old?.item.name ?? '';
    var quantity = old?.item.quantity.toString() ?? '1';
    var unit = old?.item.unit ?? 'Stück';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          old == null ? 'Regelmäßig kaufen' : 'Standardartikel bearbeiten',
        ),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(labelText: 'Artikel'),
                  onChanged: (v) => name = v.trim(),
                  validator: (_) =>
                      name.isEmpty ? 'Bitte einen Artikel eingeben.' : null,
                ),
                TextFormField(
                  initialValue: quantity,
                  decoration: const InputDecoration(
                    labelText: 'Menge pro Woche',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) => quantity = v,
                  validator: (_) =>
                      normalizeQuantity(
                            double.tryParse(quantity.replaceAll(',', '.')) ?? 0,
                            unit,
                            allowUnknown: true,
                          ) ==
                          null
                      ? 'Bitte eine positive Menge eingeben.'
                      : null,
                ),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: unit,
                  decoration: const InputDecoration(labelText: 'Einheit'),
                  items: [
                    for (final u in ['Stück', 'g', 'kg', 'ml', 'l', 'Packung'])
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => unit = v!,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    final normalized = normalizeQuantity(
      double.parse(quantity.replaceAll(',', '.')),
      unit,
      allowUnknown: true,
    )!;
    final matches = widget.ingredients
        .where((i) => i.name.trim().toLowerCase() == name.toLowerCase())
        .map((i) => i.ingredientId)
        .toSet();
    final value = RecurringShoppingItem(
      id: old?.id ?? 'recurring-${DateTime.now().microsecondsSinceEpoch}',
      item: IngredientAmount(
        matches.length == 1 ? matches.single : 'manual:${name.toLowerCase()}',
        name,
        normalized.$1,
        normalized.$2,
      ),
      enabled: old?.enabled ?? true,
      skippedWeeks: old?.skippedWeeks ?? {},
    );
    setState(() {
      if (index == null) {
        entries.add(value);
      } else {
        entries[index] = value;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Wiederkehrende Einkäufe')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Was brauchst du jede Woche?',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'Aktive Artikel erscheinen einmal je Kalenderwoche. Änderungen gelten für diese und noch nicht begonnene Wochen. Bereits begonnene andere Wochen behalten ihre Liste. Du kannst Artikel dauerhaft pausieren oder nur diese Woche auslassen.',
        ),
        const SizedBox(height: 16),
        if (entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('Zum Beispiel Milch, Brot oder sechs Bananen.'),
          ),
        for (var index = 0; index < entries.length; index++)
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(entries[index].item.name),
                  subtitle: Text(
                    '${entries[index].item.quantity.toString().replaceFirst(RegExp(r"\.0$"), "")} ${entries[index].item.unit} pro Woche',
                  ),
                  value: entries[index].enabled,
                  onChanged: widget.readOnly
                      ? null
                      : (v) => setState(
                          () =>
                              entries[index] = entries[index].copy(enabled: v),
                        ),
                ),
                CheckboxListTile(
                  title: const Text('Diese Woche auslassen'),
                  value: entries[index].skippedWeeks.contains(widget.week),
                  onChanged: widget.readOnly
                      ? null
                      : (v) => setState(() {
                          final weeks = {...entries[index].skippedWeeks};
                          if (v == true) {
                            weeks.add(widget.week);
                          } else {
                            weeks.remove(widget.week);
                          }
                          entries[index] = entries[index].copy(
                            skippedWeeks: weeks,
                          );
                        }),
                ),
                if (!widget.readOnly)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => edit(index),
                        child: const Text('Bearbeiten'),
                      ),
                      IconButton(
                        tooltip: 'Standardartikel entfernen',
                        onPressed: () =>
                            setState(() => entries.removeAt(index)),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        if (!widget.readOnly) ...[
          OutlinedButton.icon(
            onPressed: edit,
            icon: const Icon(Icons.add),
            label: const Text('Standardartikel hinzufügen'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, entries),
            child: const Text('Änderungen übernehmen'),
          ),
        ],
      ],
    ),
  );
}
