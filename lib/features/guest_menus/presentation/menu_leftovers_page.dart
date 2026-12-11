import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/local_store.dart';
import '../domain/menu_event.dart';
import '../domain/menu_leftovers.dart';

class MenuLeftoversPage extends StatefulWidget {
  const MenuLeftoversPage({
    super.key,
    required this.event,
    required this.ledger,
    required this.storageKey,
    required this.onTransfer,
  });
  final MenuEvent event;
  final Map<String, double> ledger;
  final String storageKey;
  final Future<String?> Function(MenuLeftoverBatch) onTransfer;
  @override
  State<MenuLeftoversPage> createState() => _MenuLeftoversPageState();
}

class _MenuLeftoversPageState extends State<MenuLeftoversPage> {
  late String id, courseKey;
  String amount = '', units = '1', location = 'Kühlschrank';
  late DateTime cooked, stored;
  bool confirmed = false, busy = false, restored = false;
  String? error;
  final form = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    id = 'leftover-${DateTime.now().microsecondsSinceEpoch}';
    courseKey = widget.event.courses.first.key;
    final now = DateTime.now();
    cooked = stored = DateTime(now.year, now.month, now.day);
    try {
      final raw = LocalStore.instance.read(widget.storageKey);
      if (raw != null) {
        final batch = MenuLeftoverBatch.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        if (widget.event.courses.any((c) => c.key == batch.courseKey)) {
          id = batch.id;
          courseKey = batch.courseKey;
          amount = '${batch.originalPortions}';
          units = '${batch.storagePortions}';
          location = batch.location;
          cooked = batch.cookedOn;
          stored = batch.storedOn ?? cooked;
          restored = true;
        }
      }
    } catch (_) {
      error = 'Eine offene Übernahme konnte nicht gelesen werden. Bitte prüfe den Vorrat vor einem neuen Versuch.';
    }
  }

  MenuLeftoverBatch? batch() {
    final n = double.tryParse(amount.replaceAll(',', '.')),
        count = int.tryParse(units);
    return n == null || count == null
        ? null
        : MenuLeftoverBatch(
            id: id,
            courseKey: courseKey,
            originalPortions: n,
            storagePortions: count,
            cookedOn: cooked,
            storedOn: stored,
            location: location,
          );
  }

  void remember() {
    final value = batch();
    if (value != null &&
        value.originalPortions.isFinite &&
        value.originalPortions > 0) {
      LocalStore.instance.writeLater(
        widget.storageKey,
        jsonEncode(value.toJson()),
      );
    }
  }

  Future<void> transfer() async {
    if (!form.currentState!.validate()) return;
    if (!confirmed) {
      setState(
        () => error =
            'Bitte bestätige die tatsächlich gekochten und übrigen Mengen.',
      );
      return;
    }
    final value = batch()!;
    final problem = value.validation(
      widget.event,
      widget.ledger,
      DateTime.now(),
    );
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    remember();
    final failure = await widget.onTransfer(value);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        busy = false;
        error = failure;
      });
      return;
    }
    try {
      await LocalStore.instance.write(widget.storageKey, null);
    } catch (_) {
      /* Transfer ID remains idempotent. */
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> pickDate(bool cooking) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: cooking ? cooked : stored,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (date != null && mounted) {
      setState(() {
        cooking ? cooked = date : stored = date;
        confirmed = false;
      });
      remember();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Menüreste aufbewahren')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Form(
            key: form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  widget.event.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (restored)
                  const Text(
                    'Eine offene Übernahme wurde wiederhergestellt. Bitte prüfe die gespeicherten Angaben und den Vorrat.',
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: courseKey,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Welches Gericht ist übrig?',
                  ),
                  items: [
                    for (final c in widget.event.courses)
                      DropdownMenuItem(
                        value: c.key,
                        child: Text('${c.type.label}: ${c.recipe.name}'),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (v) {
                          setState(() {
                            courseKey = v!;
                            confirmed = false;
                          });
                          remember();
                        },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('menu-leftover-amount'),
                  initialValue: amount,
                  readOnly: busy,
                  decoration: const InputDecoration(
                    labelText: 'Übrig in ursprünglichen Menüportionen',
                    helperText: 'Auch Teilportionen, z. B. 1,5.',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) {
                    setState(() {
                      amount = v;
                      confirmed = false;
                    });
                    remember();
                  },
                  validator: (_) {
                    final n = double.tryParse(amount.replaceAll(',', '.'));
                    return n == null || !n.isFinite || n <= 0
                        ? 'Bitte eine positive Menge eingeben.'
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('menu-leftover-units'),
                  initialValue: units,
                  readOnly: busy,
                  decoration: const InputDecoration(
                    labelText: 'Auf wie viele Vorratsportionen verteilen?',
                    helperText:
                        'Diese Portionen kannst du später einzeln einplanen.',
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (v) {
                    setState(() {
                      units = v;
                      confirmed = false;
                    });
                    remember();
                  },
                  validator: (_) {
                    final n = int.tryParse(units);
                    return n == null || n < 1 || n > 120
                        ? 'Bitte 1 bis 120 Vorratsportionen eingeben.'
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: location,
                  decoration: const InputDecoration(labelText: 'Lagerort'),
                  items: [
                    for (final l in ['Kühlschrank', 'Gefrierfach'])
                      DropdownMenuItem(value: l, child: Text(l)),
                  ],
                  onChanged: busy
                      ? null
                      : (v) {
                          setState(() {
                            location = v!;
                            confirmed = false;
                          });
                          remember();
                        },
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: busy ? null : () => pickDate(true),
                  child: Text(
                    'Gekocht am ${cooked.day}.${cooked.month}.${cooked.year}',
                  ),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => pickDate(false),
                  child: Text(
                    'Gelagert seit ${stored.day}.${stored.month}.${stored.year}',
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Bereits gekocht und diese Menge ist tatsächlich übrig',
                  ),
                  value: confirmed,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => confirmed = v == true),
                ),
                const Text(
                  'Lagerung und Eignung vor Verwendung prüfen. Die Übernahme verbraucht keine rohen Vorräte und setzt die Zutaten beim erneuten Einplanen nicht auf den Einkauf.',
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy ? null : transfer,
                  child: Text(
                    busy
                        ? 'Wird übernommen …'
                        : 'In fertige Mahlzeiten übernehmen',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
