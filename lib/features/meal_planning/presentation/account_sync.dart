part of 'planning_page.dart';

extension _AccountSync on _PlanningPageState {
  Map<String, dynamic> copyAccountData(Map<String, dynamic> data) =>
      jsonDecode(jsonEncode(data)) as Map<String, dynamic>;

  String accountFailure(Object error) {
    if (error is HouseholdDataConflict) {
      const labels = {
        'pantry': 'Vorrat',
        'preparedMeals': 'fertige Mahlzeiten',
        'cookingHistory': 'Kochverlauf',
        'cookedEntries': 'Kochstatus',
        'budget': 'Budget',
        'shoppingCategories': 'Einkaufsbereiche',
        'shoppingPackageSizes': 'Packungsgrößen',
      };
      final areas = error.paths
          .map((p) => labels[p.split('.').first] ?? 'Planungseinstellungen')
          .toSet()
          .join(', ');
      return 'Mehrere Personen haben dieselben Haushaltsdaten geändert ($areas). Deine Änderung bleibt sichtbar. Bitte den Cloudstand vergleichen, bevor du erneut speicherst.';
    }
    if (error is PostgrestException) {
      if (error.message.contains('Private data cannot be shared')) {
        return 'Für die gemeinsamen Einkaufsfunktionen fehlen Datenbank-Erweiterungen. Bitte die Migrationen bis einschließlich 202612060001_receipt_budget.sql anwenden und den Cloudstand erneut laden.';
      }
      var code = error.code;
      if (code == '404' || code == '400') {
        try {
          final value = jsonDecode(error.message);
          if (value is Map && value['code'] is String) {
            code = value['code'] as String;
          }
        } catch (_) {
          /* Preserve the original code for non-JSON errors. */
        }
      }
      if (code == '42883' &&
          error.message.contains('validate_everyday_shopping')) {
        return 'Die Datenbank-Prüfung für Einkaufsdaten fehlt. Bitte die Migration 202612070005_repair_shopping_validation.sql ausführen. Deine ungespeicherten Änderungen bleiben hier erhalten.';
      }
      if (['42P01', 'PGRST202', 'PGRST205', '42883'].contains(code)) {
        return 'Die Datenbank-Erweiterung für Kontodaten und Haushalte fehlt. Bitte die Migration 202611170003_account_data_and_households.sql ausführen.';
      }
      if (code == '40001') {
        return 'Diese Daten wurden auf einem anderen Gerät geändert. Lade den Cloudstand, bevor du weiterbearbeitest. Deine ungespeicherten Änderungen sind hier noch sichtbar.';
      }
      if (code == '42501') {
        return 'Deinem Konto fehlen die Rechte oder eine Einladung ist ungültig, abgelaufen oder für ein anderes Konto bestimmt. Bitte Haushalt und Anmeldung prüfen.';
      }
    }
    return 'Kontodaten konnten nicht synchronisiert werden. Prüfe die Verbindung und versuche es erneut.';
  }

