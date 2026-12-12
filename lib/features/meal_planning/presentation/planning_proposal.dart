part of 'planning_page.dart';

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
                  'Das Planbudget wird anhand deiner Kostenschätzungen pro Portion bewertet. Du kannst diese bei den Rezeptdetails eintragen. Fehlende Angaben bleiben neutral; Kostenklassen sind keine Preiszusagen.',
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
      tab == AppSection.plan && surveyStep == 0 && draft != null;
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
    final replacing = swappingDay != null && draft != null;
    final adding = replacing && !draft!.containsKey(swappingDay);
    final confirmed = draft == null && plan.isNotEmpty;
    if (confirmed) return const SizedBox.shrink();
    final label = adding
        ? 'Gericht hinzufügen'
        : replacing
        ? 'Dieses Gericht übernehmen'
        : 'Wochenplan übernehmen';
    final hint = adding
        ? 'Das Gericht wird deinem Entwurf hinzugefügt.'
        : replacing
        ? 'Heute keine Lust ≠ grundsätzlich nicht mögen.'
        : 'Alle angezeigten Gerichte werden übernommen. Freie Tage bleiben frei.';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed:
                      saving ||
                          loading ||
                          loadError != null ||
                          (replacing && selectedReplacement == null)
                      ? null
                      : () {
                          if (replacing) {
                            applyReplacement();
                          } else {
                            confirmProposal();
                          }
                        },
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: Text(label, textAlign: TextAlign.center),
                ),
              ),
              if (!confirmed) ...[
                gap(8),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: muted.copyWith(fontSize: 12),
                ),
              ],
            ],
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
    return [
      proposalBack('Präferenzen ändern', adjustProposalPreferences),
      if (editingPlan)
        proposalBack(
          'Bearbeiten abbrechen',
          () => updatePlanning(() {
            draft = null;
            swappingDay = null;
          }),
        ),
      gap(8),
      title(editingPlan ? 'Deinen Plan bearbeiten' : 'Dein Wochenvorschlag'),
      gap(6),
      Text(
        '${displayDate(week)} – ${displayDate(week.add(const Duration(days: 6)))}',
        style: muted,
      ),
      if (!editingPlan) ...[
        gap(4),
        Text(
          '$plannedCount von ${days.length} Abenden geplant',
          key: const ValueKey('proposal-coverage'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
      gap(12),
      surveyCard(
        '$servings Personen · ${diet == 'Ohne Einschränkung' ? 'Alles' : diet} · ${maxMinutes == 0 ? 'flexible Kochzeit' : 'bis $maxMinutes Min.'}',
        exclusions.isEmpty
            ? 'Tausche einzelne Gerichte oder übernimm deinen Vorschlag direkt.'
            : '${exclusions.join(', ')} ausgeschlossen. Nur Rezepte mit passenden geprüften Angaben.',
        color: AppColors.softGreen,
      ),
      gap(14),
      for (final day in days) ...[
        KeyedSubtree(
          key: ValueKey('proposal-day-$day'),
          child: proposalDay(day),
        ),
        gap(12),
      ],
      if (incomplete) ...[incompleteProposalRecovery(), gap(12)],
      if (!editingPlan && planningOfferOptions.enabled) rewePlanningSummary(),
      ExpansionTile(
        title: const Text('Weitere Einstellungen'),
        tilePadding: EdgeInsets.zero,
        children: [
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
          TextButton(
            onPressed: () {
              plannerSeed++;
              createProposal(allowRepeats: allowPlanRepeats);
            },
            child: const Text('Neue Kombination · passende Tage behalten'),
          ),
          Text(
            'Mit „Beibehalten“ bleibt ein Gericht bei einer neuen Kombination erhalten.',
            style: muted,
          ),
        ],
      ),
    ];
  }

  Widget proposalDay(int day) {
    final meal = draft![day];
    final accepted = acceptedDays.contains(day);
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_PlanningPageState.days[day]} · ${displayDate(week.add(Duration(days: day)))}',
                  style: muted,
                ),
              ),
              if (accepted)
                const Tooltip(
                  message: 'Bei neuer Kombination beibehalten',
                  child: Icon(Icons.push_pin_outlined, size: 18),
                ),
              IconButton(
                key: ValueKey('proposal-options-$day'),
                tooltip: 'Weitere Optionen für ${_PlanningPageState.days[day]}',
                onPressed: () => updatePlanning(() {
                  if (!proposalExpandedDays.add(day)) {
                    proposalExpandedDays.remove(day);
                  }
                }),
                icon: Icon(
                  proposalExpandedDays.contains(day)
                      ? Icons.expand_less
                      : Icons.more_horiz,
                ),
              ),
            ],
          ),
          gap(4),
          if (meal != null)
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: recipePhoto(meal.recipe, height: 64),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meal.recipe.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      gap(4),
                      Text(
                        mealDescription(meal.recipe, meal.servings),
                        style: muted,
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            Text(
              'Tag bleibt frei',
              style: Theme.of(context).textTheme.titleMedium,
            ),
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
          OutlinedButton.icon(
            key: ValueKey('proposal-choose-$day'),
            onPressed: saving ? null : () => swapProposal(day),
            icon: Icon(meal == null ? Icons.add : Icons.swap_horiz, size: 18),
            label: Text(meal == null ? 'Gericht hinzufügen' : 'Tauschen'),
          ),
          if (proposalExpandedDays.contains(day)) ...[
            gap(10),
            if (meal?.preparedMealId == null)
              SwitchListTile(
                key: ValueKey('leftovers-$day'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Für 2 kochen, einen Tag länger essen'),
                subtitle: const Text(
                  'Portionen werden verdoppelt, damit am nächsten Tag Reste bleiben.',
                ),
                value: meal?.eatLeftoversNextDay ?? false,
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
      padding: const EdgeInsets.all(16),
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
      servings: draft?[target]?.servings ?? servings,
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
      selectedReplacement = null;
      replacementReason = 'Diese Woche nicht';
    });
    final alternatives = replacementRecipes;
    if (alternatives.isNotEmpty) {
      updatePlanning(() => selectedReplacement = alternatives.first);
    }
  }

  List<Widget> replacementView() {
    final day = swappingDay!;
    final current = draft![day];
    final alternatives = replacementRecipes;
    final paused = alternatives.isEmpty && !allowPlanRepeats
        ? replacementRecipesFor(allowRepeats: true)
        : <Recipe>[];
    return [
      proposalBack(
        'Zurück zum Wochenvorschlag',
        () => updatePlanning(() {
          swappingDay = null;
          selectedReplacement = null;
        }),
      ),
      gap(14),
      title(
        current == null ? 'Gericht auswählen' : 'Heute lieber etwas anderes.',
      ),
      gap(8),
      Text(
        '${_PlanningPageState.days[day]}, ${displayDate(week.add(Duration(days: day)))} · ${current?.servings ?? servings} Personen',
        style: muted,
      ),
      gap(14),
      if (current != null) ...[
        surveyCard(
          'BISHER VORGESCHLAGEN',
          '${current.recipe.name} · ${current.recipe.minutes} Min.',
        ),
        gap(14),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Was passt gerade nicht?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              gap(8),
              DropdownButtonFormField<String>(
                borderRadius: BorderRadius.circular(18),
                initialValue: replacementReason,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Austauschgrund'),
                items: [
                  for (final reason in [
                    'Diese Woche nicht',
                    'Zu aufwendig',
                    'Mag ich nicht',
                  ])
                    DropdownMenuItem(value: reason, child: Text(reason)),
                ],
                onChanged: (v) => updatePlanning(() => replacementReason = v!),
              ),
              gap(8),
              Text(
                '„Diese Woche nicht“ gilt nur für diesen Entwurf. „Zu aufwendig“ beeinflusst nur die Aufwandspassung. „Mag ich nicht“ wertet das Rezept ab. Erst beim Übernehmen speichern wir den Grund.',
                style: muted,
              ),
              TextButton(
                onPressed: () => excludeCurrentProposal(current.recipe),
                child: const Text('Nicht mehr vorschlagen →'),
              ),
            ],
          ),
          padding: const EdgeInsets.all(16),
        ),
        gap(18),
      ],
      section(current == null ? 'Passende Gerichte' : 'Passende Alternativen'),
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
                    selectedReplacement = paused.first;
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
                  final updated = replacementRecipes;
                  updatePlanning(
                    () => selectedReplacement = updated.isEmpty
                        ? null
                        : updated.first,
                  );
                },
          child: const Text('Kochzeit und Vorgaben ändern'),
        ),
      ],
      for (final recipe in alternatives) ...[
        surveyChoice(
          recipe.name,
          selectedReplacement?.id == recipe.id,
          () => updatePlanning(() => selectedReplacement = recipe),
          subtitle:
              '${mealDescription(recipe, current?.servings ?? servings)}\n${recipeOrigin(recipe)}',
        ),
        gap(14),
      ],
    ];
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
    if (excluded != true || !mounted || swappingDay == null || draft == null) {
      return;
    }
    updatePlanning(() {
      hiddenRecipes.add(recipe.id);
      draft!.remove(swappingDay!);
      acceptedDays.remove(swappingDay!);
      changedProposalDays.add(swappingDay!);
    });
    savePreferences();
  }

  void applyReplacement() {
    if (draft == null || swappingDay == null || selectedReplacement == null) {
      return;
    }
    if (!replacementRecipes.any((r) => r.id == selectedReplacement!.id)) return;
    final day = swappingDay!;
    final previous = draft![day]?.recipe;
    if (previous != null) {
      deferredRecipes.add(previous.id);
      if (replacementReason == 'Zu aufwendig') {
        effortFeedback[previous.id] = (effortFeedback[previous.id] ?? 0) + 1;
      }
      if (replacementReason == 'Mag ich nicht') {
        dislikeFeedback[previous.id] = (dislikeFeedback[previous.id] ?? 0) + 1;
      }
    }
    selfChosenRecipes.add(selectedReplacement!.id);
    updatePlanning(() {
      draft![day] = PlannedMeal(
        selectedReplacement!,
        draft![day]?.servings ?? servings,
      );
      changedProposalDays.add(day);
      acceptedDays.add(day);
      swappingDay = null;
      selectedReplacement = null;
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
    final history = plannerHistory;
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
      selectedReplacement = null;
      proposalConfirmed = true;
    });
    savePreferences();
  }
}
