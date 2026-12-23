import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../recipes/domain/recipe.dart';
import '../domain/planning_offers.dart';
import '../../offers/presentation/market_offers_controller.dart';
import '../../offers/presentation/offer_planning_controls.dart';
import '../../offers/presentation/rewe_market_picker.dart';
import '../../offers/domain/market_offer.dart';

part 'food_preferences_onboarding.dart';

const planningSupermarkets = [
  'REWE',
  'Penny',
  'Lidl',
  'Aldi',
  'Edeka',
  'Kaufland',
  'Netto',
  'Andere Märkte',
];

class FoodPreferences {
  const FoodPreferences({
    required this.diet,
    required this.exclusions,
    required this.servings,
    required this.days,
    required this.minutes,
    required this.budget,
    this.selectedDays,
    this.supermarkets = const {},
    this.offerPlanning = const OfferPlanningOptions(),
  });
  final String diet;
  final Set<String> exclusions;
  final int servings, days, minutes;
  final double? budget;
  final Set<int>? selectedDays;
  final Set<String> supermarkets;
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
  static const invalidBudgetMessage =
      'Bitte ein Budget zwischen 5 und 10.000 € eingeben.';
  late String diet = widget.initial.diet;
  late final exclusions = {...widget.initial.exclusions};
  late int servings = widget.initial.servings;
  late int days = widget.initial.days;
  late final selectedDays = {...?widget.initial.selectedDays};
  late final supermarkets = <String>{
    if (widget.initial.supermarkets.contains('REWE') ||
        widget.initial.offerPlanning.enabled)
      'REWE',
  };
  final branchPicker = GlobalKey<ReweMarketPickerState>();
  final onboardingScroll = ScrollController();
  int onboardingStep = 0;
  String exclusionSearch = '';
  void updateOnboarding(VoidCallback action) => setState(action);
  bool showPastDays = false;
  late int minutes = widget.initial.minutes;
  late bool limitBudget = widget.initial.budget != null;
  late OfferPlanningOptions offerPlanning = widget.initial.offerPlanning;
  late final budget = TextEditingController(
    text: (widget.initial.budget ?? 75).toStringAsFixed(2).replaceAll('.', ','),
  );

  void selectRewe(bool selected) {
    final markets =
        widget.offersController?.markets
            .where((m) => m.retailer == OfferRetailer.rewe)
            .toList() ??
        [];
    final market =
        markets.where((m) => m.key == offerPlanning.marketKey).firstOrNull ??
        (markets.length == 1 ? markets.single : null);
    setState(() {
      if (selected) {
        supermarkets.add('REWE');
      } else {
        supermarkets.remove('REWE');
      }
      offerPlanning = offerPlanning.copyWith(
        enabled: selected && market != null,
      );
      if (selected && market != null) setReweBranch(market);
    });
  }

  void setReweBranch(OfferMarket market) {
    final today = widget.offersController?.clock() ?? DateTime.now();
    offerPlanning = offerPlanning.copyWith(
      enabled: true,
      marketKey: market.key,
      purchaseDate:
          offerPlanning.purchaseDate ??
          (widget.week?.isAfter(today) == true ? widget.week : today),
    );
  }