  Future<void> initializeAccountData({bool restoreProgress = true}) async {
    final handoffToClaim = readGuestPlanHandoff();
    if (handoffToClaim != null && handoffToClaim['owner'] == null) {
      // Bind the handoff before any network request, even if loading fails.
      writeSession(
        guestPlanHandoffKey,
        jsonEncode({...handoffToClaim, 'owner': widget.user!.id}),
      );
    }
    updatePlanning(() {
      accountLoading = true;
      accountError = null;
      offlineNotice = null;
    });
    try {
      if (widget.client!.auth.currentSession?.isExpired == true) {
        await widget.client!.auth.refreshSession();
      }
      accountRepository ??= AccountDataRepository(
        widget.client!,
        widget.user!.id,
      );
      householdRepository ??= HouseholdRepository(widget.client!);
      final document = await accountRepository!.load();
      if (!mounted) return;
      if (document == null) {
        final guest = readGuestPlanHandoff();
        if (guest != null) {
          applyPreferences(
            Map<String, dynamic>.from(guest['preferences'] as Map),
          );
        }
        personalCloudData = copyAccountData(
          privateAccountData(
            preferencesData(),
            personalCloudData,
            householdActive: activeHouseholdId != null,
          ),
        );
        personalRevision = await accountRepository!.save(personalCloudData, 0);
      } else {
        personalCloudData = copyAccountData({
          ...defaultAccountData,
          ...document.data,
        });
        personalRevision = document.revision;
      }
      final households = await householdRepository!.list();
      if (!mounted) return;
      connectedHouseholds = households;
      activeHouseholdId = personalCloudData['activeHouseholdId'] as String?;
      if (activeHousehold == null) activeHouseholdId = null;
      applyPreferences({...defaultAccountData, ...personalCloudData});
      sharedWeekRepository = null;
      if (activeHousehold != null) await loadSharedAccountState();
      if (!mounted) return;
      draft = null;
      cookingSession.ticker?.cancel();
      cookingSession.recipe = null;
      cookingSession.page = 0;
      unawaited(CookingRuntime.disableKeepScreenOn());
      localWeekCache.clear();
      plan.clear();
      checked.clear();
      accountReady = true;
      accountOffline = false;
      await syncOfflinePreferences();
      if (!accountOffline) await restorePendingHouseholdWrite();
      writeSession(preferencesKey, jsonEncode(personalCloudData));
      await cacheAccountState();
      if (restoreProgress) {
        await restoreCookingProgress();
      }
      if (!mounted) return;
      if (weekRepository != null) await loadWeek();
      if (!mounted) return;
      final guest = readGuestPlanHandoff();
      if (guest != null) {
        pendingGuestPlan = {...guest, 'owner': widget.user!.id};
        writeSession(guestPlanHandoffKey, jsonEncode(pendingGuestPlan));
        updatePlanning(() {});
      }
    } catch (error) {
      if (mounted && isConnectionFailure(error) && restoreOfflineAccount()) {
        if (restoreProgress) await restoreCookingProgress();
        if (mounted) await loadWeek();
      } else if (mounted) {
        updatePlanning(() => accountError = accountFailure(error));
      }
    } finally {
      if (mounted) updatePlanning(() => accountLoading = false);
      if (mounted) ensureRecurringWeek();
      if (mounted) startHouseholdLive();
    }
  }

  Future<void> loadSharedAccountState() async {
    final household = activeHousehold!;
    final document = await householdRepository!.loadState(household.id);
    if (!mounted) return;
    sharedRevision = document.revision;
    lastSharedData = {
      ...sharedAccountData(defaultAccountData),
      ...document.data,
    };
    householdRepository!.adoptState(
      household.id,
      AccountDocument(lastSharedData, sharedRevision),
    );
    applyPreferences({...personalCloudData, ...lastSharedData});
    householdName = household.name;
    sharedWeekRepository = HouseholdWeeklyPlanRepository(
      widget.client!,
      household.id,
    );
    await loadSharedMenuEvents();
  }

  void queueAccountSave(
    Map<String, dynamic> snapshot, {
    String? pendingTokenOverride,
  }) {
    householdEditEpoch++;
    final personal = copyAccountData(
      privateAccountData(
        snapshot,
        personalCloudData,
        householdActive: activeHouseholdId != null,
      ),
    );
    final shared = activeHouseholdId == null
        ? null
        : copyAccountData(sharedAccountData(snapshot));
    final household = activeHouseholdId;
    final earlier = household != null && accountPending > 0
        ? pendingHouseholdWrites.last(household)
        : null;
    final sharedBase = copyAccountData(
      earlier == null
          ? lastSharedData
          : Map<String, dynamic>.from(earlier['local'] as Map),
    );
    final pendingToken =
        pendingTokenOverride ??
        (shared != null &&
                household != null &&
                !householdValueEqual(shared, sharedBase)
            ? pendingHouseholdWrites.stage(household, sharedBase, shared)
            : null);
    writeSession(preferencesKey, jsonEncode(personal));
    updatePlanning(() => accountPending++);
    accountSaveTail = accountSaveTail
        .then((_) async {
          if (!mounted || accountError != null) return;
          var sharedPhase = false;
          try {
            if (pendingToken != null) await pendingHouseholdWrites.flush();
            personalRevision = await accountRepository!.save(
              personal,
              personalRevision,
            );
            personalCloudData = personal;
            sharedPhase = true;
            if (shared != null &&
                household != null &&
                jsonEncode(shared) != jsonEncode(lastSharedData)) {
              final combined = mergeHouseholdData(
                sharedBase,
                shared,
                lastSharedData,
              );
              sharedRevision = await householdRepository!.saveState(
                household,
                combined,
                sharedRevision,
              );
              final resolved = householdRepository!.savedState(household)!.data;
              final current = copyAccountData(
                sharedAccountData(preferencesData()),
              );
              final visible = mergeHouseholdData(shared, current, resolved);
              lastSharedData = copyAccountData(resolved);
              if (mounted && household == activeHouseholdId) {
                applyPreferences({...preferencesData(), ...visible});
              }
            }
            await cacheAccountState();
            if (pendingToken != null && household != null) {
              await pendingHouseholdWrites.clearIf(household, pendingToken);
            }
            retrySharedWhenOnline = false;
          } catch (error) {
            retrySharedWhenOnline =
                sharedPhase &&
                isConnectionFailure(error) &&
                error is! TimeoutException;
            if (mounted) {
              updatePlanning(() => accountError = accountFailure(error));
            }
          }
        })
        .whenComplete(() {
          if (mounted) updatePlanning(() => accountPending--);
          if (mounted && accountPending == 0 && liveRefreshPending) {
            scheduleHouseholdRefresh();
          }
        });
  }

