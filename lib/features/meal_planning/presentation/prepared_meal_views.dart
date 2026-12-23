part of 'planning_page.dart';

extension _PreparedMealViews on _PlanningPageState {
  PreparedMeal? findPreparedMeal(String id) => pantryState.findPrepared(id);
  int preparedReserved(PreparedMeal meal, {String? exceptDate}) =>
      meal.reserved(exceptDate: exceptDate);
  int preparedAvailable(PreparedMeal meal, {String? exceptDate}) =>
      meal.available(exceptDate: exceptDate);
  PreparedMeal? get selectedPreparedMeal =>
      selectedPreparedId == null ? null : findPreparedMeal(selectedPreparedId!);
  String preparedDateLabel(String? value) {
    final date = DateTime.tryParse(value ?? '');
    return date == null ? 'Nicht angegeben' : displayDate(date);
  }

  void syncPreparedReservations(
    DateTime targetWeek,
    Map<int, PlannedMeal> meals,
  ) {
    pantryState.syncReservations(targetWeek, meals);
    localWeekCache[dateKey(targetWeek)] = WeeklyPlan(
      meals: Map<int, PlannedMeal>.from(meals),
      checked: dateKey(targetWeek) == dateKey(week)
          ? Set<(String, String)>.from(checked)
          : localWeekCache[dateKey(targetWeek)]?.checked,
      checkedMenuAmounts: dateKey(targetWeek) == dateKey(week)
          ? menuCheckedAmounts
          : localWeekCache[dateKey(targetWeek)]?.checkedMenuAmounts,
    );
  }

  void openPreparedMeals() {
    if (promptGuest(AppSection.pantry)) return;
    syncPreparedReservations(week, plan);
    updatePlanning(() {
      tab = AppSection.pantry;
      pantryPage = PantryScreen.prepared;
      preparedError = null;
    });
    savePreferences();
  }

  void editPreparedMeal([PreparedMeal? meal]) => updatePlanning(() {
    selectedPreparedId = meal?.id;
    preparedEditor = meal == null
        ? PreparedMeal.fromJson({
            'id': 'prepared-${DateTime.now().microsecondsSinceEpoch}',
            'name': '',
            'portions': 1,
            'location': 'Kühlschrank',
            'cookedOn': dateKey(pantryToday),
            'storedOn': dateKey(pantryToday),
          })
        : meal.copy();
    preparedError = null;
    pantryPage = PantryScreen.storage;
  });
  void replanPreparedMeal(PreparedMeal meal) => updatePlanning(() {
    selectedPreparedId = meal.id;
    preparedPlanDate = week.add(Duration(days: selectedDay));
    preparedPlanPortions = preparedAvailable(
      meal,
      exceptDate: dateKey(preparedPlanDate!),
    ).clamp(1, servings).toInt();
    preparedError = null;
    pantryPage = PantryScreen.replan;
  });

