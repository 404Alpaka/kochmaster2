part of 'planning_page.dart';

enum _SuggestionChoice { week, less, never }

extension _PlanningProposal on _PlanningPageState {
  Future<void> reusePreviousWeek() async {
    if (loading || saving || readOnlyPlanning || draft != null) return;
    final target = dateKey(week);
    final scope = activeHouseholdId;
    final previous = DateTime(week.year, week.month, week.day - 7);
    updatePlanning(() => loading = true);
    WeeklyPlan? source;
    try {
      source = weekRepository != null
          ? await weekRepository!.load(previous, recipes)
          : localWeekCache[dateKey(previous)];
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Die Vorwoche konnte nicht geladen werden. Bitte erneut versuchen.',
            ),
          ),
        );
      }
      return;
    } finally {
      if (mounted) updatePlanning(() => loading = false);
    }
    if (!mounted || dateKey(week) != target || activeHouseholdId != scope) {
      return;
    }
    final meals = <int, PlannedMeal>{
      for (final entry
          in source?.meals.entries ?? <MapEntry<int, PlannedMeal>>[])
        if (entry.value.preparedMealId == null)
          entry.key: PlannedMeal(entry.value.recipe, entry.value.servings),
    };
    if (meals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'In der Vorwoche sind keine erneut planbaren Gerichte gespeichert. Restportionen werden nicht kopiert.',
          ),
        ),
      );
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vorwoche erneut planen?'),
        content: Text(
          '${meals.length} Gerichte mit ihren Portionen werden als Entwurf für ${displayDate(week)} übernommen. Beim Bestätigen ersetzt der Entwurf den bisherigen Plan. Einkaufsstatus, Kochstatus und reservierte Restportionen werden nicht kopiert. Wiederholungen sind für diesen Entwurf ausdrücklich erlaubt; deine festen Regeln werden beim Bestätigen geprüft.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Entwurf erstellen'),
          ),
        ],
      ),
    );
    if (accepted != true ||
        !mounted ||
        dateKey(week) != target ||
        activeHouseholdId != scope ||
        readOnlyPlanning) {
      return;
    }
    updatePlanning(() {
      draft = meals;
      editingPlan = true;
      proposalConfirmed = false;
      allowPlanRepeats = true;
      plannerResult = null;
      acceptedDays.clear();
      changedProposalDays
        ..clear()
        ..addAll(meals.keys);
    });
  }

  Future<bool> editPlannerResources() async {
    var useStock = usePlanningStock;
    String? costClass =
        const {'low', 'medium', 'high'}.contains(budgetCostClass)
        ? budgetCostClass
        : null;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Vorräte & Budgetpassung'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vorhandene Vorräte bevorzugen'),
                  subtitle: const Text(
                    'Nur zugeordnete Zutaten mit vergleichbaren Mengen. Bestände werden beim Vorschlag nicht verändert.',
                  ),
                  value: useStock,
                  onChanged: (v) => setDialog(() => useStock = v),
                ),
                gap(12),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: costClass,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Gewünschte Kostenklasse',
                  ),
                  items: const [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text('Keine Vorgabe'),
                    ),
                    DropdownMenuItem(value: 'low', child: Text('Günstig')),
                    DropdownMenuItem(value: 'medium', child: Text('Mittel')),
                    DropdownMenuItem(value: 'high', child: Text('Flexibel')),
                  ],
                  onChanged: (v) => setDialog(() => costClass = v),
                ),
                gap(12),
                const Text(
                  'Für dein Planbudget zählen deine Schätzungen pro Portion und verfügbare Bonpreise. Bei aktiver REWE-Katalogplanung haben Katalogpreise Vorrang. Unbekannte Preise bleiben offen.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
    if (result != true || !mounted || readOnlyPlanning) return false;
    updatePlanning(() {
      usePlanningStock = useStock;
      budgetCostClass = costClass;
    });
    savePreferences();
    return true;
  }

  Future<void> editRecipeCost(Recipe recipe) async {
    if (readOnlyPlanning) return;
    var value =
        recipeCostEstimates[recipe.id]
            ?.toStringAsFixed(2)
            .replaceAll('.', ',') ??
        '';
    final form = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eigene Kostenschätzung'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Geschätzte Rezeptkosten pro Portion in Euro. Keine Live-Preise; Packungsgrößen und vorhandene Vorräte werden nicht vom Betrag abgezogen. Im gemeinsamen Haushalt wird die Schätzung geteilt.',
              ),
              gap(12),
              TextFormField(
                initialValue: value,
                decoration: const InputDecoration(
                  labelText: 'Euro pro Portion · leer = unbekannt',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (v) => value = v,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final n = double.tryParse(v.trim().replaceAll(',', '.'));
                  return n != null && n.isFinite && n >= 0
                      ? null
                      : 'Bitte einen gültigen Betrag eingeben.';
                },
              ),
            ],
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
    if (accepted != true || !mounted || readOnlyPlanning) return;
    updatePlanning(() {
      if (value.trim().isEmpty) {
        recipeCostEstimates.remove(recipe.id);
      } else {
        recipeCostEstimates[recipe.id] = double.parse(
          value.trim().replaceAll(',', '.'),
        );
      }
    });
    savePreferences();
  }

  bool get showProposalAction =>
      tab == AppSection.plan &&
      surveyStep == 0 &&
      draft != null &&
      swappingDay == null;
  String recipeOrigin(Recipe recipe) => favoriteRecipes.contains(recipe.id)
      ? 'Favorit · magst du besonders'
      : rememberedRecipes.contains(recipe.id)
      ? 'Gemerkt · wolltest du mal kochen'
      : recipeWasCooked(recipe.id) ||
            cookingHistory.any((h) => h['recipeId'] == recipe.id)
      ? 'Schon als gekocht erfasst'
      : 'Neu für dich · bringt Abwechslung';

  String mealDescription(Recipe recipe, int portions) {
    final dietLabel = recipe.verifiedDiets?.contains('Vegan') == true
        ? 'vegan'
        : recipe.verifiedDiets?.contains('Vegetarisch') == true
        ? 'vegetarisch'
        : null;
    return '${recipe.minutes} Min. · $portions ${portions == 1 ? 'Person' : 'Personen'}${dietLabel == null ? '' : ' · $dietLabel'}';
  }

  Widget proposalBack(String label, VoidCallback action) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: saving ? null : action,
      icon: const Icon(Icons.arrow_back, size: 18),
      label: Text(label),
    ),
  );

  Widget proposalActionBar() {
    const label = 'Wochenplan übernehmen';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
              onPressed: saving || loading || loadError != null
                  ? null
                  : confirmProposal,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: Text(label, textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> adjustProposalPreferences() async {
    final target = dateKey(week);
    final scope = activeHouseholdId;
    if (await editFoodPreferences() &&
        mounted &&
        !readOnlyPlanning &&
        dateKey(week) == target &&
        activeHouseholdId == scope &&
        !editingPlan) {
      await createProposal(allowRepeats: allowPlanRepeats);
    }
  }

  Widget incompleteProposalRecovery() {
    final paused = allowPlanRepeats
        ? 0
        : plannerResult?.repeatBlockedRecipes ?? 0;
    return KeyedSubtree(
      key: ValueKey(
        paused > 0 ? 'proposal-repeat-recovery' : 'proposal-empty-recovery',
      ),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                paused > 0
                    ? 'Die 30-Tage-Pause begrenzt deine Auswahl'
                    : 'Für einige Tage fehlen passende Rezepte',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              gap(8),
              Text(
                paused > 0
                    ? '$paused passende ${paused == 1 ? 'Gericht wurde' : 'Gerichte wurden'} in den letzten oder kommenden 30 Tagen bereits eingeplant oder gekocht. Du kannst Wiederholungen für diesen Entwurf erlauben. Deine Allergien, Ausschlüsse und Kochzeiten gelten weiterhin.'
                    : 'Mit deinen aktuellen Vorgaben und den bereits verwendeten Gerichten reicht die Auswahl nicht für alle Tage. Prüfe deine Kochzeit und Vorgaben oder wähle für einen freien Tag selbst ein Gericht.',
                style: muted,
              ),
              if (paused > 0) ...[
                gap(12),
                FilledButton(
                  key: const ValueKey('proposal-allow-repeats'),
                  onPressed: saving || loading
                      ? null
                      : () => createProposal(allowRepeats: true),
                  child: const Text(
                    '30-Tage-Pause nur für diesen Plan aufheben',
                  ),
                ),
              ],
              TextButton(
                key: const ValueKey('proposal-adjust-preferences'),
                onPressed: saving || loading ? null : adjustProposalPreferences,
                child: const Text('Kochzeit und Vorgaben ändern'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> proposalView() {
    final days = editingPlan ? List.generate(7, (i) => i) : planningDayIndices;
    final plannedCount = days.where(draft!.containsKey).length;
    final incomplete = !editingPlan && plannedCount < days.length;
    final pricing = planningOffers;
    final cart = proposalCart(pricing);
    final stock = <int, Set<String>>{};
    final resources = planningResources;
    final meals = draft!;
    resources.pantryScores(
      {
        for (final e in meals.entries)
          if (e.value.preparedMealId == null) e.key: e.value.recipe,
      },
      {
        for (final e in meals.entries)
          e.key: (week.add(Duration(days: e.key)), e.value.servings),
      },
      onStockUsed: (day, id) =>
          stock.putIfAbsent(day, () => <String>{}).add(id),
    );
    final stockCount = stock.values.expand((ids) => ids).toSet().length;
    final offers = pricing?.available == true && pricing?.usesCatalog == false
        ? cart?.lines ?? const <PlanningOfferLine>[]
        : const <PlanningOfferLine>[];
    final offerCount = offers.map((l) => l.offer.id).toSet().length;
    final costs = meals.values
        .map((m) => resources.estimatedCost(m.recipe, m.servings))
        .whereType<double>()
        .toList();
    String? cost;
    if (pricing?.available == true && cart != null && cart.lines.isNotEmpty) {
      cost =
          '${cart.completePricing ? 'Warenwert' : 'Teilsumme'} ${cart.estimated ? 'ca. ' : ''}${offerMoney(cart.totalCents)}';
    } else if (costs.isNotEmpty && costs.length == meals.length) {
      cost = 'ca. ${euro(costs.reduce((a, b) => a + b))}';
    }
    final average = meals.isEmpty
        ? null
        : (meals.values.fold<int>(0, (n, m) => n + m.recipe.minutes) /
                  meals.length)
              .round();
    final portions = meals.values
        .map((m) => m.eatLeftoversNextDay ? m.servings ~/ 2 : m.servings)
        .toSet();
    final count = portions.firstOrNull ?? servings;
    return [
      if (editingPlan)
        proposalBack(
          'Bearbeiten abbrechen',
          () => updatePlanning(() {
            draft = null;
            swappingDay = null;
          }),
        ),
      Row(
        children: [
          Expanded(
            child: Text(
              editingPlan ? 'Deinen Plan bearbeiten' : 'Dein Wochenvorschlag',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontSize: 28, height: 1.12, letterSpacing: -.7),
            ),
          ),
          IconButton.outlined(
            tooltip: 'Präferenzen ändern',
            onPressed: saving || loading ? null : adjustProposalPreferences,
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      gap(4),
      weekPicker(compact: true, borderless: true),
      gap(12),
      proposalStats(
        plannedCount,
        days.length,
        [
          (
            Icons.people_outline,
            portions.length > 1
                ? 'Variable Portionen'
                : '$count ${count == 1 ? 'Person' : 'Personen'}',
          ),
          if (average != null) (Icons.schedule_rounded, 'Ø $average Min.'),
          if (cost != null) (Icons.payments_outlined, cost),
        ],
        stockCount,
        offerCount,
      ),
      gap(16),
      Row(
        children: [
          Expanded(
            child: Text(
              'Deine Gerichte',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          TextButton.icon(
            onPressed: saving || loading || readOnlyPlanning
                ? null
                : () {
                    plannerSeed++;
                    createProposal(allowRepeats: allowPlanRepeats);
                  },
            icon: const Icon(Icons.refresh_rounded, size: 19),
            label: const Text('Neu planen'),
          ),
        ],
      ),
      gap(6),
      for (final day in days) ...[
        KeyedSubtree(
          key: ValueKey('proposal-day-$day'),
          child: mealDropZone(
            day,
            proposalDay(
              day,
              stock.containsKey(day),
              offers.any((l) => l.mealDays.contains(day)),
            ),
          ),
        ),
        gap(12),
      ],
      if (incomplete) ...[incompleteProposalRecovery(), gap(12)],
      if (!editingPlan && planningOfferOptions.enabled)
        rewePlanningSummary(pricing, cart),
      ExpansionTile(
        title: const Text('Weitere Einstellungen'),
        tilePadding: EdgeInsets.zero,
        children: [
          ListTile(
            title: Text(
              '${diet == 'Ohne Einschränkung' ? 'Alle Ernährungsweisen' : diet} · ${maxMinutes == 0 ? 'Flexible Kochzeit' : 'Bis $maxMinutes Min.'}',
            ),
            subtitle: exclusions.isEmpty
                ? null
                : Text('Ausgeschlossen: ${exclusions.join(', ')}'),
          ),
          for (final warning in plannerResult?.warnings ?? <String>[]) ...[
            surveyCard('Hinweis zur Auswahl', warning, color: AppColors.cream),
            gap(10),
          ],
          ListTile(
            title: const Text('Warum diese Gerichte?'),
            subtitle: Text(
              plannerResult == null
                  ? 'Deine eigene Auswahl. Geänderte Tage werden beim Übernehmen gegen deine aktuellen festen Regeln geprüft.'
                  : 'Deine Ausschlüsse und Kochzeit gelten zuerst. Danach zählen Geschmack, Abwechslung und passende Vorräte. Fehlende Preise bleiben unbekannt.',
            ),
          ),
          if (activeHousehold != null)
            TextButton(
              onPressed: () async {
                await editPlanningDiners();
                if (mounted && !readOnlyPlanning) {
                  createProposal(allowRepeats: allowPlanRepeats);
                }
              },
              child: const Text('Mitessende & feste Regeln'),
            ),
          TextButton(
            onPressed: readOnlyPlanning
                ? null
                : () async {
                    if (await editPlannerResources() && mounted) {
                      createProposal(allowRepeats: allowPlanRepeats);
                    }
                  },
            child: const Text('Vorräte & Budgetpassung'),
          ),
          Text(
            'Mit „Beibehalten“ bleibt ein Gericht bei einer neuen Kombination erhalten.',
            style: muted,
          ),
        ],
      ),
    ];
  }

  Widget proposalStats(
    int planned,
    int total,
    List<(IconData, String)> stats,
    int stock,
    int offers,
  ) {
    final theme = Theme.of(context);
    final green = theme.colorScheme.primary;
    Widget fact(IconData icon, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: green),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: theme.textTheme.labelLarge)),
      ],
    );
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [for (final stat in stats) fact(stat.$1, stat.$2)],
          ),
          gap(10),
          LinearProgressIndicator(
            value: total == 0 ? 0 : planned / total,
            minHeight: 4,
            borderRadius: BorderRadius.circular(4),
          ),
          gap(7),
          Text(
            '$planned von $total Abenden geplant',
            key: const ValueKey('proposal-coverage'),
            style: muted,
          ),
          if (stock > 0 || offers > 0) ...[
            gap(10),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                if (stock > 0)
                  fact(
                    Icons.kitchen_outlined,
                    '$stock ${stock == 1 ? 'Zutat' : 'Zutaten'} aus dem Vorrat',
                  ),
                if (offers > 0)
                  fact(
                    Icons.local_offer_outlined,
                    '$offers ${offers == 1 ? 'Angebot' : 'Angebote'} berücksichtigt',
                  ),
              ],
            ),
          ],
        ],
      ),
      color: green.withValues(alpha: .085),
      padding: const EdgeInsets.all(16),
    );
  }

  Widget proposalDay(int day, bool stock, bool offer) {
    final meal = draft![day];
    final accepted = meal != null && acceptedDays.contains(day);
    final expanded = proposalExpandedDays.contains(day);
    final theme = Theme.of(context);
    final green = theme.colorScheme.primary;
    final date = week.add(Duration(days: day));
    final weekday = _PlanningPageState.days[day];
    final small = MediaQuery.sizeOf(context).width < 370;
    final size = small ? 72.0 : 94.0;
    void preview() {
      if (meal == null) return;
      final match = const PantryRecipeMatcher()
          .match(
            recipes: [meal.recipe],
            pantry: pantry,
            portions: meal.servings,
            today: date,
          )
          .first;
      previewSwap(day, match, viewOnly: true);
    }

    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (meal != null) ...[
                Semantics(
                  button: true,
                  label: 'Vorschau für ${meal.recipe.name}',
                  child: GestureDetector(
                    onTap: preview,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: SizedBox(
                        width: size,
                        child: recipePhoto(meal.recipe, height: size),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: small ? 10 : 14),
              ],
              Expanded(
                child: GestureDetector(
                  onTap: meal == null ? null : preview,
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$weekday, ${compactWeekDate(date)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      gap(4),
                      Text(
                        meal?.recipe.name ?? 'Tag bleibt frei',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      if (meal != null) ...[
                        gap(6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text('${meal.recipe.minutes} Min.', style: muted),
                            Text('${meal.servings} Port.', style: muted),
                            if (accepted)
                              Tooltip(
                                message: 'Bei neuer Kombination beibehalten',
                                child: Icon(
                                  Icons.push_pin_rounded,
                                  size: 16,
                                  color: green,
                                ),
                              ),
                          ],
                        ),
                        if (stock || offer) ...[
                          gap(4),
                          Text(
                            [
                              if (stock) 'Aus dem Vorrat',
                              if (offer) 'Im Angebot',
                            ].join(' · '),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: green,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: ValueKey('proposal-options-$day'),
                    tooltip: 'Weitere Optionen für $weekday',
                    onPressed: () => updatePlanning(() {
                      if (!proposalExpandedDays.add(day))
                        proposalExpandedDays.remove(day);
                    }),
                    icon: Icon(expanded ? Icons.expand_less : Icons.more_horiz),
                  ),
                  IconButton.filledTonal(
                    key: ValueKey('proposal-choose-$day'),
                    tooltip: meal == null ? 'Gericht hinzufügen' : 'Tauschen',
                    style: IconButton.styleFrom(
                      backgroundColor: green.withValues(alpha: .09),
                      foregroundColor: green,
                    ),
                    onPressed: saving || loading
                        ? null
                        : () => swapProposal(day),
                    icon: Icon(
                      meal == null ? Icons.add : Icons.swap_horiz_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (expanded) ...[
            const Divider(height: 24),
            if (meal != null && meal.preparedMealId == null) ...[
              Row(
                children: [
                  const Expanded(child: Text('Portionen')),
                  for (final delta in [-1, 1]) ...[
                    if (delta == 1) Text('${meal.servings}'),
                    IconButton(
                      tooltip: delta < 0
                          ? 'Weniger Portionen'
                          : 'Mehr Portionen',
                      onPressed:
                          saving ||
                              loading ||
                              meal.eatLeftoversNextDay ||
                              meal.servings + delta < 1 ||
                              meal.servings + delta > 99
                          ? null
                          : () => updatePlanning(() {
                              draft![day] = meal.withServings(
                                meal.servings + delta,
                              );
                              changedProposalDays.add(day);
                            }),
                      icon: Icon(delta < 0 ? Icons.remove : Icons.add),
                    ),
                  ],
                ],
              ),
            ],
            if (planningDiners.isNotEmpty) ...[
              gap(8),
              Text(
                'Mitessend: ${planningDiners.where((d) => dinerIdsOnDay(day)?.contains(d.id) ?? d.participates).map((d) => d.name).join(', ')}',
                style: muted,
              ),
              TextButton(
                onPressed: saving
                    ? null
                    : () async {
                        await editHouseholdMealSettings();
                        if (mounted && !readOnlyPlanning) {
                          createProposal(allowRepeats: allowPlanRepeats);
                        }
                      },
                child: const Text('Mitessende ändern'),
              ),
            ],
            if (meal != null)
              for (final v in meal.recipe.householdVariants) ...[
                gap(6),
                Text(
                  '${householdVariantPortions(meal.recipe, v, meal.servings)} Portionen · ${v.dinerNames.join(', ')}: ${v.recipe.name}',
                  style: muted,
                ),
                if (v.note.isNotEmpty) Text(v.note, style: muted),
              ],
            gap(12),
            if (meal != null) rewePlanningReason(day, meal),
            if (meal != null && meal.preparedMealId == null)
              SwitchListTile(
                key: ValueKey('leftovers-$day'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Für morgen mitkochen'),
                subtitle: const Text(
                  'Portionen werden verdoppelt, damit am nächsten Tag Reste bleiben.',
                ),
                value: meal.eatLeftoversNextDay,
                onChanged: saving
                    ? null
                    : (value) => toggleLeftoversNextDay(day, value),
              ),
            gap(10),
            DropdownButtonFormField<int>(
              borderRadius: BorderRadius.circular(18),
              initialValue:
                  dayTimeLimits[dateKey(week.add(Duration(days: day)))] ??
                  maxMinutes,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Kochzeit für diesen Tag',
              ),
              items: [
                for (final limit in (<int>{
                  maxMinutes,
                  0,
                  15,
                  30,
                  45,
                  60,
                }.toList()..sort()))
                  DropdownMenuItem(
                    value: limit,
                    child: Text(limit == 0 ? 'Flexibel' : 'Bis $limit Min.'),
                  ),
              ],
              onChanged: (value) {
                updatePlanning(
                  () => dayTimeLimits[dateKey(week.add(Duration(days: day)))] =
                      value!,
                );
                savePreferences();
              },
            ),
            if (meal != null) ...[
              gap(10),
              Row(
                children: [
                  Expanded(
                    child: dayAction(
                      'Beibehalten',
                      accepted,
                      () => updatePlanning(() {
                        if (!acceptedDays.add(day)) acceptedDays.remove(day);
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: KeyedSubtree(
                      key: ValueKey('proposal-free-$day'),
                      child: dayAction(
                        'Tag freilassen',
                        false,
                        () => updatePlanning(() {
                          draft!.remove(day);
                          acceptedDays.remove(day);
                          changedProposalDays.add(day);
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
    );
  }

  Widget dayAction(String label, bool selected, VoidCallback action) =>
      TextButton(
        onPressed: saving ? null : action,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 64),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          backgroundColor: selected ? AppColors.sage : AppColors.softGreen,
          foregroundColor: selected ? Colors.white : AppColors.lightText,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13),
        ),
      );

  int replacementPortions(int day) =>
      draft?[day]?.servings ?? dinerPortionsOnDay(day).clamp(1, 99);

  List<Recipe> get replacementRecipes =>
      replacementRecipesFor(allowRepeats: allowPlanRepeats);

  List<Recipe> replacementRecipesFor({required bool allowRepeats}) {
    if (draft == null) return [];
    final used = draft!.values.expand((m) => m.recipe.originIds).toSet();
    final pool = <String, Recipe>{
      for (final r in recipes) r.id: r,
      // Keep demo recipes available for the demo flow without adding them to the live catalogue.
      if (draft!.values.any((m) => m.recipe.id.startsWith('budget-demo-')))
        for (final r in budgetDemoRecipes) r.id: r,
    };
    final profile = plannerProfile;
    final history = plannerHistory;
    final target = swappingDay ?? startDay;
    final day = PlannerDay(
      week.add(Duration(days: target)),
      dinerIds: dinerIdsOnDay(target),
      servings: replacementPortions(target),
      maxMinutes:
          dayTimeLimits[dateKey(week.add(Duration(days: target)))] ??
          maxMinutes,
    );
    final alternatives =
        (profile.diners.isEmpty
                ? pool.values
                : householdMealOptions(
                    catalog: pool.values.toList(),
                    diners: const WeeklyPlanner().dinersForDay(day, profile),
                    mode: profile.householdMode,
                    canUse: (r) => const WeeklyPlanner().eligible(
                      r,
                      day,
                      profile,
                      history,
                      allowRepeats: allowRepeats,
                    ),
                  ))
            .where(
              (r) =>
                  r.originIds.intersection(used).isEmpty &&
                  const WeeklyPlanner().eligible(
                    r,
                    day,
                    profile,
                    history,
                    allowRepeats: allowRepeats,
                  ),
            )
            .toList();
    final scores = <String, double>{};
    for (final r in alternatives) {
      final meals = {
        for (final e in draft!.entries)
          if (e.key != target) e.key: e.value.recipe,
        target: r,
      };
      final schedule = {
        for (final e in draft!.entries)
          e.key: (week.add(Duration(days: e.key)), e.value.servings),
        target: (day.date, day.servings),
      };
      final pantryFit = profile.resources.pantryScores(meals, schedule)[target];
      scores[r.id] = const WeeklyPlanner().score(
        r,
        day,
        profile,
        pantryScore: pantryFit,
        plannedServings: planningDays * servings,
      );
    }
    alternatives.sort((a, b) {
      final score = scores[b.id]!.compareTo(scores[a.id]!);
      return score == 0 ? a.id.compareTo(b.id) : score;
    });
    return alternatives;
  }

  void swapProposal(int day) {
    if (saving || draft == null) return;
    updatePlanning(() {
      swappingDay = day;
    });
  }

  List<Widget> replacementView() {
    final day = swappingDay!;
    final current = draft![day];
    final portions = replacementPortions(day);
    final alternatives = replacementRecipes;
    final paused = alternatives.isEmpty && !allowPlanRepeats
        ? replacementRecipesFor(allowRepeats: true)
        : <Recipe>[];
    return [
      proposalBack(
        'Zurück zum Wochenvorschlag',
        () => updatePlanning(() {
          swappingDay = null;
        }),
      ),
      gap(14),
      title(current == null ? 'Gericht auswählen' : 'Gericht tauschen'),
      gap(8),
      Text(
        '${_PlanningPageState.days[day]}, ${displayDate(week.add(Duration(days: day)))} · $portions ${portions == 1 ? 'Person' : 'Personen'}',
        style: muted,
      ),
      gap(14),
      if (current != null) ...[
        panel(
          Row(
            children: [
              if (MediaQuery.sizeOf(context).width >= 350) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 64,
                    child: recipePhoto(current.recipe, height: 64),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bisher vorgeschlagen',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    gap(7),
                    Text(
                      '${current.recipe.name} · ${current.recipe.minutes} Min.',
                      style: muted,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_SuggestionChoice>(
                tooltip: 'Vorschläge für dieses Gericht anpassen',
                icon: const Icon(Icons.more_horiz_rounded),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                onSelected: (choice) =>
                    changeSuggestion(current.recipe, choice),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: _SuggestionChoice.week,
                    child: Text('Diese Woche ausblenden'),
                  ),
                  PopupMenuItem(
                    value: _SuggestionChoice.less,
                    child: Text(
                      current.recipe.originIds.every(lessOften.contains)
                          ? 'Wieder normal vorschlagen'
                          : 'Seltener vorschlagen',
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: _SuggestionChoice.never,
                    child: Text('Nie wieder vorschlagen'),
                  ),
                ],
              ),
            ],
          ),
        ),
        gap(18),
      ],

      if (alternatives.isEmpty) ...[
        surveyCard(
          paused.isNotEmpty
              ? 'Passende Gerichte sind in der 30-Tage-Pause'
              : 'Gerade keine weitere Alternative',
          paused.isNotEmpty
              ? 'Die passenden Gerichte wurden vor Kurzem oder in einer anderen Woche eingeplant. Erlaube Wiederholungen für diesen Entwurf, um sie auszuwählen. Deine Allergien, Ausschlüsse und Kochzeiten gelten weiterhin.'
              : 'Im Katalog sind keine weiteren Gerichte verfügbar, die deine Vorgaben erfüllen und noch nicht im Plan stehen. Prüfe deine Kochzeit und Vorgaben oder lass den Tag frei.',
          color: AppColors.cream,
        ),
        if (paused.isNotEmpty) ...[
          gap(12),
          FilledButton(
            key: const ValueKey('replacement-allow-repeats'),
            onPressed: saving || loading
                ? null
                : () => updatePlanning(() {
                    allowPlanRepeats = true;
                  }),
            child: const Text('30-Tage-Pause nur für diesen Plan aufheben'),
          ),
        ],
        TextButton(
          key: const ValueKey('replacement-adjust-preferences'),
          onPressed: saving || loading
              ? null
              : () async {
                  final target = dateKey(week);
                  final scope = activeHouseholdId;
                  if (!await editFoodPreferences() ||
                      !mounted ||
                      readOnlyPlanning ||
                      dateKey(week) != target ||
                      activeHouseholdId != scope ||
                      draft == null ||
                      swappingDay != day) {
                    return;
                  }
                  updatePlanning(() {});
                },
          child: const Text('Kochzeit und Vorgaben ändern'),
        ),
      ],
      if (alternatives.isNotEmpty)
        _SwapGallery(
          key: ValueKey('swap-$weeklyHiddenKey-$day'),
          recipes: alternatives,
          favorites: favoriteRecipes,
          matches: {
            for (final match in const PantryRecipeMatcher().match(
              recipes: alternatives,
              pantry: pantry,
              portions: portions,
              today: week.add(Duration(days: day)),
            ))
              match.recipe.id: match,
          },
          onPreview: (match) => previewSwap(day, match),
          onFavorite: (recipe) {
            updatePlanning(() {
              if (!favoriteRecipes.remove(recipe.id)) {
                favoriteRecipes.add(recipe.id);
                rememberedRecipes.add(recipe.id);
              }
            });
            savePreferences();
          },
        ),
    ];
  }

  void changeSuggestion(Recipe recipe, _SuggestionChoice choice) {
    final day = swappingDay;
    if (day == null || draft?[day]?.recipe.id != recipe.id) return;
    if (choice == _SuggestionChoice.never) {
      excludeCurrentProposal(recipe);
      return;
    }
    final ids = recipe.originIds;
    final restore = ids.every(lessOften.contains);
    updatePlanning(() {
      if (choice == _SuggestionChoice.week) {
        (weeklyHidden[weeklyHiddenKey] ??= <String>{}).addAll(ids);
        removeSuggestedMeal(day);
      } else if (restore) {
        lessOften.removeAll(ids);
      } else {
        lessOften.addAll(ids);
      }
    });
    savePreferences();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          choice == _SuggestionChoice.week
              ? 'Für diese Planwoche ausgeblendet.'
              : restore
              ? 'Das Gericht wird wieder normal vorgeschlagen.'
              : 'Das Gericht wird künftig seltener vorgeschlagen.',
        ),
      ),
    );
  }

  void removeSuggestedMeal(int day) {
    draft!.remove(day);
    acceptedDays.remove(day);
    changedProposalDays.add(day);
  }

  Future<void> excludeCurrentProposal(Recipe recipe) async {
    final excluded = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nicht mehr vorschlagen?'),
        content: Text(
          '„${recipe.name}“ wird aus künftigen Vorschlägen ausgeblendet. Du kannst das in deiner Rezeptsammlung rückgängig machen. Dies ist kein Allergieausschluss.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Nicht vorschlagen'),
          ),
        ],
      ),
    );
    final day = swappingDay;
    if (excluded != true ||
        !mounted ||
        day == null ||
        draft?[day]?.recipe.id != recipe.id) {
      return;
    }
    updatePlanning(() {
      hiddenRecipes.addAll(recipe.originIds);
      removeSuggestedMeal(day);
    });
    savePreferences();
  }

  Future<void> previewSwap(
    int day,
    PantryRecipeMatch match, {
    bool viewOnly = false,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final scope = weeklyHiddenKey;
    final original = draft?[day];
    final recipe = match.recipe;
    final cost = planningResources.estimatedCost(recipe, match.portions);
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: recipePhoto(recipe, height: 185),
                      ),
                      gap(14),
                      Text(
                        recipe.name,
                        style: Theme.of(sheet).textTheme.headlineSmall,
                      ),
                      gap(6),
                      Text(
                        mealDescription(recipe, match.portions),
                        style: muted,
                      ),
                      if (cost != null)
                        Text('Geschätzt ${euro(cost)} insgesamt', style: muted),
                      gap(18),
                      section('Zutaten'),
                      Text(
                        'Der Vorratscheck berücksichtigt die Haltbarkeit. Andere geplante Mahlzeiten sind noch nicht abgezogen.',
                        style: muted,
                      ),
                      gap(10),
                      for (final item in match.matches)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Icon(
                                item.state == PantryIngredientState.full
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                                color: item.state == PantryIngredientState.full
                                    ? Theme.of(sheet).colorScheme.primary
                                    : Theme.of(sheet).colorScheme.outline,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${amountLabel(item.requiredQuantity, item.unit)} ${item.ingredient.name}',
                                    ),
                                    Text(switch (item.state) {
                                      PantryIngredientState.full => 'Im Vorrat',
                                      PantryIngredientState.partial =>
                                        '${amountLabel(item.availableQuantity, item.unit)} vorhanden',
                                      PantryIngredientState.missing =>
                                        'Nicht im Vorrat',
                                    }, style: muted),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              gap(12),
              FilledButton(
                onPressed: () => Navigator.pop(sheet, true),
                child: Text(
                  viewOnly
                      ? 'Zurück zum Vorschlag'
                      : 'Für ${_PlanningPageState.days[day]} übernehmen',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (viewOnly ||
        accepted != true ||
        !mounted ||
        readOnlyPlanEdits ||
        saving ||
        loading ||
        loadError != null ||
        swappingDay != day ||
        scope != weeklyHiddenKey ||
        draft == null ||
        draft![day] != original ||
        replacementPortions(day) != match.portions)
      return;
    final selectedReplacement = replacementRecipes
        .where((r) => r.id == recipe.id)
        .firstOrNull;
    if (selectedReplacement == null) return;
    selfChosenRecipes.add(selectedReplacement.id);
    updatePlanning(() {
      draft![day] = PlannedMeal(selectedReplacement, match.portions);
      changedProposalDays.add(day);
      acceptedDays.add(day);
      swappingDay = null;
    });
    savePreferences();
  }

  Future<void> confirmProposal() async {
    if (saving || loading || loadError != null || draft == null) return;
    final next = Map<int, PlannedMeal>.from(draft!);
    final proposedDraft = draft;
    final scope = activeHouseholdId;
    final targetWeek = dateKey(week);
    if (accountConnected && !await flushAccountData()) return;
    if (!mounted) return;
    updatePlanning(() => loading = true);
    try {
      await refreshPlanningHousehold();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Die aktuellen Haushaltsregeln konnten nicht geprüft werden. Der Vorschlag wurde nicht gespeichert.',
            ),
          ),
        );
      }
      return;
    } finally {
      if (mounted) updatePlanning(() => loading = false);
    }
    if (!mounted ||
        !identical(draft, proposedDraft) ||
        activeHouseholdId != scope ||
        dateKey(week) != targetWeek) {
      return;
    }
    final profile = plannerProfile;
    final history = editingPlan
        ? planningHistoryWithoutSlots(changedProposalDays)
        : plannerHistory;
    final conflicts = <String>[];
    for (final entry in next.entries) {
      if (editingPlan && !changedProposalDays.contains(entry.key)) continue;
      final date = week.add(Duration(days: entry.key));
      final relevantHistory = history.where(
        (h) =>
            !(plan[entry.key]?.recipe.id == entry.value.recipe.id &&
                entry.value.recipe.originIds.contains(h.recipeId) &&
                calendarDay(h.date) == calendarDay(date)),
      );
      if (!const WeeklyPlanner().eligible(
        entry.value.recipe,
        PlannerDay(
          date,
          dinerIds: dinerIdsOnDay(entry.key),
          maxMinutes: dayTimeLimits[dateKey(date)] ?? maxMinutes,
          servings: entry.value.servings,
        ),
        profile,
        relevantHistory,
        allowRepeats: allowPlanRepeats,
      )) {
        conflicts.add(entry.value.recipe.name);
      }
    }
    if (conflicts.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Vorschlag bitte anpassen'),
          content: Text(
            'Diese Gerichte erfüllen die aktuellen Vorgaben nicht mehr: ${conflicts.join(', ')}. Bitte austauschen oder den jeweiligen Tag freilassen.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Zurück zum Vorschlag'),
            ),
          ],
        ),
      );
      return;
    }
    if (!await saveMeals(next) || !mounted) return;
    updatePlanning(() {
      draft = null;
      swappingDay = null;
      proposalConfirmed = true;
    });
    savePreferences();
  }
}