  Future<bool> flushAccountData() async {
    while (mounted && accountPending > 0) {
      await accountSaveTail;
    }
    return mounted && accountError == null;
  }

  Future<void> chooseAccountScope(String? id) async {
    householdEditEpoch++;
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    if (accountLoading ||
        saving ||
        loading ||
        householdBusy ||
        preparedBusy ||
        shoppingTransferBusy) {
      return;
    }
    updatePlanning(() {
      accountLoading = true;
      householdError = null;
    });
    if (!await flushAccountData()) {
      if (mounted) updatePlanning(() => accountLoading = false);
      return;
    }
    if (!mounted) return;
    try {
      final oldPrivate = copyAccountData(personalCloudData);
      final oldId = activeHouseholdId;
      // Load target before replacing visible data; private data never becomes a household seed.
      final target = id == null
          ? null
          : await householdRepository!.loadState(id);
      if (!mounted) return;
      personalCloudData = oldPrivate;
      activeHouseholdId = id;
      if (id != null && activeHousehold == null) {
        activeHouseholdId = oldId;
        throw StateError('Haushalt nicht verfügbar');
      }
      applyPreferences({...defaultAccountData, ...personalCloudData});
      sharedWeekRepository = null;
      if (target != null) {
        sharedRevision = target.revision;
        lastSharedData = {
          ...sharedAccountData(defaultAccountData),
          ...target.data,
        };
        applyPreferences({...personalCloudData, ...lastSharedData});
        householdName = activeHousehold!.name;
        sharedWeekRepository = HouseholdWeeklyPlanRepository(
          widget.client!,
          id!,
        );
      }
      await loadSharedMenuEvents();
      cookingSession.ticker?.cancel();
      cookingSession.recipe = null;
      cookingSession.page = 0;
      cookingSession.timers.clear();
      unawaited(CookingRuntime.disableKeepScreenOn());
      draft = null;
      surveyStep = 0;
      householdPage = HouseholdScreen.profile;
      localWeekCache.clear();
      plan.clear();
      checked.clear();
      personalCloudData['activeHouseholdId'] = id;
      personalRevision = await accountRepository!.save(
        personalCloudData,
        personalRevision,
      );
      writeSession(preferencesKey, jsonEncode(personalCloudData));
      await cacheAccountState();
      await restoreCookingProgress();
      if (!mounted) return;
      if (weekRepository != null) await loadWeek();
    } catch (error) {
      if (mounted) updatePlanning(() => accountError = accountFailure(error));
    } finally {
      if (mounted) updatePlanning(() => accountLoading = false);
      if (mounted) ensureRecurringWeek();
    }
  }

