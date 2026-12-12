part of 'planning_page.dart';

extension _GuestMenuExtensions on _PlanningPageState {
  List<MenuEvent> get visibleMenuEvents =>
      activeHouseholdId == null ? menuEvents : sharedMenuEvents;
  HouseholdMenuRepository? get menuRepository =>
      widget.menuRepository ??
      (widget.client == null
          ? null
          : connectedMenuRepository ??= SupabaseHouseholdMenuRepository(
              widget.client!,
            ));
  String get menuLeftoverAccountPrefix =>
      'mise-menu-leftover:${Uri.encodeComponent(widget.client?.rest.url ?? (widget.isDemo ? 'demo' : 'local'))}:${widget.user?.id ?? 'guest'}:';
  String get menuLeftoverPrefix => '$menuLeftoverAccountPrefix$offlineScope:';
  String menuDraftScopePrefix(String prefix) =>
      activeHouseholdId == null ? prefix : '$prefix${activeHouseholdId!}:';
  Map<String, String> get menuMembers => {
    for (final member in activeHousehold?.members ?? <Map<String, dynamic>>[])
      if (member['user_id'] is String)
        member['user_id'] as String:
            (member['name'] ??
                    member['display_name'] ??
                    member['email'] ??
                    member['user_id'])
                as String,
  };
  bool basicMenuRecipe(Recipe recipe) =>
      !inspectRecipeQuality(recipe).hasBlockingIssues &&
      !hiddenRecipes.contains(recipe.id) &&
      recipeRatings[recipe.id] != 1;
  bool menuRecipeForGuests(Recipe recipe, Set<String> targets) =>
      basicMenuRecipe(recipe) &&
      (activeHouseholdId != null ||
          !targets.contains('host') ||
          matchesVerifiedRestrictions(recipe, diet, {
            ...exclusions,
            ...personalExclusions,
          }));

  Future<void> loadSharedMenuEvents() async {
    final household = activeHouseholdId;
    sharedMenusReady = false;
    sharedMenuError = null;
    sharedMenuEvents.clear();
    if (household == null || menuRepository == null) return;
    try {
      final values = await menuRepository!.load(household);
      if (!mounted || activeHouseholdId != household) return;
      sharedMenuEvents.addAll(values);
      sharedMenusReady = true;
    } catch (error) {
      if (mounted && activeHouseholdId == household) {
        sharedMenuError =
            error is PostgrestException &&
                ['42P01', 'PGRST205', 'PGRST202', '42883'].contains(error.code)
            ? 'Gemeinsame Menüs sind noch nicht freigeschaltet. Der übrige Haushalt bleibt nutzbar.'
            : 'Gemeinsame Menüs konnten nicht geladen werden. Bitte aktualisiere den Kontostand.';
      }
    }
  }

  Future<String?> commitSharedMenu(MenuEvent event) async {
    final household = activeHouseholdId;
    if (household == null ||
        !sharedMenusReady ||
        readOnlyPlanning ||
        menuBusy ||
        accountError != null) {
      return sharedMenuError ??
          'Das gemeinsame Menü kann gerade nicht geändert werden.';
    }
    final before = [...sharedMenuEvents];
    updatePlanning(() => menuBusy = true);
    try {
      await menuRepository!.save(household, event);
      if (!mounted || activeHouseholdId != household) {
        return 'Der Bereich wurde gewechselt.';
      }
      updatePlanning(() {
        sharedMenuEvents
          ..removeWhere((e) => e.id == event.id)
          ..add(event);
        checked.removeAll(
          changedMenuIngredients(before, sharedMenuEvents, week),
        );
      });
      await cacheAccountState();
      return null;
    } catch (error) {
      if (error is PostgrestException && error.code == '40001') {
        return 'Dieses Menü wurde geändert. Gehe zurück und lade die Menüs neu, bevor du weiterbearbeitest.';
      }
      return accountFailure(error);
    } finally {
      if (mounted) updatePlanning(() => menuBusy = false);
    }
  }

  Future<String?> deleteSharedMenu(String id) async {
    final household = activeHouseholdId;
    if (household == null ||
        readOnlyPlanning ||
        menuBusy ||
        !sharedMenusReady) {
      return 'Du kannst dieses Menü gerade nicht entfernen.';
    }
    final before = [...sharedMenuEvents];
    updatePlanning(() => menuBusy = true);
    try {
      await menuRepository!.remove(household, id);
      if (!mounted || activeHouseholdId != household) {
        return 'Der Bereich wurde gewechselt.';
      }
      updatePlanning(() {
        sharedMenuEvents.removeWhere((e) => e.id == id);
        checked.removeAll(
          changedMenuIngredients(before, sharedMenuEvents, week),
        );
      });
      await cacheAccountState();
      return null;
    } catch (error) {
      return accountFailure(error);
    } finally {
      if (mounted) updatePlanning(() => menuBusy = false);
    }
  }

  Future<String?> saveMenuTemplates(List<MenuTemplate> next) async {
    if (cloudOffline ||
        menuBusy ||
        (accountConnected && (!accountReady || accountError != null))) {
      return 'Vorlagen können gerade nicht gespeichert werden.';
    }
    if (!await flushAccountData() || !mounted) {
      return 'Bitte aktualisiere den Kontostand.';
    }
    final snapshot = privateAccountData(
      {
        ...preferencesData(),
        'menuTemplates': next.map((t) => t.toJson()).toList(),
      },
      personalCloudData,
      householdActive: activeHouseholdId != null,
    );
    updatePlanning(() => menuBusy = true);
    try {
      if (accountConnected) {
        personalRevision = await accountRepository!.save(
          snapshot,
          personalRevision,
        );
        personalCloudData = copyAccountData(snapshot);
      } else {
        await writeSessionDurable(preferencesKey, jsonEncode(snapshot));
      }
      if (!mounted) return 'Die Ansicht wurde geschlossen.';
      updatePlanning(
        () => menuTemplates
          ..clear()
          ..addAll(next),
      );
      writeSession(preferencesKey, jsonEncode(snapshot));
      if (accountConnected) await cacheAccountState();
      return null;
    } catch (error) {
      if (mounted && accountConnected) {
        updatePlanning(() => accountError = accountFailure(error));
      }
      return accountFailure(error);
    } finally {
      if (mounted) updatePlanning(() => menuBusy = false);
    }
  }

