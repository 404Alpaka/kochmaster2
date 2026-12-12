part of 'planning_page.dart';

extension _HouseholdLiveViews on _PlanningPageState {
  String get householdDeviceNoticeKey =>
      'household-device:${Uri.encodeComponent(widget.client!.rest.url)}:${widget.user!.id}';
  Future<void> restorePendingHouseholdWrite() async {
    final household = activeHouseholdId;
    if (household == null) return;
    if (readOnlyShared) {
      if (pendingHouseholdWrites.read(household) != null) offlineNotice = 'Lokale Haushaltsänderungen bleiben gespeichert. Zum Übertragen sind Bearbeitungsrechte nötig.';
      return;
    }
    while (mounted) {
      final pending = pendingHouseholdWrites.read(household);
      if (pending == null) return;
      final local = Map<String, dynamic>.from(pending['local'] as Map);
      final base = Map<String, dynamic>.from(pending['base'] as Map);
      try {
        final merged = mergeHouseholdData(base, local, lastSharedData);
        if (householdValueEqual(merged, lastSharedData)) {
          await pendingHouseholdWrites.clearIf(
            household,
            pending['token'] as String,
          );
          continue;
        }
        applyPreferences({...preferencesData(), ...merged});
        queueAccountSave(
          preferencesData(),
          pendingTokenOverride: pending['token'] as String,
        );
        await flushAccountData();
        if (accountError != null) return;
      } on HouseholdDataConflict catch (error) {
        applyPreferences({...preferencesData(), ...local});
        accountError = accountFailure(error);
        retrySharedWhenOnline = false;
        return;
      }
    }
  }

  bool get liveBusy =>
      saving ||
      loading ||
      accountLoading ||
      accountPending > 0 ||
      householdBusy ||
      preparedBusy ||
      shoppingTransferBusy ||
      liveRefreshing;

  void startHouseholdLive() {
    if (!accountConnected || !accountReady || connectedHouseholds.isEmpty) {
      return;
    }
    final signature = connectedHouseholds.map((h) => h.id).toList()..sort();
    if (liveSource != null && liveHouseholds == signature.join(',')) return;
    unawaited(liveSource?.dispose());
    liveHouseholds = signature.join(',');
    liveSource =
        widget.liveSource ?? SupabaseHouseholdLiveSource(widget.client!);
    liveSource!.start(
      signature.toSet(),
      widget.user!.id,
      scheduleHouseholdRefresh,
    );
    if (!cloudOffline) scheduleHouseholdRefresh();
  }