  Future<void> reloadAccountData() async {
    if (saving || householdBusy || preparedBusy) return;
    await accountSaveTail;
    if (!mounted) return;
    if (accountError != null && accountReady) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cloudstand laden?'),
          content: const Text(
            'Ungespeicherte Änderungen auf diesem Gerät werden durch den gespeicherten Cloudstand ersetzt.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cloudstand laden'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      if (activeHouseholdId != null) {
        try {
          await pendingHouseholdWrites.discard(activeHouseholdId!);
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Lokale Änderungen konnten nicht entfernt werden. Bitte prüfe den Gerätespeicher.',
                ),
              ),
            );
          }
          return;
        }
      }
    }
    await initializeAccountData();
  }

  Widget accountDataScaffold() {
    if (accountLoading || (!accountReady && accountError == null)) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!accountReady) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dein Konto')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 40),
                gap(18),
                Text(accountError ?? 'Kontodaten werden geladen.'),
                gap(18),
                FilledButton(
                  onPressed: initializeAccountData,
                  child: const Text('Erneut versuchen'),
                ),
                TextButton(onPressed: signOut, child: const Text('Abmelden')),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        if (cloudOffline || offlineNotice != null)
          MaterialBanner(
            forceActionsBelow: true,
            content: Text(
              cloudOffline
                  ? 'Offline: gespeicherter Stand. Änderungen an Plan, Vorrat und Einkaufshäkchen werden auf diesem Gerät gesichert und später abgeglichen.${offlineNotice == null ? '' : '\n$offlineNotice'}'
                  : offlineNotice!,
            ),
            actions: [
              TextButton(
                onPressed: profileBusy ? null : reloadAccountData,
                child: const Text('Cloudstand aktualisieren'),
              ),
              if (!cloudOffline)
                TextButton(
                  onPressed: () => updatePlanning(() => offlineNotice = null),
                  child: const Text('Schließen'),
                ),
            ],
          ),
        if (accountPending > 0) const LinearProgressIndicator(),
        if (accountError != null)
          MaterialBanner(
            forceActionsBelow: true,
            content: Text(accountError!),
            actions: [
              TextButton(
                onPressed: () async {
                  await accountSaveTail;
                  if (!mounted) return;
                  updatePlanning(() => accountError = null);
                  queueAccountSave(preferencesData());
                },
                child: const Text('Erneut speichern'),
              ),
              TextButton(
                onPressed: reloadAccountData,
                child: const Text('Cloudstand laden'),
              ),
            ],
          ),
        Expanded(
          child: AbsorbPointer(
            absorbing: accountError != null,
            child: miseScaffold(),
          ),
        ),
      ],
    );
  }

  List<Widget> sharedReadOnlyFlow() => [
    title(activeHousehold!.name),
    gap(12),
    surveyCard(
      'Nur ansehen',
      'Du kannst den gemeinsamen Plan, Einkauf und Vorrat lesen. Zum Bearbeiten ist die Rolle Mitglied oder Verwaltung nötig.',
    ),
    gap(16),
    if (tab == AppSection.plan) ...[
      guestMenusEntry(),
      ...guestMenuWeekCards(),
      weekPicker(),
      gap(16),
      for (final entry in plan.entries)
        surveyCard(
          _PlanningPageState.days[entry.key],
          '${entry.value.recipe.name} · ${entry.value.servings} Portionen',
        ),
      if (plan.isEmpty) const Text('Diese Woche ist noch frei.'),
    ],
    if (tab == AppSection.pantry) ...[
      for (final item in pantry)
        ListTile(
          title: Text(item['name'] as String? ?? 'Vorrat'),
          subtitle: Text('${item['amount'] ?? ''} ${item['unit'] ?? ''}'),
        ),
      for (final item in preparedMeals)
        ListTile(
          title: Text(item.name),
        ),
      if (pantry.isEmpty && preparedMeals.isEmpty)
        const Text('Noch kein Vorrat erfasst.'),
    ],
    if (tab == AppSection.shopping) ...[
      for (final item in buildShoppingList(
        plan.values,
        additionalItems: shoppingAdditionalItems,
      ))
        ListTile(
          leading: Icon(
            checked.contains((item.ingredientId, item.unit))
                ? Icons.check_circle_outline
                : Icons.circle_outlined,
          ),
          title: Text('${amountLabel(item.quantity, item.unit)} ${item.name}'),
        ),
    ],
  ];
}