  List<Widget> preparedMealsView() => [
    title('Gutes bleibt übrig.'),
    gap(12),
    Text('Fertige Mahlzeiten in deinem Vorrat.', style: muted),
    gap(18),
    Row(
      children: [
        Expanded(
          child: recipeAction(
            'Zutaten',
            false,
            () => updatePlanning(() => pantryPage = PantryScreen.overview),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: recipeAction('Mahlzeiten', true, () {})),
      ],
    ),
    gap(18),
    if (preparedMeals.isEmpty) ...[
      surveyCard(
        'Noch keine Mahlzeiten aufbewahrt.',
        'Speichere übrige Portionen nach dem Kochen oder erfasse eine Mahlzeit selbst.',
        color: AppColors.softGreen,
      ),
      gap(18),
    ],
    for (final meal in preparedMeals) ...[
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${meal.portions} ${meal.portions == 1 ? 'Portion' : 'Portionen'} übrig',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            gap(10),
            Text(
              meal.name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (meal.menuPortionNote != null)
              Text(
                meal.menuPortionNote!.replaceAll('.0 Menü', ' Menü'),
                style: muted,
              ),
            gap(10),
            Text(
              '${meal.location}\nGekocht am ${preparedDateLabel(meal.cookedOn)}\n${meal.location == 'Gefrierfach' ? 'Eingefroren' : 'Gekühlt'} seit ${preparedDateLabel(meal.storedOn ?? meal.cookedOn)}',
              style: muted,
            ),
            if (preparedReserved(meal) > 0) ...[
              gap(8),
              Text(
                '${preparedReserved(meal)} reserviert · ${preparedAvailable(meal)} frei',
                style: const TextStyle(fontSize: 13, color: AppColors.sage),
              ),
            ],
            gap(14),
            recipeAction(
              'Erneut einplanen',
              true,
              () => replanPreparedMeal(meal),
            ),
            gap(10),
            recipeAction(
              'Einfrieren oder Aufbewahrung ändern',
              false,
              () => editPreparedMeal(meal),
            ),
          ],
        ),
        padding: const EdgeInsets.all(18),
      ),
      gap(18),
    ],
    surveyCard(
      'Nicht nur rohe Zutaten zählen.',
      'Fertige Gerichte werden nach Portionen, Kochdatum und Lagerort erfasst. Geplante Portionen bleiben bis zum Verzehr im Vorrat.',
      color: AppColors.softGreen,
    ),
    gap(14),
    Text(
      accountConnected
          ? activeHouseholdId == null
                ? 'Mahlzeiten und Reservierungen werden in deinem persönlichen Konto gespeichert.'
                : 'Mahlzeiten und Reservierungen werden im aktiven Haushalt gespeichert.'
          : 'Mahlzeiten und Reservierungen gehören zu deinem lokalen Planungsbereich.',
      style: muted,
    ),
  ];

  Widget preparedDateButton(
    PreparedMealDate field,
    String label,
  ) => TextButton.icon(
    icon: const Icon(Icons.event_outlined),
    label: Text(
      '$label: ${preparedDateLabel(preparedEditor.dateValue(field))}',
    ),
    onPressed: () async {
      final initial =
          DateTime.tryParse(preparedEditor.dateValue(field) ?? '') ??
          pantryToday;
      final picked = await showDatePicker(
        context: context,
        initialDate: initial.isAfter(pantryToday) ? pantryToday : initial,
        firstDate: DateTime(2000),
        lastDate: pantryToday,
      );
      if (picked != null && mounted) {
        updatePlanning(() => preparedEditor.setDate(field, dateKey(picked)));
      }
    },
  );
  List<Widget> preparedStorageView() => [
    proposalBack(
      'Fertige Mahlzeiten',
      () => updatePlanning(() => pantryPage = PantryScreen.prepared),
    ),
    gap(14),
    title(
      selectedPreparedId == null
          ? 'Mahlzeit erfassen.'
          : 'Mahlzeit aufbewahren.',
    ),
    gap(12),
    Text('Portionen für später – mit Datum und Lagerort.', style: muted),
    gap(18),
    TextFormField(
      key: ValueKey('prepared-editor-${preparedEditor.id}'),
      initialValue: preparedEditor.name,
      decoration: const InputDecoration(labelText: 'Mahlzeit'),
      onChanged: (v) => preparedEditor.name = v,
    ),
    gap(18),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          section('Übrige Portionen'),
          Row(
            children: [
              IconButton(
                onPressed: preparedEditor.portions > 1
                    ? () => updatePlanning(
                        () => preparedEditor.portions =
                            preparedEditor.portions - 1,
                      )
                    : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Text(
                  '${preparedEditor.portions} Portionen',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: preparedEditor.portions < 99
                    ? () => updatePlanning(
                        () => preparedEditor.portions =
                            preparedEditor.portions + 1,
                      )
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
    ),
    gap(18),
    section('Wo bewahrst du es auf?'),
    Row(
      children: [
        for (final location in ['Kühlschrank', 'Gefrierfach']) ...[
          if (location == 'Gefrierfach') const SizedBox(width: 8),
          Expanded(
            child: recipeAction(
              location,
              preparedEditor.location == location,
              () => updatePlanning(() {
                if (preparedEditor.location != location) {
                  preparedEditor.storedOn = dateKey(pantryToday);
                }
                preparedEditor.location = location;
              }),
            ),
          ),
        ],
      ],
    ),
    gap(18),
    preparedDateButton(PreparedMealDate.cooked, 'Gekocht am'),
    gap(12),
    preparedDateButton(
      PreparedMealDate.stored,
      preparedEditor.location == 'Gefrierfach'
          ? 'Eingefroren am'
          : 'Gekühlt seit',
    ),
    gap(18),
    surveyCard(
      'Portionsweise und gut verpackt.',
      'Notiere Datum und Lagerort. Die Angaben sind keine automatische Haltbarkeits- oder Verträglichkeitsprüfung.',
      color: AppColors.cream,
    ),
    if (selectedPreparedId != null) ...[
      gap(14),
      TextButton(
        onPressed: deletePreparedMeal,
        child: const Text('Mahlzeit entfernen'),
      ),
    ],
    if (preparedError != null) ...[
      gap(14),
      Text(
        preparedError!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ],
  ];

  void savePreparedStorage() {
    final name = preparedEditor.name.trim();
    final cooked = DateTime.tryParse(preparedEditor.cookedOn ?? '');
    final stored = DateTime.tryParse(
      preparedEditor.storedOn ?? preparedEditor.cookedOn ?? '',
    );
    final existing = selectedPreparedMeal;
    if (name.isEmpty ||
        cooked == null ||
        stored == null ||
        stored.isBefore(cooked) ||
        cooked.isAfter(pantryToday) ||
        stored.isAfter(pantryToday)) {
      updatePlanning(
        () => preparedError = 'Bitte Name und gültige Daten eingeben. Das Lagerdatum darf nicht vor dem Kochdatum liegen.',
      );
      return;
    }
    if (existing != null &&
        preparedEditor.portions < preparedReserved(existing)) {
      updatePlanning(
        () => preparedError =
            'Es sind ${preparedReserved(existing)} Portionen reserviert. Ändere zuerst die zugehörigen Planplätze.',
      );
      return;
    }
    updatePlanning(() {
      preparedEditor.name = name;
      if (existing == null) {
        preparedMeals.add(preparedEditor.copy());
      } else {
        existing.updateFrom(preparedEditor);
      }
      pantryPage = PantryScreen.prepared;
    });
    savePreferences();
  }

  Future<void> deletePreparedMeal() async {
    final meal = selectedPreparedMeal;
    if (meal == null) return;
    if (preparedReserved(meal) > 0) {
      updatePlanning(
        () => preparedError =
            'Entferne zuerst die Reservierungen aus deinem Wochenplan.',
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mahlzeit entfernen?'),
        content: Text('${meal.name} aus dem Vorrat entfernen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Entfernen'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      updatePlanning(() {
        preparedMeals.remove(meal);
        pantryPage = PantryScreen.prepared;
      });
      savePreferences();
    }
  }

  List<Widget> preparedReplanView() {
    final meal = selectedPreparedMeal;
    if (meal == null) {
      return [
        proposalBack('Fertige Mahlzeiten', openPreparedMeals),
        title('Mahlzeit nicht mehr vorhanden.'),
      ];
    }
    final date = preparedPlanDate ?? pantryToday;
    return [
      proposalBack(
        'Fertige Mahlzeiten',
        () => updatePlanning(() => pantryPage = PantryScreen.prepared),
      ),
      gap(14),
      title('Mahlzeit wieder einplanen.'),
      gap(18),
      surveyCard(
        '${meal.portions} Portionen ${meal.name}',
        '${meal.location} · gekocht am ${preparedDateLabel(meal.cookedOn)}\n${preparedAvailable(meal, exceptDate: dateKey(date))} Portionen für diesen Tag verfügbar',
      ),
      gap(18),
      section('Welcher Tag passt?'),
      for (var i = 0; i < 14; i++) ...[
        surveyChoice(
          '${_PlanningPageState.days[i % 7]}, ${displayDate(week.add(Duration(days: i)))}',
          dateKey(date) == dateKey(week.add(Duration(days: i))),
          () => updatePlanning(() {
            preparedPlanDate = week.add(Duration(days: i));
            preparedError = null;
          }),
          subtitle: i < 7
              ? plan[i] == null
                    ? 'Bisher frei'
                    : 'Ersetzt: ${plan[i]!.recipe.name}'
              : 'Nächste Woche · vorhandenen Plan vor Übernahme prüfen',
        ),
        gap(10),
      ],
      Row(
        children: [
          IconButton(
            onPressed: preparedPlanPortions > 1
                ? () => updatePlanning(() => preparedPlanPortions--)
                : null,
            icon: const Icon(Icons.remove),
          ),
          Expanded(
            child: Text(
              '$preparedPlanPortions Portionen',
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            onPressed:
                preparedPlanPortions <
                    preparedAvailable(meal, exceptDate: dateKey(date))
                ? () => updatePlanning(() => preparedPlanPortions++)
                : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      gap(18),
      surveyCard(
        'Kein zusätzlicher Einkauf nötig.',
        'Die Mahlzeit ist bereits gekocht. Ihre Rezeptzutaten werden nicht erneut auf die Einkaufsliste gesetzt.',
        color: AppColors.softGreen,
      ),
      gap(18),
      surveyCard(
        'Reserviert, noch nicht gegessen.',
        'Erst mit „Als gegessen markieren“ im Wochenplan werden die Portionen vom Vorrat abgezogen. Prüfe vor dem Verzehr Aufbewahrung und Eignung selbst.',
        color: AppColors.cream,
      ),
      if (preparedError != null) ...[
        gap(14),
        Text(
          preparedError!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
    ];
  }

  Recipe preparedRecipe(PreparedMeal meal) => meal.toRecipe();

  Future<void> savePreparedReservation() async {
    if (preparedBusy) return;
    updatePlanning(() => preparedBusy = true);
    try {
      await performPreparedReservation();
    } finally {
      if (mounted) updatePlanning(() => preparedBusy = false);
    }
  }

  Future<void> performPreparedReservation() async {
    final meal = selectedPreparedMeal;
    final date = preparedPlanDate;
    if (meal == null ||
        date == null ||
        saving ||
        loading ||
        readOnlyPlanning ||
        dataActionBusy ||
        accountLoading ||
        weekConflict ||
        loadError != null ||
        (accountConnected && (!accountReady || accountError != null))) {
      return;
    }
    if (widget.client != null && widget.user == null) {
      await account();
      return;
    }
    final portions = preparedPlanPortions;
    final sourceWeek = week;
    final household = activeHouseholdId;
    final repository = weekRepository;
    final targetWeek = mondayOf(date);
    final day = date.weekday - 1;
    final currentWeek = dateKey(targetWeek) == dateKey(sourceWeek);
    bool sameScope() =>
        mounted &&
        activeHouseholdId == household &&
        identical(weekRepository, repository) &&
        dateKey(week) == dateKey(sourceWeek);
    bool enoughPortions() =>
        portions > 0 &&
        identical(findPreparedMeal(meal.id), meal) &&
        portions <= preparedAvailable(meal, exceptDate: dateKey(date));
    if (!enoughPortions()) {
      updatePlanning(
        () => preparedError = 'Nicht genug freie Portionen für diesen Tag.',
      );
      return;
    }
    updatePlanning(() => preparedError = null);
    final WeeklyPlan target;
    try {
      final loaded = currentWeek
          ? WeeklyPlan(
              meals: plan,
              checked: checked,
              checkedMenuAmounts: menuCheckedAmounts,
            )
          : repository != null
          ? await repository.load(targetWeek, recipes)
          : localWeekCache[dateKey(targetWeek)] ?? WeeklyPlan();
      // Work on a copy: cancelling or failing must not alter a cached week.
      target = WeeklyPlan(
        meals: Map<int, PlannedMeal>.from(loaded.meals),
        checked: loaded.checksForMenuAmounts(menuAmountsFor(targetWeek)),
        checkedMenuAmounts: menuAmountsFor(targetWeek),
      );
    } catch (_) {
      if (sameScope()) {
        updatePlanning(
          () => preparedError =
              'Zielwoche konnte nicht geladen werden. Bitte erneut versuchen.',
        );
      }
      return;
    }
    if (!mounted || !sameScope()) return;
    if (target.meals[day] != null) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Geplantes Gericht ersetzen?'),
          content: Text(
            '${target.meals[day]!.recipe.name} wird durch ${meal.name} ersetzt.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Ersetzen'),
            ),
          ],
        ),
      );
      if (yes != true || !sameScope()) return;
    }
    if (!enoughPortions()) {
      updatePlanning(
        () => preparedError = 'Dein Mahlzeitenvorrat hat sich geändert. Bitte prüfe die verfügbaren Portionen erneut.',
      );
      return;
    }
    final original = target.meals.values.toList();
    target.meals[day] = PlannedMeal(
      preparedRecipe(meal),
      portions,
      preparedMealId: meal.id,
    );
    final kept = retainCheckedItems(
      original,
      target.meals.values,
      target.checked,
      additionalItems: shoppingAdditionalItemsFor(targetWeek),
    );
    if (currentWeek) {
      if (!await persist(target.meals, kept) || !mounted) return;
    } else {
      updatePlanning(() => saving = true);
      try {
        await repository?.save(
          targetWeek,
          WeeklyPlan(
            meals: target.meals,
            checked: kept,
            checkedMenuAmounts: menuAmountsFor(targetWeek),
          ),
        );
        if (repository == null) {
          await offlineCache.saveWeek(
            targetWeek,
            offlineScope,
            WeeklyPlan(
              meals: target.meals,
              checked: kept,
              checkedMenuAmounts: menuAmountsFor(targetWeek),
            ),
            extras: shoppingAdditionalItemsFor(targetWeek),
          );
        }
        if (!sameScope()) return;
        localWeekCache[dateKey(sourceWeek)] = WeeklyPlan(
          meals: Map<int, PlannedMeal>.from(plan),
          checked: Set<(String, String)>.from(checked),
          checkedMenuAmounts: menuCheckedAmounts,
        );
        updatePlanning(() {
          week = targetWeek;
          plan
            ..clear()
            ..addAll(target.meals);
          checked
            ..clear()
            ..addAll(kept);
          saved = true;
          saveError = null;
          weekConflict = false;
          weekSaveUncertain = false;
        });
        // Sync after switching weeks so the target cache keeps its own checks.
        syncPreparedReservations(targetWeek, target.meals);
        savePreferences();
      } catch (error) {
        if (sameScope()) {
          updatePlanning(
            () => preparedError = error is TimeoutException
                ? 'Ob die Reservierung gespeichert wurde, ist noch unklar. Bei einem erneuten Versuch wird die Zielwoche zuerst neu geladen.'
                : error is PostgrestException && error.code == '40001'
                ? 'Die Zielwoche wurde auf einem anderen Gerät geändert. Bitte versuche es erneut; der aktuelle Plan wird vorher neu geladen.'
                : 'Reservierung konnte nicht gespeichert werden. Bitte erneut versuchen.',
          );
        }
        return;
      } finally {
        if (mounted) updatePlanning(() => saving = false);
      }
    }
    updatePlanning(() {
      tab = AppSection.plan;
      pantryPage = PantryScreen.prepared;
      selectedDay = day;
      draft = null;
      surveyStep = 0;
      proposalConfirmed = false;
    });
  }

  Future<void> consumePreparedMeal(int day) async {
    final planned = plan[day];
    if (planned == null ||
        planned.preparedConsumed ||
        planned.preparedMealId == null ||
        saving ||
        loading) {
      return;
    }
    final meal = findPreparedMeal(planned.preparedMealId!);
    if (meal == null || meal.portions < planned.servings) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Diese Portionen sind im lokalen Vorrat nicht verfügbar.',
          ),
        ),
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Als gegessen markieren?'),
        content: Text(
          '${planned.servings} Portionen ${planned.recipe.name} werden vom Mahlzeitenvorrat abgezogen. Zutaten werden nicht verändert.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Gegessen'),
          ),
        ],
      ),
    );
    if (yes != true ||
        !mounted ||
        plan[day]?.preparedConsumed == true ||
        plan[day]?.preparedMealId != planned.preparedMealId) {
      return;
    }
    if (!await saveMeals({
          ...plan,
          day: PlannedMeal(
            planned.recipe,
            planned.servings,
            preparedMealId: planned.preparedMealId,
            preparedConsumed: true,
          ),
        }) ||
        !mounted) {
      return;
    }
    updatePlanning(() {
      meal.portions = meal.portions - planned.servings;
      if (meal.portions == 0) preparedMeals.remove(meal);
    });
    savePreferences();
  }

  Widget preparedActionBar() {
    final label = pantryPage == PantryScreen.prepared
        ? 'Mahlzeit erfassen +'
        : pantryPage == PantryScreen.storage
        ? 'Im ${preparedEditor.location} speichern'
        : 'Für ${_PlanningPageState.days[(preparedPlanDate ?? pantryToday).weekday - 1]} einplanen';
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
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed: saving || loading || preparedBusy
                      ? null
                      : () {
                          if (pantryPage == PantryScreen.prepared) {
                            editPreparedMeal();
                          } else if (pantryPage == PantryScreen.storage) {
                            savePreparedStorage();
                          } else {
                            savePreparedReservation();
                          }
                        },
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
              gap(8),
              Text(
                pantryPage == PantryScreen.replan
                    ? '$preparedPlanPortions Portionen · erst reservieren, beim Verzehr abziehen.'
                    : 'Kochdatum und Lagerort bleiben nachvollziehbar.',
                textAlign: TextAlign.center,
                style: muted.copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