  void scheduleHouseholdRefresh() {
    liveRefreshPending = true;
    liveRefreshTimer?.cancel();
    liveRefreshTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) unawaited(refreshHouseholdLive());
    });
  }

  Future<void> refreshHouseholdNotices() async {
    if (!accountConnected) return;
    try {
      final notices = await HouseholdNoticeRepository(widget.client!).load();
      if (!mounted) return;
      final newNotices = notices
          .where(
            (n) =>
                !n.read &&
                !seenHouseholdNotices.contains(n.id) &&
                n.actor != widget.user!.id,
          )
          .toList();
      final wasReady = householdNoticesReady;
      updatePlanning(() {
        householdNotices = notices;
        householdNoticesReady = true;
        householdNoticesError = null;
        seenHouseholdNotices.addAll(notices.map((n) => n.id));
      });
      if (wasReady && newNotices.isNotEmpty) {
        final latest = newNotices.first;
        if (LocalStore.instance.read(householdDeviceNoticeKey) == '1') {
          await HouseholdDeviceNotices.show(
            latest.id,
            latest.title,
            latest.body,
          );
          if (!mounted) return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(latest.body),
            action: SnackBarAction(
              label: 'Ansehen',
              onPressed: openHouseholdNotices,
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      final missing =
          error is PostgrestException &&
          ['42P01', 'PGRST205', 'PGRST202', '42883'].contains(error.code);
      updatePlanning(
        () => householdNoticesError = missing
            ? 'Benachrichtigungen benötigen die Migration 202612050002_household_live_notifications.sql.'
            : 'Meldungen konnten nicht aktualisiert werden. Bitte erneut versuchen.',
      );
    }
  }

  Future<void> refreshHouseholdLive() async {
    if (!mounted || !accountReady) return;
    if (liveRefreshing) {
      liveRefreshPending = true;
      return;
    }
    // Saving and scope switches own their baselines until the operation ends.
    if (liveBusy) {
      liveRefreshPending = true;
      return;
    }
    liveRefreshing = true;
    liveRefreshPending = false;
    final scope = activeHouseholdId;
    final targetWeek = week;
    final epoch = householdEditEpoch;
    try {
      await refreshHouseholdNotices();
      if (!mounted) return;
      if (retrySharedWhenOnline && accountError != null && draft == null) {
        await initializeAccountData(restoreProgress: false);
        return;
      }
      if (draft != null ||
          accountError != null ||
          weekConflict ||
          cookingSession.recipe != null ||
          ModalRoute.of(context)?.isCurrent == false) {
        liveRefreshPending = true;
        return;
      }
      if (cloudOffline) {
        await initializeAccountData(restoreProgress: false);
        return;
      }
      final members = await householdRepository!.list();
      if (!mounted ||
          scope != activeHouseholdId ||
          week != targetWeek ||
          epoch != householdEditEpoch) {
        return;
      }
      connectedHouseholds = members;
      if (scope != null && !members.any((h) => h.id == scope)) {
        await initializeAccountData(restoreProgress: false);
        return;
      }
      if (scope == null) return;
      final document = await householdRepository!.readState(scope);
      if (!mounted ||
          scope != activeHouseholdId ||
          week != targetWeek ||
          epoch != householdEditEpoch ||
          accountPending > 0 ||
          saving) {
        return;
      }
      if (document.revision != sharedRevision) {
        final current = document;
        sharedRevision = current.revision;
        lastSharedData = {
          ...sharedAccountData(defaultAccountData),
          ...current.data,
        };
        householdRepository!.adoptState(
          scope,
          AccountDocument(lastSharedData, sharedRevision),
        );
        applyPreferences({...preferencesData(), ...lastSharedData});
        await cacheAccountState();
      }
      await loadSharedMenuEvents();
      if (!mounted ||
          scope != activeHouseholdId ||
          week != targetWeek ||
          epoch != householdEditEpoch ||
          saving ||
          accountPending > 0) {
        return;
      }
      final fetched = await sharedWeekRepository!.read(week, recipes);
      if (!mounted ||
          scope != activeHouseholdId ||
          week != targetWeek ||
          epoch != householdEditEpoch ||
          saving ||
          accountPending > 0) {
        return;
      }
      final remote = fetched.$1;
      sharedWeekRepository!.adoptWeek(week, remote, fetched.$2);
      final nextChecked = normalizeCheckedItems(
        remote.meals.values,
        remote.checksForMenuAmounts(menuCheckedAmounts),
        additionalItems: shoppingAdditionalItems,
      );
      if (!householdValueEqual(
        WeeklyPlan(meals: plan, checked: checked).toJson(),
        WeeklyPlan(meals: remote.meals, checked: nextChecked).toJson(),
      )) {
        updatePlanning(() {
          plan
            ..clear()
            ..addAll(remote.meals);
          checked
            ..clear()
            ..addAll(nextChecked);
        });
      }
      liveSyncError = null;
      await cacheWeekSafely(remote);
    } catch (error) {
      if (!mounted) return;
      if (isConnectionFailure(error)) {
        updatePlanning(() {
          accountOffline = true;
          weekOffline = true;
        });
      } else {
        updatePlanning(
          () => liveSyncError = 'Der Haushaltsabgleich ist unterbrochen. Bitte den Cloudstand aktualisieren.',
        );
      }
    } finally {
      liveRefreshing = false;
      if (mounted) updatePlanning(() {});
      if (mounted &&
          liveRefreshPending &&
          !liveBusy &&
          draft == null &&
          accountError == null &&
          !weekConflict &&
          cookingSession.recipe == null &&
          ModalRoute.of(context)?.isCurrent != false) {
        scheduleHouseholdRefresh();
      }
    }
  }

  Widget householdNoticesButton({bool outlined = false}) {
    final icon = Badge(
      isLabelVisible: householdNotices.any((n) => !n.read),
      child: Icon(
        Icons.notifications_none_outlined,
        size: outlined ? 20 : null,
      ),
    );
    if (outlined) {
      return IconButton.outlined(
        key: const ValueKey('household-notifications'),
        tooltip: 'Haushaltsmeldungen',
        onPressed: openHouseholdNotices,
        style: IconButton.styleFrom(
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        icon: icon,
      );
    }
    return IconButton(
      key: const ValueKey('household-notifications'),
      tooltip: 'Haushaltsmeldungen',
      onPressed: openHouseholdNotices,
      icon: icon,
    );
  }

  Future<void> openHouseholdNotices() async {
    await refreshHouseholdNotices();
    if (!mounted) return;
    final selected = await Navigator.of(context).push<HouseholdNotice>(
      MaterialPageRoute(
        builder: (_) => HouseholdNoticesPage(
          repository: HouseholdNoticeRepository(widget.client!),
          initial: householdNotices,
          initialError: householdNoticesError,
          deviceNoticeKey: householdDeviceNoticeKey,
        ),
      ),
    );
    if (!mounted) return;
    await refreshHouseholdNotices();
    if (!mounted || selected == null) return;
    if (activeHouseholdId != selected.household) {
      await chooseAccountScope(selected.household);
    }
    if (!mounted || activeHouseholdId != selected.household) return;
    if (selected.kind == 'catalog_recipe') {
      try {
        final catalog = await SupabaseRecipeRepository(widget.client!).getAll();
        if (!mounted) return;
        updatePlanning(() => refreshedCatalog = catalog);
        final matches = catalog.where((r) => r.id == selected.recipe);
        if (matches.isNotEmpty) details(matches.first);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Das aktualisierte Rezept konnte gerade nicht geladen werden.',
              ),
            ),
          );
        }
      }
    } else {
      final target = selected.week;
      if (target != null && target != week) {
        final delta =
            DateTime.utc(target.year, target.month, target.day)
                .difference(DateTime.utc(week.year, week.month, week.day))
                .inDays ~/
            7;
        await changeWeek(delta);
      }
      if (mounted) {
        selectTab(AppSection.plan);
        updatePlanning(
          () => selectedDay = selected.days.firstOrNull ?? selectedDay,
        );
      }
    }
    scheduleHouseholdRefresh();
  }

  Future<void> resolveHouseholdWeekConflict() async {
    final conflict = sharedWeekConflict;
    if (conflict == null || sharedWeekRepository == null) return;
    final scope = activeHouseholdId;
    final target = week;
    final choices = <int, bool>{};
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AlertDialog(
          title: const Text('Änderungen vergleichen'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final day in conflict.days.toList()..sort()) ...[
                    Text(
                      _PlanningPageState.days[day],
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    RadioGroup<bool>(
                      groupValue: choices[day],
                      onChanged: (v) => change(() => choices[day] = v!),
                      child: Column(
                        children: [
                          RadioListTile<bool>(
                            value: true,
                            title: const Text('Deine Änderung'),
                            subtitle: Text(
                              conflict.local.meals[day] == null
                                  ? 'Tag freilassen'
                                  : '${conflict.local.meals[day]!.recipe.name} · ${conflict.local.meals[day]!.servings} Portionen',
                            ),
                          ),
                          RadioListTile<bool>(
                            value: false,
                            title: const Text('Im Haushalt gespeichert'),
                            subtitle: Text(
                              conflict.remote.meals[day] == null
                                  ? 'Tag freilassen'
                                  : '${conflict.remote.meals[day]!.recipe.name} · ${conflict.remote.meals[day]!.servings} Portionen',
                            ),
                          ),
                          for (final entry in <(String, PlannedMeal?)>[
                            ('Dein Vorschlag', conflict.local.meals[day]),
                            (
                              'Im Haushalt gespeichert',
                              conflict.remote.meals[day],
                            ),
                          ])
                            if (entry.$2 != null)
                              ExpansionTile(
                                title: Text(
                                  '${entry.$1}: Zutaten und Schritte',
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (final item
                                            in entry.$2!.cookingIngredients)
                                          Text(
                                            '${amountLabel(item.quantity, item.unit)} ${item.name}',
                                          ),
                                        const SizedBox(height: 8),
                                        for (final step in renderedRecipeSteps(
                                          entry.$2!.recipe,
                                          portions: entry.$2!.servings,
                                        ))
                                          Text(step),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: choices.length != conflict.days.length
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Auswahl speichern'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true ||
        !mounted ||
        scope != activeHouseholdId ||
        week != target) {
      return;
    }
    final chosenMeals = Map<int, PlannedMeal>.from(conflict.proposal.meals);
    for (final entry in choices.entries) {
      final meal =
          (entry.value ? conflict.local : conflict.remote).meals[entry.key];
      if (meal == null) {
        chosenMeals.remove(entry.key);
      } else {
        chosenMeals[entry.key] = meal;
      }
    }
    try {
      final latest = await sharedWeekRepository!.load(week, recipes);
      if (!mounted || scope != activeHouseholdId || target != week) return;
      final chosen = WeeklyPlan(
        meals: chosenMeals,
        checked: conflict.proposal.checked,
        checkedMenuAmounts: conflict.proposal.checkedMenuAmounts,
      );
      final merged = mergeHouseholdWeek(conflict.remote, chosen, latest);
      updatePlanning(() {
        weekConflict = false;
        sharedWeekConflict = null;
      });
      await persist(merged.meals, merged.checked);
    } on HouseholdWeekConflict catch (error) {
      updatePlanning(() {
        sharedWeekConflict = error;
        weekConflict = true;
        saveError = 'Der Plan wurde erneut geändert. Bitte vergleiche die betroffenen Tage noch einmal.';
      });
    } catch (_) {
      if (mounted) {
        updatePlanning(
          () => saveError = 'Der Vergleich konnte nicht gespeichert werden. Bitte erneut versuchen.',
        );
      }
    }
  }
}
