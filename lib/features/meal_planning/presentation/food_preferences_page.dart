import 'package:material_ui/material_ui.dart';

import '../../recipes/domain/recipe.dart';
import '../domain/planning_offers.dart';
import '../../offers/presentation/market_offers_controller.dart';
import '../../offers/presentation/offer_planning_controls.dart';

class FoodPreferences {
  const FoodPreferences({
    required this.diet,
    required this.exclusions,
    required this.servings,
    required this.days,
    required this.minutes,
    required this.budget,
    this.selectedDays,
    this.offerPlanning = const OfferPlanningOptions(),
  });
  final String diet;
  final Set<String> exclusions;
  final int servings, days, minutes;
  final double? budget;
  final Set<int>? selectedDays;
  final OfferPlanningOptions offerPlanning;
}

class FoodPreferencesPage extends StatefulWidget {
  const FoodPreferencesPage({
    super.key,
    required this.initial,
    this.week,
    this.creatingPlan = false,
    this.onEditPeople,
    this.onEditHouseholdPlanning,
    this.offersController,
    this.ingredientOptions = const {},
  });
  final FoodPreferences initial;
  final DateTime? week;
  final bool creatingPlan;
  final VoidCallback? onEditPeople, onEditHouseholdPlanning;
  final MarketOffersController? offersController;
  final Map<String, String> ingredientOptions;
  @override
  State<FoodPreferencesPage> createState() => _FoodPreferencesPageState();
}

class _FoodPreferencesPageState extends State<FoodPreferencesPage> {
  final form = GlobalKey<FormState>();
  late String diet = widget.initial.diet;
  late final exclusions = {...widget.initial.exclusions};
  late int servings = widget.initial.servings;
  late int days = widget.initial.days;
  late final selectedDays = {...?widget.initial.selectedDays};
  bool showPastDays = false;
  late int minutes = widget.initial.minutes;
  late bool limitBudget = widget.initial.budget != null;
  late OfferPlanningOptions offerPlanning = widget.initial.offerPlanning;
  late final budget = TextEditingController(
    text: (widget.initial.budget ?? 75).toStringAsFixed(2).replaceAll('.', ','),
  );
  @override
  void dispose() {
    budget.dispose();
    super.dispose();
  }