  Future<String?> shareMenu(MenuEvent source) async {
    final choices = connectedHouseholds
        .where((h) => ['admin', 'editor'].contains(h.role))
        .toList();
    if (!accountConnected || choices.isEmpty) {
      return 'Zum Teilen benötigst du ein Konto und Bearbeitungsrechte in einem Haushalt.';
    }
    var target = choices.first.id, approved = false;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: const Text('Menü im Haushalt teilen'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Es entsteht eine getrennte Haushaltskopie als Entwurf. Der private Anlass und sein Einkauf bleiben erhalten. Bestätige die Kopie später im Haushalt.',
                ),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: target,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Zielhaushalt'),
                  items: [
                    for (final h in choices)
                      DropdownMenuItem(value: h.id, child: Text(h.name)),
                  ],
                  onChanged: (v) => updateDialog(() {
                    target = v!;
                    approved = false;
                  }),
                ),
                const SizedBox(height: 12),
                Text(source.title),
                for (final guest in source.guests)
                  Text(
                    '${guest.name}: ${guest.diet}${guest.exclusions.isEmpty ? '' : ', ohne ${guest.exclusions.join(', ')}'}',
                  ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Menü, Gästenamen und Ernährungsangaben mit diesem Haushalt teilen',
                  ),
                  value: approved,
                  onChanged: (v) => updateDialog(() => approved = v == true),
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
              onPressed: approved ? () => Navigator.pop(context, true) : null,
              child: const Text('Als Haushaltsentwurf teilen'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return null;
    try {
      final values = await menuRepository!.load(target);
      final id =
          'shared-${sha256.convert(utf8.encode('$target:${source.id}'))}';
      if (!values.any((e) => e.id == id)) {
        await menuRepository!.save(
          target,
          copyMenu(
            source,
            id: id,
            date: source.date,
            title: source.title,
            keepGuestDetails: true,
          ),
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Das Menü liegt im gewählten Haushalt als Entwurf bereit.',
            ),
          ),
        );
      }
      return null;
    } catch (error) {
      return accountFailure(error);
    }
  }

  Future<String?> transferMenuLeftovers(
    MenuEvent event,
    MenuLeftoverBatch batch,
  ) async {
    final scope = offlineScope;
    if (menuBusy ||
        readOnlyPlanning ||
        (accountConnected && (!accountReady || accountError != null))) {
      return 'Reste können gerade nicht übernommen werden.';
    }
    if (!await flushAccountData() || !mounted) {
      return 'Bitte aktualisiere den Kontostand.';
    }
    final current = visibleMenuEvents
        .where((e) => e.id == event.id)
        .firstOrNull;
    if (current == null ||
        jsonEncode(current.courses.map((c) => c.toJson()).toList()) !=
            jsonEncode(event.courses.map((c) => c.toJson()).toList())) {
      return 'Das Menü wurde geändert. Bitte prüfe die übrig gebliebenen Gerichte erneut.';
    }
    final problem = batch.validation(
      current,
      shoppingPurchaseLedger,
      pantryToday,
    );
    if (problem != null) return problem;
    final key = batch.ledgerKey(event);
    if (shoppingPurchaseLedger.containsKey(key)) return null;
    final nextMeals = [
      ...preparedMeals.map((meal) => meal.toJson()),
      batch.preparedMeal(event),
    ];
    final nextLedger = {...shoppingPurchaseLedger, key: batch.originalPortions};
    final snapshot = {
      ...preferencesData(),
      'preparedMeals': nextMeals,
      'shoppingPurchaseLedger': nextLedger,
    };
    updatePlanning(() => menuBusy = true);
    try {
      if (activeHouseholdId != null) {
        final shared = sharedAccountData(snapshot);
        sharedRevision = await householdRepository!.saveState(
          activeHouseholdId!,
          shared,
          sharedRevision,
        );
        lastSharedData = copyAccountData(shared);
      } else if (accountConnected) {
        personalRevision = await accountRepository!.save(
          snapshot,
          personalRevision,
        );
        personalCloudData = copyAccountData(snapshot);
      } else {
        await writeSessionDurable(preferencesKey, jsonEncode(snapshot));
      }
      if (!mounted || scope != offlineScope) {
        return 'Der Bereich wurde gewechselt.';
      }
      updatePlanning(() {
        preparedMeals
          ..clear()
          ..addAll(nextMeals.map(PreparedMeal.fromJson));
        shoppingPurchaseLedger
          ..clear()
          ..addAll(nextLedger);
      });
      writeSession(
        preferencesKey,
        jsonEncode(activeHouseholdId == null ? snapshot : personalCloudData),
      );
      if (accountConnected) await cacheAccountState();
      return null;
    } catch (error) {
      if (mounted && accountConnected) {
        updatePlanning(() => accountError = accountFailure(error));
      }
      return accountFailure(error);
    } finally {
      if (mounted) updatePlanning(() => menuBusy = false);
    }
  }
}