  Widget reweBranchPicker() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
    child: widget.offersController == null
        ? const Text(
            'Die Marktauswahl ist gerade nicht verfügbar. Du kannst deine Filiale später ergänzen.',
          )
        : ReweMarketPicker(
            key: branchPicker,
            onSearchChanged: widget.creatingPlan ? () => setState(() {}) : null,
            controller: widget.offersController!,
            selectedKey: offerPlanning.enabled ? offerPlanning.marketKey : null,
            onSelected: (market) => setState(() => setReweBranch(market)),
          ),
  );
  @override
  void dispose() {
    budget.dispose();
    onboardingScroll.dispose();
    super.dispose();
  }

  void acceptPreferences() {
    final amount = limitBudget ? parseBudget(budget.text) : null;
    final visibleFieldsValid = form.currentState?.validate() ?? true;
    if (limitBudget && amount == null) {
      if (widget.creatingPlan) changeOnboardingStep(3);
      if (visibleFieldsValid) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(invalidBudgetMessage)));
      }
      return;
    }
    if (!visibleFieldsValid) return;
    Navigator.pop(
      context,
      FoodPreferences(
        diet: diet,
        exclusions: {...exclusions},
        servings: servings,
        days: days,
        selectedDays: widget.week == null ? null : {...selectedDays},
        supermarkets: {...supermarkets},
        offerPlanning: offerPlanning,
        minutes: minutes,
        budget: amount,
      ),
    );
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

  double? parseBudget(String value) {
    final amount = double.tryParse(value.trim().replaceAll(',', '.'));
    if (amount == null || !amount.isFinite || amount < 5 || amount > 10000) {
      return null;
    }
    return amount;
  }

  TextStyle dayLabelStyle(bool selected) {
    final theme = Theme.of(context);
    return (theme.chipTheme.labelStyle ?? const TextStyle()).copyWith(
      color: selected
          ? theme.colorScheme.onPrimary
          : theme.colorScheme.onSurface,
    );
  }

  List<Widget> advancedPreferences() => [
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
    section('Wie isst du?', 'Was kommt bei dir auf den Teller?', [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final value in ['Ohne Einschränkung', ...planningDiets])
            ChoiceChip(
              label: Text(value == 'Ohne Einschränkung' ? 'Alles' : value),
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
      initiallyExpanded: true,
      title: const Text('Kochzeit & Budget'),
      subtitle: const Text('Optional'),
      tilePadding: const EdgeInsets.symmetric(horizontal: 20),
      children: [
        section('Zeit zum Kochen', 'Wie lange darf ein Gericht dauern?', [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final count in {
                ...[15, 30, 45, 60, 0],
                minutes,
              })
                ChoiceChip(
                  label: Text(count == 0 ? 'Flexibel' : '$count Min.'),
                  selected: minutes == count,
                  onSelected: (_) => setState(() => minutes = count),
                ),
            ],
          ),
        ]),
        section(
          'Dein Wochenbudget',
          'Dein Ziel für die geplanten Abendessen.',
          [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Budget festlegen'),
              value: limitBudget,
              onChanged: (value) => setState(() => limitBudget = value),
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
                validator: (value) => parseBudget(value ?? '') == null
                    ? invalidBudgetMessage
                    : null,
              ),
            const SizedBox(height: 10),
            const Text(
              'Das Budget ist ein Planungsziel. Produktkosten werden nur mit verfügbaren Preisen berechnet.',
            ),
          ],
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (widget.creatingPlan) return onboardingView();
    return preferencesView();
  }

  Widget preferencesView() => Scaffold(
    appBar: AppBar(title: const Text('Essenspräferenzen')),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton.icon(
          icon: const Icon(Icons.check),
          label: const Text('Präferenzen übernehmen'),
          onPressed: acceptPreferences,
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
              section(
                'Deine Supermärkte',
                'Wo kaufst du normalerweise Lebensmittel ein?',
                [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final market in planningSupermarkets)
                        FilterChip(
                          avatar: market == 'REWE'
                              ? Image.asset(
                                  'assets/images/rewe_logo.png',
                                  excludeFromSemantics: true,
                                )
                              : null,
                          label: Text(
                            market == 'REWE'
                                ? market
                                : '$market · Bald verfügbar',
                          ),
                          selected:
                              market == 'REWE' && supermarkets.contains(market),
                          onSelected: market == 'REWE' ? selectRewe : null,
                        ),
                    ],
                  ),
                  if (supermarkets.contains('REWE')) reweBranchPicker(),
                ],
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
                              selectedColor: Theme.of(context)
                                  .colorScheme
                                  .primary,
                              labelStyle: dayLabelStyle(
                                selectedDays.contains(day),
                              ),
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
                            selectedColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            labelStyle: dayLabelStyle(days == count),
                            selected: days == count,
                            onSelected: (_) => setState(() => days = count),
                          ),
                      ],
                    ),
                ],
              ),
              ...advancedPreferences(),
            ],
          ),
        ),
      ),
    ),
  );
}