  Widget section(String title, String hint, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(hint),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.creatingPlan ? 'Dein erster Plan' : 'Essenspräferenzen',
      ),
    ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          icon: const Icon(Icons.check),
          label: Text(
            widget.creatingPlan
                ? 'Vorschlag ansehen'
                : 'Präferenzen übernehmen',
          ),
          onPressed: () {
            if (!form.currentState!.validate()) return;
            Navigator.pop(
              context,
              FoodPreferences(
                diet: diet,
                exclusions: exclusions,
                servings: servings,
                days: days,
                selectedDays: widget.week == null ? null : {...selectedDays},
                offerPlanning: offerPlanning,
                minutes: minutes,
                budget: limitBudget
                    ? double.parse(budget.text.trim().replaceAll(',', '.'))
                    : null,
              ),
            );
          },
        ),
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Text(
                'So passt der Plan zu dir',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 6),
              const Text(
                'Deine Angaben gelten für neue Vorschläge. Du kannst sie später ändern.',
              ),
              const SizedBox(height: 16),
              if (widget.offersController != null)
                OfferPlanningControls(
                  controller: widget.offersController!,
                  options: offerPlanning,
                  ingredients: widget.ingredientOptions,
                  week: widget.week ?? DateTime.now(),
                  onChanged: (value) => setState(() => offerPlanning = value),
                ),
              if (widget.onEditPeople != null)
                OutlinedButton.icon(
                  onPressed: widget.onEditPeople,
                  icon: const Icon(Icons.people_outline),
                  label: const Text('Personen & Essensprofile'),
                ),
              if (widget.onEditHouseholdPlanning != null)
                TextButton(
                  onPressed: widget.onEditHouseholdPlanning,
                  child: const Text('Rücksichtnahme & Mitessende pro Tag'),
                ),
              section(
                'Für wie viele?',
                'Die Zutaten passen sich an deine Portionen an.',
                [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Weniger Personen',
                        onPressed: servings > 1
                            ? () => setState(() => servings--)
                            : null,
                        icon: const Icon(Icons.remove),
                      ),
                      Expanded(
                        child: Text(
                          '$servings ${servings == 1 ? 'Person' : 'Personen'}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Mehr Personen',
                        onPressed: servings < 30
                            ? () => setState(() => servings++)
                            : null,
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ],
              ),
              section(
                'An welchen Tagen?',
                'Wähle die Abendessen, die du planen möchtest.',
                [
                  if (widget.week != null) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var day = 0; day < 7; day++)
                          if (showPastDays ||
                              widget.week!
                                  .add(Duration(days: day))
                                  .isAfter(
                                    DateTime.now().subtract(
                                      const Duration(days: 1),
                                    ),
                                  ) ||
                              selectedDays.contains(day))
                            FilterChip(
                              key: ValueKey('planning-day-$day'),
                              showCheckmark: false,
                              label: Text(
                                '${const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'][day]} ${widget.week!.add(Duration(days: day)).day}.',
                              ),
                              selected: selectedDays.contains(day),
                              onSelected: (value) => setState(() {
                                if (value) {
                                  selectedDays.add(day);
                                } else if (selectedDays.length > 1) {
                                  selectedDays.remove(day);
                                }
                                days = selectedDays.length;
                              }),
                            ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('${selectedDays.length} Abendessen ausgewählt'),
                    if (!showPastDays &&
                        widget.week!.isBefore(
                          DateTime.now().subtract(const Duration(days: 1)),
                        ))
                      TextButton(
                        onPressed: () => setState(() => showPastDays = true),
                        child: const Text('Alle Wochentage anzeigen'),
                      ),
                  ] else
                    Wrap(
                      spacing: 8,
                      children: [
                        for (var count = 1; count <= 7; count++)
                          ChoiceChip(
                            label: Text(
                              '$count ${count == 1 ? 'Tag' : 'Tage'}',
                            ),
                            selected: days == count,
                            onSelected: (_) => setState(() => days = count),
                          ),
                      ],
                    ),
                ],
              ),
              section('Wie isst du?', 'Was kommt bei dir auf den Teller?', [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final value in [
                      'Ohne Einschränkung',
                      ...planningDiets,
                    ])
                      ChoiceChip(
                        label: Text(
                          value == 'Ohne Einschränkung' ? 'Alles' : value,
                        ),
                        selected: diet == value,
                        onSelected: (_) => setState(() => diet = value),
                      ),
                  ],
                ),
              ]),
              Card(
                child: ExpansionTile(
                  key: const ValueKey('food-preferences-allergens'),
                  initiallyExpanded: exclusions.isNotEmpty,
                  title: const Text('Allergene & Ausschlüsse'),
                  subtitle: Text(
                    exclusions.isEmpty
                        ? 'Keine angegeben · zum Prüfen öffnen'
                        : exclusions.join(', '),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  children: [
                    const Text(
                      'Für ausgewählte Ausschlüsse werden nur Rezepte mit passenden geprüften Angaben vorgeschlagen.',
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final allergen in planningAllergens)
                          FilterChip(
                            label: Text(allergen),
                            selected: exclusions.contains(allergen),
                            onSelected: (selected) => setState(() {
                              if (selected) {
                                exclusions.add(allergen);
                              } else {
                                exclusions.remove(allergen);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              ExpansionTile(
                key: const ValueKey('optional-planning-preferences'),
                initiallyExpanded: !widget.creatingPlan,
                title: const Text('Kochzeit & Budget'),
                subtitle: const Text('Optional'),
                tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  section(
                    'Zeit zum Kochen',
                    'Wie lange darf ein Gericht dauern?',
                    [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final count in {
                            ...[15, 30, 45, 60, 0],
                            minutes,
                          })
                            ChoiceChip(
                              label: Text(
                                count == 0 ? 'Flexibel' : '$count Min.',
                              ),
                              selected: minutes == count,
                              onSelected: (_) =>
                                  setState(() => minutes = count),
                            ),
                        ],
                      ),
                    ],
                  ),
                  section(
                    'Dein Wochenbudget',
                    'Dein Ziel für die geplanten Abendessen.',
                    [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Budget festlegen'),
                        value: limitBudget,
                        onChanged: (value) =>
                            setState(() => limitBudget = value),
                      ),
                      if (limitBudget)
                        TextFormField(
                          key: const ValueKey('food-preferences-budget'),
                          controller: budget,
                          onTapOutside: (_) =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                          textInputAction: TextInputAction.done,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Budget pro Woche',
                            suffixText: '€',
                          ),
                          validator: (value) {
                            final n = double.tryParse(
                              (value ?? '').trim().replaceAll(',', '.'),
                            );
                            return n == null ||
                                    !n.isFinite ||
                                    n < 5 ||
                                    n > 10000
                                ? 'Bitte ein Budget zwischen 5 und 10.000 € eingeben.'
                                : null;
                          },
                        ),
                      const SizedBox(height: 10),
                      const Text(
                        'Das Budget ist ein Planungsziel. Eine Prüfung anhand aktueller Produktpreise ist noch nicht verfügbar.',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
