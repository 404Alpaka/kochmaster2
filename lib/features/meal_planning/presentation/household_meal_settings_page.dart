import 'package:material_ui/material_ui.dart';

import '../domain/household_meal_options.dart';
import '../domain/planning_diner.dart';
import '../data/weekly_plan_repository.dart' show dateKey;

class HouseholdMealSettingsPage extends StatefulWidget {
  const HouseholdMealSettingsPage({
    super.key,
    required this.initial,
    required this.diners,
    required this.week,
    this.readOnly = false,
    this.defaultPortions = 0,
  });
  final HouseholdMealSettings initial;
  final List<PlanningDiner> diners;
  final DateTime week;
  final bool readOnly;
  final int defaultPortions;
  @override
  State<HouseholdMealSettingsPage> createState() =>
      _HouseholdMealSettingsPageState();
}

class _HouseholdMealSettingsPageState extends State<HouseholdMealSettingsPage> {
  late HouseholdMealMode mode = widget.initial.mode;
  late final attendance = <String, Set<String>>{
    for (final e in widget.initial.dayDiners.entries) e.key: {...e.value},
  };
  Set<String> selected(DateTime date) =>
      attendance[dateKey(date)] ??
      {
        for (final d in widget.diners)
          if (d.participates) d.id,
      };
  static const days = [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gemeinsame Essensplanung')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Wie möchten wir gemeinsam essen?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<HouseholdMealMode>(
              borderRadius: BorderRadius.circular(18),
              initialValue: mode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Rücksichtnahme'),
              items: [
                for (final option in HouseholdMealMode.values)
                  DropdownMenuItem(
                    value: option,
                    child: Text(
                      option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: widget.readOnly
                  ? null
                  : (v) => setState(() => mode = v!),
            ),
            const SizedBox(height: 8),
            Text(mode.hint),
            const SizedBox(height: 12),
            const Text(
              'Feste Ausschlüsse und bestätigte Ernährungsregeln bleiben für jede Person verbindlich. Anpassungen gibt es nur mit einer passenden geprüften Rezeptregel.',
            ),
            const SizedBox(height: 20),
            Text(
              'Wer isst an welchem Tag mit?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (widget.diners.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Lege zuerst Personen unter „Mitessende & feste Regeln“ an.',
                ),
              ),
            for (var day = 0; day < 7; day++) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final date = widget.week.add(Duration(days: day));
                  final ids = selected(date)
                      .intersection(widget.diners.map((d) => d.id).toSet());
                  final portions = attendance.containsKey(dateKey(date))
                      ? ids.length
                      : widget.defaultPortions > ids.length
                      ? widget.defaultPortions
                      : ids.length;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${days[day]} · ${date.day}.${date.month}.',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final d in widget.diners)
                                FilterChip(
                                  key: ValueKey('attendance-$day-${d.id}'),
                                  label: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 210,
                                    ),
                                    child: Text(
                                      d.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  selected: ids.contains(d.id),
                                  onSelected: widget.readOnly
                                      ? null
                                      : (v) => setState(() {
                                          final next = {...ids};
                                          if (v) {
                                            next.add(d.id);
                                          } else {
                                            next.remove(d.id);
                                          }
                                          attendance[dateKey(date)] = next;
                                        }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            ids.isEmpty
                                ? 'Niemand isst mit – kein automatisches Gericht.'
                                : '${ids.length} Personenprofile · $portions Portionen',
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    ),
    bottomNavigationBar: widget.readOnly
        ? null
        : SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  HouseholdMealSettings(mode: mode, dayDiners: attendance),
                ),
                child: const Text('Essensplanung speichern'),
              ),
            ),
          ),
  );
}
