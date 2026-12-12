import '../../../core/formatters.dart';

import 'package:material_ui/material_ui.dart';

import '../domain/menu_event.dart';

String menuEuro(double value) => formatEuro(value);

class MenuCostPage extends StatefulWidget {
  const MenuCostPage({
    super.key,
    required this.initial,
    required this.onSave,
    this.estimates = const {},
    this.readOnly = false,
  });
  final MenuEvent initial;
  final Future<String?> Function(MenuEvent) onSave;
  final Map<String, double> estimates;
  final bool readOnly;
  @override
  State<MenuCostPage> createState() => _MenuCostPageState();
}

class _MenuCostPageState extends State<MenuCostPage> {
  late final values = {
    for (final c in widget.initial.courses)
      c.key:
          (c.costPerPortion ?? widget.estimates[c.recipe.id])
              ?.toStringAsFixed(2)
              .replaceAll('.', ',') ??
          '',
  };
  late String budget =
      widget.initial.budget?.toStringAsFixed(2).replaceAll('.', ',') ?? '';
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  double? amount(String text) => double.tryParse(text.replaceAll(',', '.'));
  String? validate(String? text) {
    if ((text ?? '').trim().isEmpty) return null;
    final n = amount(text!);
    return n == null || !n.isFinite || n < 0 || n > 1000000
        ? 'Bitte einen Betrag von 0 bis 1.000.000 eingeben.'
        : null;
  }

  MenuEvent snapshot() => widget.initial.withSchedule(
    courses: [
      for (final c in widget.initial.courses)
        c.copyWith(
          costPerPortion: amount(values[c.key]!),
          clearCost: values[c.key]!.trim().isEmpty,
        ),
    ],
    budget: amount(budget),
    clearBudget: budget.trim().isEmpty,
  );
  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final failure = await widget.onSave(snapshot());
    if (!mounted) return;
    setState(() {
      busy = false;
      error = failure;
    });
    if (failure == null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final current = snapshot();
    final valid =
        values.values.every((v) => validate(v) == null) &&
        validate(budget) == null;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Menükosten')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    widget.initial.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Eigene Schätzungen pro Rezeptportion. Hinterlegte Rezeptwerte sind vorausgefüllt. Vorrat und Packungsreste verändern diese Gerichtskosten nicht automatisch.',
                  ),
                  const SizedBox(height: 16),
                  for (final course in widget.initial.courses)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${course.type.label} · ${course.recipe.name}',
                            ),
                            Text('${course.portions} geplante Portionen'),
                            TextFormField(
                              key: ValueKey('menu-price-${course.key}'),
                              initialValue: values[course.key],
                              readOnly: busy || widget.readOnly,
                              decoration: const InputDecoration(
                                labelText: 'Euro pro Rezeptportion',
                                helperText: 'Leer = unbekannt, 0 = ausdrücklich kostenfrei',
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              validator: validate,
                              onChanged: (v) =>
                                  setState(() => values[course.key] = v),
                            ),
                          ],
                        ),
                      ),
                    ),
                  TextFormField(
                    key: const ValueKey('menu-budget'),
                    initialValue: budget,
                    readOnly: busy || widget.readOnly,
                    decoration: const InputDecoration(
                      labelText: 'Menübudget in Euro (optional)',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: validate,
                    onChanged: (v) => setState(() => budget = v),
                  ),
                  const SizedBox(height: 20),
                  if (valid) ...[
                    Text(
                      current.costsComplete
                          ? 'Geschätzte Gesamtkosten: ${menuEuro(current.totalCost!)}'
                          : 'Bekannte Teilsumme: ${menuEuro(current.knownCost)}',
                    ),
                    if (!current.costsComplete)
                      Text(
                        '${current.courses.where((c) => c.costPerPortion == null).length} Rezeptwerte sind noch offen.',
                      ),
                    if (current.costPerGuest != null)
                      Text(
                        'Durchschnitt pro Person: ${menuEuro(current.costPerGuest!)} · inklusive Kinder',
                      ),
                    if (current.totalCost != null && current.budget != null)
                      Text(
                        current.totalCost! > current.budget!
                            ? '${menuEuro(current.totalCost! - current.budget!)} über Budget'
                            : '${menuEuro(current.budget! - current.totalCost!)} im Budget übrig',
                      ),
                  ],
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (!widget.readOnly)
                    FilledButton(
                      onPressed: busy ? null : save,
                      child: Text(
                        busy
                            ? 'Wird gespeichert …'
                            : 'Kostenschätzung speichern',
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
}
