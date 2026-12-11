import 'package:material_ui/material_ui.dart';

import '../domain/shopping_pantry.dart';

class PurchaseReviewPage extends StatefulWidget {
  const PurchaseReviewPage({super.key, required this.initial});
  final List<PurchasedShoppingAmount> initial;
  @override
  State<PurchaseReviewPage> createState() => _PurchaseReviewPageState();
}

class _PurchaseReviewPageState extends State<PurchaseReviewPage> {
  final form = GlobalKey<FormState>();
  late final amounts = [
    for (final p in widget.initial)
      p.quantity.toString().replaceFirst(RegExp(r'\.0$'), ''),
  ];
  late final locations = [for (final p in widget.initial) p.location];
  late final dates = [for (final p in widget.initial) p.expires];
  late final selected = [for (final _ in widget.initial) true];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Einkauf abschließen')),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Was hast du tatsächlich gekauft?',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text(
            'Prüfe die Mengen und ergänze bei Bedarf Lagerort und Haltbarkeit. Nur ausgewählte Artikel werden in den Vorrat übernommen.',
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < widget.initial.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(widget.initial[i].item.name),
                      value: selected[i],
                      onChanged: (v) => setState(() => selected[i] = v == true),
                    ),
                    if (selected[i]) ...[
                      TextFormField(
                        initialValue: amounts[i],
                        decoration: InputDecoration(
                          labelText:
                              'Gekaufte Menge (${widget.initial[i].item.unit})',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (v) => amounts[i] = v,
                        validator: (_) {
                          final value = double.tryParse(
                            amounts[i].replaceAll(',', '.'),
                          );
                          return selected[i] &&
                                  (value == null ||
                                      !value.isFinite ||
                                      value <= 0)
                              ? 'Bitte eine positive Menge eingeben.'
                              : null;
                        },
                      ),
                      DropdownButtonFormField<String>(
                        borderRadius: BorderRadius.circular(18),
                        initialValue: locations[i],
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Lagerort',
                        ),
                        items: [
                          for (final value in [
                            'Kühlschrank',
                            'Trocken',
                            'Gefrierfach',
                          ])
                            DropdownMenuItem(value: value, child: Text(value)),
                        ],
                        onChanged: (v) => locations[i] = v!,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              icon: const Icon(Icons.event_outlined),
                              label: Text(
                                dates[i] == null
                                    ? 'Haltbarkeit ergänzen'
                                    : 'Bis ${dates[i]}',
                              ),
                              onPressed: () async {
                                final now = DateTime.now();
                                final date = await showDatePicker(
                                  context: context,
                                  initialDate:
                                      DateTime.tryParse(dates[i] ?? '') ?? now,
                                  firstDate: DateTime(now.year - 1),
                                  lastDate: DateTime(now.year + 10),
                                );
                                if (date != null && mounted) {
                                  setState(
                                    () => dates[i] =
                                        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
                                  );
                                }
                              },
                            ),
                          ),
                          if (dates[i] != null)
                            IconButton(
                              tooltip: 'Datum entfernen',
                              onPressed: () => setState(() => dates[i] = null),
                              icon: const Icon(Icons.close),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
    ),
    bottomNavigationBar: AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('confirm-shopping-transfer'),
                onPressed: !selected.contains(true)
                    ? null
                    : () {
                        if (!form.currentState!.validate()) return;
                        Navigator.pop(context, [
                          for (var i = 0; i < selected.length; i++)
                            if (selected[i])
                              PurchasedShoppingAmount(
                                item: widget.initial[i].item,
                                quantity: double.parse(
                                  amounts[i].replaceAll(',', '.'),
                                ),
                                location: locations[i],
                                expires: dates[i],
                              ),
                        ]);
                      },
                icon: const Icon(Icons.inventory_2_outlined, size: 20),
                label: const Text(
                  'In den Vorrat übernehmen',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
