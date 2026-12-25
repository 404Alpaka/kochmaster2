part of 'planning_page.dart';

extension _CookingViews on _PlanningPageState {
  Future<void> persistCookingProgress({bool clear = false}) async {
    final snapshot = !clear && cookingSession.recipe != null
        ? jsonEncode(
            CookingProgress(
              started: cookingSession.started,
              recipe: cookingSession.recipe!,
              portions: cookingSession.portions,
              step: cookingSession.step,
              key: cookingSession.key,
              date: cookingSession.date ?? pantryToday,
              day: cookingSession.day,
              timers: Map<int, CookingTimer>.from(cookingSession.timers),
            ).toJson(),
          )
        : null;
    final operation = cookingProgressWrite.then((_) async {
      if (snapshot == null) {
        await cookingProgressStore.remove(cookingProgressKey);
      } else {
        await cookingProgressStore.setString(cookingProgressKey, snapshot);
      }
    });
    cookingProgressWrite = operation.catchError((Object _) {});
    try {
      await operation;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Der Kochfortschritt konnte nicht lokal gespeichert werden.',
            ),
          ),
        );
      }
    }
  }

  void showCookingProgressMessage(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    });
  }

  Future<void> restoreCookingProgress() async {
    String? raw;
    try {
      raw = await cookingProgressStore.getString(cookingProgressKey);
    } catch (_) {
      if (mounted) {
        showCookingProgressMessage(
          'Der lokale Kochfortschritt konnte nicht geladen werden.',
        );
      }
      return;
    }
    if (raw == null || !mounted || cookingSession.recipe != null) return;

    late CookingProgress progress;
    try {
      progress = CookingProgress.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      try {
        await cookingProgressStore.remove(cookingProgressKey);
      } catch (_) {
        // Keep the invalid entry for inspection if storage is unavailable.
      }
      if (mounted) {
        showCookingProgressMessage(
          'Der gespeicherte Kochfortschritt war ungültig und wurde verworfen.',
        );
      }
      return;
    }

    try {
      if (cookingSession.cookedEntries.contains(progress.key)) {
        await cookingProgressStore.remove(cookingProgressKey);
        return;
      }
      var restoredRecipe = progress.recipe;
      if (progress.recipe.sideDishIds == null) {
        for (final recipe in recipes) {
          if (recipe.id == progress.recipe.id) {
            restoredRecipe = recipe;
            break;
          }
        }
      }
      final validTimers = <int, CookingTimer>{
        for (final entry in progress.timers.entries)
          if (entry.key >= 0 && entry.key < restoredRecipe.steps.length)
            entry.key: entry.value,
      };
      updateUi(() {
        cookingSession.recipe = restoredRecipe;
        cookingSession.portions = progress.portions.clamp(1, 30).toInt();
        cookingSession.step = progress.step
            .clamp(0, (restoredRecipe.steps.length - 1).clamp(0, 100000))
            .toInt();
        cookingSession.started = progress.started;
        cookingSession.date = progress.date;
        cookingSession.day = progress.day;
        cookingSession.key = progress.key;
        cookingSession.page = 0;
        cookingSession.timers
          ..clear()
          ..addAll(validTimers);
        cookingSession.uses.clear();
      });
      startCookingTicker();
    } catch (_) {
      if (mounted) {
        showCookingProgressMessage(
          'Der Kochfortschritt konnte nicht wiederhergestellt werden.',
        );
      }
    }
  }

  void startCookingTicker() {
    cookingSession.ticker?.cancel();
    checkCookingTimers();
    cookingSession.ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      checkCookingTimers();
    });
  }

  void checkCookingTimers() {
    if (!mounted || cookingSession.recipe == null) return;
    final ended = <int>[];
    for (final entry in cookingSession.timers.entries) {
      if (entry.value.started &&
          entry.value.deadline != null &&
          entry.value.remaining == 0 &&
          !entry.value.announced) {
        entry.value.announced = true;
        ended.add(entry.key);
      }
    }
    if (cookingSession.timers.values.any((timer) => timer.running) ||
        ended.isNotEmpty) {
      cookingSession.refreshTimers();
    }
    if (ended.isNotEmpty) {
      unawaited(persistCookingProgress());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Timer beendet: Schritt ${ended.map((i) => i + 1).join(', ')}.',
          ),
        ),
      );
      for (final step in ended) {
        unawaited(CookingRuntime.showTimerNotification(step));
      }
    }
  }

  Future<void> cancelCooking() async {
    final dialog = DialogRoute<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kochvorgang abbrechen?'),
        content: const Text(
          'Der Kochfortschritt und alle Timer werden beendet. Vorräte und übrige Portionen bleiben unverändert.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Weiterkochen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kochvorgang abbrechen'),
          ),
        ],
      ),
    );
    final confirmed = await Navigator.of(context).push(dialog);
    // Let the modal release its semantics nodes before removing the cook view.
    await dialog.completed;
    if (confirmed != true || !mounted) return;
    cookingSession.ticker?.cancel();
    updateUi(() {
      cookingSession.recipe = null;
      cookingSession.page = 0;
      cookingSession.step = 0;
      cookingSession.started = false;
      cookingSession.portions = servings;
      cookingSession.day = null;
      cookingSession.date = null;
      cookingSession.key = '';
      cookingSession.timers.clear();
      cookingSession.uses.clear();
    });
    await persistCookingProgress(clear: true);
    unawaited(CookingRuntime.disableKeepScreenOn());
  }

  List<Widget> cookingFlow() => cookingSession.recipe == null
      ? []
      : switch (cookingSession.page) {
          2 => cookingStepView(),
          3 => cookingFinishedView(),
          _ => cookingOverview(),
        };
  String timerLabel(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  List<IngredientAmount> get cookingIngredients => buildShoppingList([
    PlannedMeal(cookingSession.recipe!, cookingSession.portions),
  ]);

  Future<void> openCooking(
    Recipe recipe, {
    required int portions,
    int? day,
  }) async {
    if (promptGuest(AppSection.recipes)) return;
    if (readOnlyShared) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dieser Haushalt ist für dich nur lesbar.'),
        ),
      );
      return;
    }
    final date = day == null ? pantryToday : week.add(Duration(days: day));
    final key = '${dateKey(date)}:${recipe.id}';
    if (cookingSession.recipe != null &&
        cookingSession.key == key &&
        listEquals(cookingSession.recipe!.sideDishIds, recipe.sideDishIds) &&
        !cookingSession.cookedEntries.contains(key)) {
      updateUi(() => cookingSession.page = cookingSession.resumePage);
      unawaited(CookingRuntime.enableKeepScreenOn());
      return;
    }
    if (cookingSession.recipe != null &&
        !cookingSession.cookedEntries.contains(cookingSession.key)) {
      final change = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Kochvorgang wechseln?'),
          content: const Text(
            'Der bisherige Kochfortschritt und seine Timer werden beendet. Vorräte bleiben unverändert.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Wechseln'),
            ),
          ],
        ),
      );
      if (change != true || !mounted) return;
    }
    cookingSession.ticker?.cancel();
    updateUi(() {
      cookingSession.recipe = recipe;
      cookingSession.portions = portions;
      cookingSession.day = day;
      cookingSession.date = date;
      cookingSession.key = key;
      cookingSession.page = 1;
      cookingSession.step = 0;
      cookingSession.started = false;
      cookingSession.timers.clear();
      cookingSession.uses.clear();
      cookingSession.remainingCookedPortions = (portions - servings)
          .clamp(0, portions)
          .toInt();
      cookingSession.cookedOn = pantryToday;
      cookingSession.cookedStorage = 'Kühlschrank';
    });
    unawaited(CookingRuntime.enableKeepScreenOn());
    startCookingTicker();
    unawaited(persistCookingProgress());
  }

  Widget cookingPortionControl() => Row(
    children: [
      IconButton.outlined(
        tooltip: 'Weniger Kochportionen',
        style: IconButton.styleFrom(
          side: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
        onPressed: cookingSession.portions <= 1
            ? null
            : () {
                updateUi(() => cookingSession.portions--);
                unawaited(persistCookingProgress());
              },
        icon: const Icon(Icons.remove),
      ),
      Expanded(
        child: Text(
          '${cookingSession.portions} Portionen',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: AppTheme.displayFont,
            fontSize: 20,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      IconButton.outlined(
        tooltip: 'Mehr Kochportionen',
        style: IconButton.styleFrom(
          side: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
        onPressed: cookingSession.portions >= 30
            ? null
            : () {
                updateUi(() => cookingSession.portions++);
                unawaited(persistCookingProgress());
              },
        icon: const Icon(Icons.add),
      ),
    ],
  );

  void leaveCooking() {
    updateUi(() => cookingSession.page = 0);
    unawaited(persistCookingProgress());
    unawaited(CookingRuntime.disableKeepScreenOn());
  }

  Widget cookingHeader(String backLabel, VoidCallback onBack) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back, size: 20),
            label: Text(backLabel),
          ),
        ),
      ),
      if (!cookingSession.cookedEntries.contains(cookingSession.key))
        PopupMenuButton<String>(
          key: const ValueKey('cooking-options'),
          tooltip: 'Kochoptionen',
          onSelected: (value) {
            if (value == 'cancel') {
              unawaited(cancelCooking());
            } else {
              leaveCooking();
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'later', child: Text('Später weiterkochen')),
            PopupMenuItem(
              value: 'cancel',
              child: Text('Kochvorgang abbrechen'),
            ),
          ],
        ),
    ],
  );

  Widget cookingIngredientRows(List<IngredientAmount> ingredients) => Column(
    children: [
      for (final (index, item) in ingredients.indexed)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: index == 0
                ? null
                : Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(item.name)),
              const SizedBox(width: 16),
              Flexible(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Text(
                    amountLabel(item.quantity, item.unit),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  List<Widget> cookingOverview() => [
    cookingHeader(
      cookingSession.day == null
          ? 'Zurück zum Rezept'
          : 'Zurück zum Wochenplan',
      leaveCooking,
    ),
    gap(14),
    if (recipeImageSource(cookingSession.recipe!) != null) ...[
      ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: recipePhoto(cookingSession.recipe!, height: 180),
      ),
      gap(20),
    ],
    Text(
      'Zeit zu kochen.',
      style: Theme.of(context).textTheme.headlineMedium
          ?.copyWith(fontSize: 32, height: 1.15, letterSpacing: -0.7),
    ),
    gap(8),
    Text(
      '${cookingSession.day == null ? 'Heute' : _PlanningPageState.days[cookingSession.day!]} · ${displayDate(cookingSession.date!)}${cookingSession.day == null ? '' : ' · aus deinem Plan'}',
      style: muted,
    ),
    gap(20),
    eyebrow('Heute auf dem Herd'),
    gap(6),
    Text(
      cookingSession.recipe!.name,
      style: Theme.of(context).textTheme.headlineSmall
          ?.copyWith(fontSize: 24, height: 1.2),
    ),
    gap(6),
    Text(
      mealDescription(cookingSession.recipe!, cookingSession.portions),
      style: muted.copyWith(fontSize: 14),
    ),
    gap(20),
    if (cookingSession.cookedEntries.contains(cookingSession.key)) ...[
      surveyCard(
        '✓ Bereits als gekocht gespeichert',
        'Dieser Kochvorgang wurde abgeschlossen. Vorräte und Reste werden kein zweites Mal gebucht.',
        color: Theme.of(context).colorScheme.primaryContainer,
      ),
      gap(18),
    ] else ...[
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Heute mehr kochen, morgen weniger tun.',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            gap(12),
            cookingPortionControl(),
            gap(12),
            Text(
              'Die Zutaten werden für ${cookingSession.portions} Portionen berechnet. Übrige Portionen legst du nach dem Kochen fest.',
              style: muted,
            ),
          ],
        ),
      ),
      gap(18),
    ],
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          section('Das brauchst du'),
          cookingIngredientRows(cookingIngredients),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
    ),
    gap(24),
    if (cookingSession.recipe!.steps.isNotEmpty) section('So gehst du vor'),
    for (var i = 0; i < cookingSession.recipe!.steps.length; i++)
      TextButton(
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
          ),
        ),
        onPressed: cookingSession.cookedEntries.contains(cookingSession.key)
            ? null
            : () {
                updateUi(() {
                  cookingSession.step = i;
                  cookingSession.page = 2;
                  cookingSession.started = true;
                });
                unawaited(persistCookingProgress());
              },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.secondary,
                ),
              ),
              child: Text(
                '${i + 1}',
                style: TextStyle(
                  fontFamily: AppTheme.displayFont,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.secondary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  renderRecipeStep(
                    cookingSession.recipe!,
                    cookingSession.recipe!.steps[i],
                    portions: cookingSession.portions,
                  ),
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    if (cookingSession.recipe!.steps.isEmpty)
      Text(
        'Für dieses Gericht sind noch keine Zubereitungsschritte hinterlegt.',
        style: muted,
      ),
    gap(14),
    Text(
      'Die Zutatenliste ist auf deine Portionen abgestimmt. Frei geschriebene Mengen im Rezepttext können sich auf die Originalportionen beziehen.',
      style: muted,
    ),
    if (cookingSession.timers.values.any((timer) => timer.started)) ...[
      gap(14),
      ...cookingTimerCards(),
    ],
  ];

  CookingTimer stepTimer(int index) => cookingSession.timers.putIfAbsent(
    index,
    () => CookingTimer(
      suggestedCookingSeconds(
            renderRecipeStep(
              cookingSession.recipe!,
              cookingSession.recipe!.steps[index],
              portions: cookingSession.portions,
            ),
          ) ??
          300,
    ),
  );
  List<Widget> cookingTimerCards() => [
    for (final entry in cookingSession.timers.entries.where(
      (entry) => entry.value.started,
    )) ...[cookingTimerCard(entry.key, entry.value), gap(14)],
  ];
  Widget cookingTimerCard(int index, CookingTimer timer) {
    final dark = timer.running;
    final scheme = Theme.of(context).colorScheme;
    final color = dark ? scheme.onPrimary : scheme.onPrimaryContainer;
    return panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'SCHRITT ${index + 1} · ${timer.running
                ? 'TIMER LÄUFT'
                : timer.started && timer.remaining == 0
                ? 'TIMER BEENDET'
                : timer.started
                ? 'PAUSIERT'
                : 'TIMER BEREIT'}',
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.3,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          gap(10),
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                timerLabel(timer.remaining),
                style: TextStyle(
                  fontFamily: AppTheme.displayFont,
                  fontSize: 52,
                  height: 1.1,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ),
          gap(8),
          Text(
            'Dauer selbst prüfen und bei Bedarf anpassen.',
            style: TextStyle(fontSize: 13, color: color),
          ),
          gap(12),
          Row(
            children: [
              Expanded(
                child: recipeAction(
                  timer.running
                      ? 'Pause'
                      : timer.started && timer.remaining > 0
                      ? 'Fortsetzen'
                      : 'Starten',
                  false,
                  () {
                    updateUi(timer.toggle);
                    unawaited(persistCookingProgress());
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: recipeAction('+ 1 Min.', false, () {
                  updateUi(timer.addMinute);
                  unawaited(persistCookingProgress());
                }),
              ),
            ],
          ),
          TextButton(
            onPressed: () {
              updateUi(timer.reset);
              unawaited(persistCookingProgress());
            },
            child: Text('Zurücksetzen', style: TextStyle(color: color)),
          ),
        ],
      ),
      color: dark ? scheme.primary : scheme.primaryContainer,
      padding: const EdgeInsets.all(20),
    );
  }

  List<Widget> cookingStepView() {
    final steps = renderedRecipeSteps(
      cookingSession.recipe!,
      portions: cookingSession.portions,
    );
    if (steps.isEmpty) return cookingOverview();
    final rawStep = cookingSession.recipe!.steps[cookingSession.step];
    final ingredients = ingredientsForCookingStep(
      cookingSession.recipe!,
      rawStep,
      portions: cookingSession.portions,
    );
    final showTimer =
        cookingSession.timers.containsKey(cookingSession.step) ||
        suggestedCookingSeconds(steps[cookingSession.step]) != null;
    return [
      cookingHeader('Kochübersicht', () {
        updateUi(() => cookingSession.page = 1);
        unawaited(persistCookingProgress());
      }),
      gap(16),
      Row(
        children: [
          for (var i = 0; i < steps.length; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: i <= cookingSession.step
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
      gap(18),
      eyebrow('SCHRITT ${cookingSession.step + 1} VON ${steps.length}'),
      gap(12),
      Text(
        steps[cookingSession.step],
        key: const ValueKey('cooking-current-instruction'),
        style: TextStyle(
          fontFamily: AppTheme.displayFont,
          fontSize: 25,
          height: 1.4,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.2,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
      if (ingredients.isNotEmpty) ...[
        gap(18),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Zutaten in diesem Schritt',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              gap(4),
              Text(
                'Gesamtmengen für ${cookingSession.portions} Portionen',
                style: muted,
              ),
              gap(6),
              cookingIngredientRows(ingredients),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
        ),
      ],
      gap(18),
      if (showTimer)
        cookingTimerCard(cookingSession.step, stepTimer(cookingSession.step))
      else
        OutlinedButton.icon(
          key: const ValueKey('cooking-add-timer'),
          onPressed: () {
            updateUi(() => stepTimer(cookingSession.step));
            unawaited(persistCookingProgress());
          },
          icon: const Icon(Icons.timer_outlined),
          label: const Text('Timer hinzufügen'),
        ),
      gap(18),
      if (cookingSession.timers.entries.any(
        (e) => e.key != cookingSession.step && e.value.started,
      )) ...[
        section('Weitere Timer'),
        for (final e in cookingSession.timers.entries.where(
          (e) => e.key != cookingSession.step && e.value.started,
        ))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.timer_outlined),
            title: Text(
              'Schritt ${e.key + 1} · ${timerLabel(e.value.remaining)}${e.value.remaining == 0
                  ? ' · beendet'
                  : e.value.running
                  ? ''
                  : ' · pausiert'}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              updateUi(() => cookingSession.step = e.key);
              unawaited(persistCookingProgress());
            },
          ),
        gap(14),
      ],
      panel(
        ExpansionTile(
          key: const ValueKey('cooking-all-ingredients'),
          tilePadding: EdgeInsets.zero,
          title: const Text('Alle Zutaten'),
          subtitle: Text('${cookingSession.portions} Portionen', style: muted),
          children: [cookingIngredientRows(cookingIngredients)],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
    ];
  }

  void calculateCookingUses() {
    cookingSession.uses.clear();
    final ingredients = cookingIngredients;
    final catalog = planningIngredientOptions;
    final dictionary = IngredientDictionary(catalog);
    final ordered = [...ingredients]
      ..sort(
        (a, b) => (isGenericMince(a.name) ? 1 : 0).compareTo(
          isGenericMince(b.name) ? 1 : 0,
        ),
      );
    // Consume dated lots first. Keep stock order for ties and undated packs.
    final today = pantryToday;
    final lots = <(int, int, Map<String, dynamic>)>[];
    for (final (index, item) in pantry.indexed) {
      if (item['unlinked'] == true) continue;
      final days = PantryItem.fromJson(item).daysUntilDue(today);
      if (item['expires'] != null && (days == null || days < 0)) continue;
      lots.add((days ?? 0x7fffffff, index, item));
    }
    lots.sort(
      (a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
    );
    for (final ingredient in ordered) {
      var needed = ingredient.quantity;
      for (final (_, _, item) in lots) {
        if (needed <= 0) break;
        final parsed = stockQuantity(item);
        final id =
            item['ingredientId'] as String? ??
            dictionary.resolve(item['name'] as String);

        final name = pantryName(item['name'] as String);
        final matchesIngredient = id != null
            ? id == ingredient.ingredientId ||
                  stockIngredientKey(
                        id,
                        catalog[id] ?? item['name'] as String,
                      ) ==
                      stockIngredientKey(
                        ingredient.ingredientId,
                        ingredient.name,
                      )
            : name == pantryName(ingredient.name) &&
                  ingredients
                          .where((i) => pantryName(i.name) == name)
                          .map((i) => i.ingredientId)
                          .toSet()
                          .length ==
                      1;
        final subtype =
            isGenericMince(ingredient.name) &&
            isSpecificMince(catalog[id] ?? name);
        if (parsed == null ||
            (!matchesIngredient && !subtype) ||
            parsed.$2.toLowerCase() != ingredient.unit.toLowerCase()) {
          continue;
        }
        CookingUse? previous;
        for (final use in cookingSession.uses) {
          if (identical(use.item, item)) previous = use;
        }
        final available = parsed.$1 - (previous?.used ?? 0);
        final used = needed < available ? needed : available;
        if (used > 0) {
          if (previous == null) {
            cookingSession.uses.add(CookingUse(item, used, parsed.$2));
          } else {
            previous.used += used;
          }
          needed -= used;
        }
      }
    }
  }

  void prepareCookingReview() {
    calculateCookingUses();
    updateUi(() {
      cookingSession.deductStock = true;
      cookingSession.remainingCookedPortions =
          (cookingSession.portions - servings)
              .clamp(0, cookingSession.portions)
              .toInt();
      cookingSession.cookedOn = pantryToday;
      cookingSession.page = 3;
    });
    unawaited(persistCookingProgress());
  }

  Future<void> editCookingUse(CookingUse use) async {
    var value = amountLabel(use.used, '').trim();
    final form = GlobalKey<FormState>();
    final result = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${use.item['name']} · Verbrauch'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Verbraucht in ${use.unit}'),
            onChanged: (v) => value = v,
            validator: (v) {
              final n = double.tryParse((v ?? '').replaceAll(',', '.'));
              final available = stockQuantity(use.item)?.$1 ?? 0;
              return n == null || !n.isFinite || n < 0 || n > available
                  ? 'Bitte 0 bis $available eingeben.'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(
                  context,
                  double.parse(value.replaceAll(',', '.')),
                );
              }
            },
            child: const Text('Übernehmen'),
          ),
        ],
      ),
    );
    if (result != null && mounted) updateUi(() => use.used = result);
  }

  List<Widget> cookingFinishedView() => [
    cookingHeader('Zurück zur Kochübersicht', () {
      updateUi(() => cookingSession.page = 1);
      unawaited(persistCookingProgress());
    }),
    gap(14),
    Icon(
      Icons.check_circle_outline,
      size: 40,
      color: Theme.of(context).colorScheme.primary,
    ),
    gap(12),
    Text(
      'Gekocht. Gut genutzt.',
      style: Theme.of(context).textTheme.headlineMedium
          ?.copyWith(fontSize: 32, height: 1.15, letterSpacing: -0.7),
    ),
    gap(8),
    Text(cookingSession.recipe!.name, style: muted.copyWith(fontSize: 15)),
    gap(20),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Was bleibt für später?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          gap(14),
          Text('${cookingSession.portions} Portionen gekocht', style: muted),
          gap(12),
          Row(
            children: [
              IconButton.outlined(
                key: const ValueKey('cooking-leftovers-decrease'),
                tooltip: 'Weniger Portionen aufheben',
                onPressed: cookingSession.remainingCookedPortions > 0
                    ? () => updateUi(
                        () => cookingSession.remainingCookedPortions--,
                      )
                    : null,
                icon: const Icon(Icons.remove),
              ),
              Expanded(
                child: Text(
                  '${cookingSession.remainingCookedPortions} aufheben',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton.outlined(
                key: const ValueKey('cooking-leftovers-increase'),
                tooltip: 'Mehr Portionen aufheben',
                onPressed:
                    cookingSession.remainingCookedPortions <
                        cookingSession.portions
                    ? () => updateUi(
                        () => cookingSession.remainingCookedPortions++,
                      )
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          gap(8),
          Text(
            '${cookingSession.portions - cookingSession.remainingCookedPortions} gegessen · ${cookingSession.remainingCookedPortions} aufgehoben',
            key: const ValueKey('cooking-portion-summary'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (cookingSession.remainingCookedPortions > 0) ...[
            gap(20),
            DropdownButtonFormField<String>(
              borderRadius: BorderRadius.circular(18),
              isExpanded: true,
              initialValue: cookingSession.cookedStorage,
              decoration: const InputDecoration(labelText: 'Aufbewahrung'),
              items: [
                for (final place in ['Kühlschrank', 'Gefrierfach'])
                  DropdownMenuItem(value: place, child: Text(place)),
              ],
              onChanged: (value) {
                if (value != null) {
                  updateUi(() => cookingSession.cookedStorage = value);
                }
              },
            ),
          ],
          gap(12),
          TextButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text(
              'Gekocht am: ${displayDate(cookingSession.cookedOn ?? pantryToday)}',
            ),
            onPressed: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: cookingSession.cookedOn ?? pantryToday,
                firstDate: DateTime(2000),
                lastDate: pantryToday,
              );
              if (date != null && mounted) {
                updateUi(() => cookingSession.cookedOn = date);
              }
            },
          ),
        ],
      ),
      color: Theme.of(context).colorScheme.primaryContainer,
    ),
    gap(18),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const ValueKey('cooking-deduct-stock'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Vorräte aktualisieren'),
            subtitle: Text(
              cookingSession.uses.isEmpty
                  ? 'Keine passenden Mengen im Vorrat gefunden.'
                  : 'Früheres Datum zuerst, danach Packungen ohne Datum. Du kannst jede Menge ändern.',
            ),
            value: cookingSession.deductStock,
            onChanged: cookingSession.uses.isEmpty
                ? null
                : (value) => updateUi(() => cookingSession.deductStock = value),
          ),
          if (cookingSession.deductStock)
            for (final use in cookingSession.uses) ...[
              const Divider(height: 24),
              Text(
                use.item['name'] as String,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${pantryStorage(use.item)} · ${use.item['expires'] == null ? "Ohne Datum" : displayDate(DateTime.parse(use.item['expires'] as String))}',
                style: muted,
              ),
              gap(6),
              Text(
                'Vorher: ${use.item['amount']} · Danach: ${amountLabel(((stockQuantity(use.item)?.$1 ?? 0) - use.used).clamp(0, double.infinity).toDouble(), use.unit)}',
                style: muted,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => editCookingUse(use),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    '${amountLabel(use.used, use.unit)} verbraucht · Ändern',
                  ),
                ),
              ),
            ],
          if (cookingSession.uses.isNotEmpty &&
              !cookingSession.deductStock) ...[
            gap(8),
            Text('Deine Vorratsmengen bleiben unverändert.', style: muted),
          ],
          gap(12),
          Text(
            'Nur eindeutig zugeordnete, vergleichbare Mengen werden abgezogen.',
            style: muted,
          ),
        ],
      ),
    ),
    gap(18),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Das wird gespeichert',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          gap(14),
          Text(
            '${cookingSession.portions - cookingSession.remainingCookedPortions} Portionen gegessen'
            '${cookingSession.remainingCookedPortions > 0 ? '\n${cookingSession.remainingCookedPortions} Portionen im ${cookingSession.cookedStorage}' : '\nKeine Restportionen'}',
          ),
          gap(8),
          Text(
            cookingSession.deductStock &&
                    cookingSession.uses.any((use) => use.used > 0)
                ? 'Die oben geprüften Mengen werden vom Vorrat abgezogen.'
                : 'Deine Vorratsmengen bleiben unverändert.',
            style: muted,
          ),
          gap(8),
          Text(
            'Mit „Gekocht speichern“ bestätigst du diese Angaben.',
            style: muted,
          ),
        ],
      ),
      color: Theme.of(context).colorScheme.surfaceContainer,
    ),
  ];

  void saveCookingResult() {
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    if (pantryActionsBlocked ||
        cookingSession.cookedEntries.contains(cookingSession.key)) {
      return;
    }
    if (cookingSession.deductStock &&
        cookingSession.uses.any(
          (use) =>
              !use.unchanged ||
              (use.item['expires'] != null &&
                  (daysUntilDue(use.item) ?? -1) < 0) ||
              !pantry.contains(use.item) ||
              stockQuantity(use.item)?.$2.toLowerCase() !=
                  use.unit.toLowerCase() ||
              use.used > (stockQuantity(use.item)?.$1 ?? 0),
        )) {
      updateUi(calculateCookingUses);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Dein Vorrat hat sich geändert. Bitte prüfe die Verbrauchsmengen erneut.',
          ),
        ),
      );
      return;
    }
    final scope = reminderScope;
    final before =
        cookingSession.deductStock && cookingSession.uses.any((u) => u.used > 0)
        ? jsonEncode(pantry)
        : null;
    updateUi(() {
      if (cookingSession.deductStock) {
        for (final use in cookingSession.uses) {
          if (use.used <= 0) continue;
          final remaining = stockQuantity(use.item)!.$1 - use.used;
          if (remaining <= 0) {
            pantry.remove(use.item);
          } else {
            use.item['amount'] = amountLabel(remaining, use.unit);
          }
        }
      }
      if (cookingSession.remainingCookedPortions > 0) {
        preparedMeals.add(
          PreparedMeal.fromJson({
            'id': 'cooked-${DateTime.now().microsecondsSinceEpoch}',
            'name': cookingSession.recipe!.name,
            'portions': cookingSession.remainingCookedPortions,
            'location': cookingSession.cookedStorage,
            'storedOn': dateKey(pantryToday),
            'cookedOn': dateKey(cookingSession.cookedOn ?? pantryToday),
            'recipe': recipeSnapshot(cookingSession.recipe!),
          }),
        );
      }
      cookingHistory.add({
        'key': cookingSession.key,
        'date': dateKey(cookingSession.cookedOn ?? pantryToday),
        'recipeId': cookingSession.recipe!.id,
        'sourceRecipeIds': cookingSession.recipe!.originIds.toList(),
        'name': cookingSession.recipe!.name,
        'portions': cookingSession.portions,
        'savedLeftovers': cookingSession.remainingCookedPortions,
      });
      cookingSession.cookedEntries.add(cookingSession.key);
      cookingSession.page = 0;
    });
    final after = before == null ? null : jsonEncode(pantry);
    cookingSession.ticker?.cancel();
    cookingSession.timers.clear();
    savePreferences();
    unawaited(persistCookingProgress(clear: true));
    unawaited(CookingRuntime.disableKeepScreenOn());
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        action: before == null
            ? null
            : SnackBarAction(
                label: 'Verbrauch rückgängig',
                onPressed: () {
                  if (!mounted) return;
                  final messenger = ScaffoldMessenger.of(context);
                  if (scope != reminderScope ||
                      pantryActionsBlocked ||
                      cloudOffline ||
                      jsonEncode(pantry) != after) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Vorrat nicht zurückgesetzt. Bitte prüfe den aktuellen Bestand.',
                        ),
                      ),
                    );
                    return;
                  }
                  updateUi(
                    () => pantryState.items = (jsonDecode(before) as List)
                        .cast<Map<String, dynamic>>()
                        .toList(),
                  );
                  savePreferences();
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Vorratsmengen wiederhergestellt. Kochverlauf und Restportionen bleiben erhalten.',
                      ),
                    ),
                  );
                },
              ),
        content: Text(
          'Als gekocht gespeichert · ${cookingSession.remainingCookedPortions} Portionen aufgehoben.',
        ),
      ),
    );
  }

  Widget cookingActionBar() {
    final alreadyCooked = cookingSession.cookedEntries.contains(
      cookingSession.key,
    );
    final label = cookingSession.page == 1
        ? 'Kochen starten'
        : cookingSession.page == 3
        ? 'Gekocht speichern'
        : cookingSession.step + 1 < cookingSession.recipe!.steps.length
        ? 'Weiter: Schritt ${cookingSession.step + 2}'
        : 'Zubereitung abschließen';
    final canGoBack = cookingSession.page == 2 && cookingSession.step > 0;
    final visibleTimers = cookingSession.timers.entries
        .where((entry) => entry.value.started)
        .toList();
    final next = FilledButton(
      key: const ValueKey('cooking-next'),
      onPressed:
          alreadyCooked ||
              ((cloudOffline || pantryActionsBlocked) &&
                  cookingSession.page == 3) ||
              (cookingSession.page == 1 && cookingSession.recipe!.steps.isEmpty)
          ? null
          : () {
              if (cookingSession.page == 1) {
                updateUi(() {
                  cookingSession.step = 0;
                  cookingSession.page = 2;
                  cookingSession.started = true;
                });
                unawaited(persistCookingProgress());
              } else if (cookingSession.page == 3) {
                saveCookingResult();
              } else if (cookingSession.step + 1 <
                  cookingSession.recipe!.steps.length) {
                updateUi(() => cookingSession.step++);
                unawaited(persistCookingProgress());
              } else {
                prepareCookingReview();
              }
            },
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      child: Text(
        alreadyCooked
            ? 'Bereits gekocht ✓'
            : cloudOffline && cookingSession.page == 3
            ? 'Zum Speichern verbinden'
            : label,
        textAlign: TextAlign.center,
      ),
    );
    final previous = OutlinedButton(
      key: const ValueKey('cooking-previous'),
      onPressed: () {
        updateUi(() => cookingSession.step--);
        unawaited(persistCookingProgress());
      },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      child: const Text('Zurück'),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cookingSession.page != 3 && visibleTimers.isNotEmpty) ...[
                SingleChildScrollView(
                  key: const ValueKey('cooking-pinned-timers'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in visibleTimers)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            key: ValueKey('cooking-pinned-timer-${entry.key}'),
                            avatar: Icon(
                              entry.value.remaining == 0
                                  ? Icons.notifications_active_outlined
                                  : Icons.timer_outlined,
                              size: 18,
                            ),
                            label: Text(
                              'Schritt ${entry.key + 1}: ${entry.value.remaining == 0 ? 'Fertig' : timerLabel(entry.value.remaining)}${entry.value.remaining > 0 && !entry.value.running ? ' · pausiert' : ''}',
                            ),
                            onPressed: () {
                              updateUi(() {
                                cookingSession.step = entry.key;
                                cookingSession.page = 2;
                                cookingSession.started = true;
                              });
                              unawaited(persistCookingProgress());
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                gap(8),
              ],
              LayoutBuilder(
                builder: (context, constraints) {
                  if (!canGoBack) {
                    return SizedBox(width: double.infinity, child: next);
                  }
                  if (constraints.maxWidth < 340 ||
                      MediaQuery.textScalerOf(context).scale(14) > 20) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [next, const SizedBox(height: 8), previous],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: previous),
                      const SizedBox(width: 10),
                      Expanded(flex: 2, child: next),
                    ],
                  );
                },
              ),
              gap(6),
              Text(
                cookingSession.page == 3
                    ? 'Vorräte und Restportionen werden beim Speichern aktualisiert.'
                    : 'Dein Fortschritt bleibt gespeichert.',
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
