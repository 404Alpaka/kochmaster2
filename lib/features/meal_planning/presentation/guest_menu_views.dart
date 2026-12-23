part of 'planning_page.dart';

extension _GuestMenuViews on _PlanningPageState {
  String get menuDraftPrefix =>
      'mise-menu-draft:${Uri.encodeComponent(widget.client?.rest.url ?? (widget.isDemo ? 'demo' : 'local'))}:${widget.user?.id ?? 'guest'}:';
  String get menuCookingPrefix =>
      'mise-menu-cooking:${Uri.encodeComponent(widget.client?.rest.url ?? (widget.isDemo ? 'demo' : 'local'))}:${widget.user?.id ?? 'guest'}:';

  void restoreMenuEvents(Map<String, dynamic> data) {
    menuTemplates.clear();
    for (final value in data['menuTemplates'] as List? ?? []) {
      try {
        menuTemplates.add(
          MenuTemplate.fromJson(Map<String, dynamic>.from(value as Map)),
        );
      } catch (_) {
        /* A damaged template must not hide valid menus. */
      }
    }
    menuEvents.clear();
    menuLoadError = null;
    unreadableMenuData = null;
    final raw = data['menuEvents'];
    if (raw == null) return;
    try {
      for (final value in raw as List) {
        final event = MenuEvent.fromJson(
          Map<String, dynamic>.from(value as Map),
        );
        if (menuEvents.any((e) => e.id == event.id)) {
          throw const FormatException('Duplicate menu');
        }
        menuEvents.add(event);
      }
    } catch (_) {
      unreadableMenuData = raw;
      // Do not silently overwrite an unreadable saved menu with an empty list.
      menuLoadError = 'Ein gespeichertes Menü konnte nicht gelesen werden. Bitte lade deinen Kontostand erneut, bevor du Menüs änderst.';
    }
  }

  List<MenuEvent> get menusThisWeek =>
      (visibleMenuEvents.where((e) => e.inWeek(week)).toList()
        ..sort((a, b) => a.date.compareTo(b.date)));
  List<IngredientAmount> menuShoppingItemsFor(DateTime target) =>
      menuShoppingIngredients(visibleMenuEvents, target);
  List<IngredientAmount> get menuShoppingItems => menuShoppingItemsFor(week);
  Map<(String, String), double> menuAmountsFor(DateTime target) => {
    for (final item in menuShoppingItemsFor(target))
      (item.ingredientId, item.unit): item.quantity,
  };
  Map<(String, String), double> get menuCheckedAmounts => menuAmountsFor(week);
  Future<String?> commitMenus(List<MenuEvent> next) async {
    if (menuBusy ||
        activeHouseholdId != null ||
        cloudOffline ||
        menuLoadError != null ||
        (accountConnected &&
            (!accountReady || accountLoading || accountError != null))) {
      return menuLoadError ??
          'Menüs können gerade nicht gespeichert werden. Bitte prüfe deinen privaten Bereich und die Verbindung.';
    }
    if (!await flushAccountData() || !mounted) {
      return 'Bitte lade deinen Kontostand erneut.';
    }
    final owner = widget.user?.id;
    final before = [...menuEvents];
    final snapshot = {
      ...preferencesData(),
      'menuEvents': next.map((e) => e.toJson()).toList(),
    };
    updatePlanning(() => menuBusy = true);
    try {
      if (accountConnected) {
        final revision = await accountRepository!.save(
          snapshot,
          personalRevision,
        );
        if (!mounted || owner != widget.user?.id) {
          return 'Das Konto wurde gewechselt.';
        }
        personalRevision = revision;
        personalCloudData = copyAccountData(snapshot);
      } else {
        // Guest menus become visible only after a durable local write succeeds.
        await writeSessionDurable(preferencesKey, jsonEncode(snapshot));
      }
      if (!mounted || owner != widget.user?.id) {
        return 'Das Konto wurde gewechselt.';
      }
      final changed = changedMenuIngredients(before, next, week);
      updatePlanning(() {
        menuEvents
          ..clear()
          ..addAll(next);
        checked.removeAll(changed);
      });
      writeSession(preferencesKey, jsonEncode(snapshot));
      if (accountConnected) await cacheAccountState();
      return null;
    } catch (error) {
      // Keep the editor and its local draft. A timeout may already have saved;
      // use the existing account-conflict workflow before another attempt.
      if (accountConnected && mounted) {
        updatePlanning(() => accountError = accountFailure(error));
      }
      return accountConnected
          ? accountFailure(error)
          : 'Das Menü konnte nicht auf diesem Gerät gespeichert werden. Bitte prüfe den Gerätespeicher.';
    } finally {
      if (mounted) updatePlanning(() => menuBusy = false);
    }
  }

  Future<String?> saveMenu(MenuEvent event) async {
    final problem = event.validation(
      forConfirmation: event.confirmed,
      allowed: basicMenuRecipe,
      allowedForGuests: menuRecipeForGuests,
    );
    if (problem != null) return problem;
    return activeHouseholdId == null
        ? commitMenus([...menuEvents.where((e) => e.id != event.id), event])
        : commitSharedMenu(event);
  }

  Future<String?> deleteMenu(String id) async {
    final error = activeHouseholdId == null
        ? await commitMenus(menuEvents.where((e) => e.id != id).toList())
        : await deleteSharedMenu(id);
    if (error == null) {
      try {
        await LocalStore.instance.write(
          '${menuDraftScopePrefix(menuDraftPrefix)}$id',
          null,
        );
        await LocalStore.instance.write(
          '${menuDraftScopePrefix(menuCookingPrefix)}$id',
          null,
        );
        await LocalStore.instance.write('$menuLeftoverPrefix$id', null);
      } catch (_) {
        /* Saved state is authoritative. */
      }
    }
    return error;
  }

  Future<void> openMenus() async {
    if (promptGuest(AppSection.plan)) return;
    if (menuBusy || loading || saving || accountLoading) return;
    if (activeHouseholdId != null && !cloudOffline && !sharedMenusReady) {
      await loadSharedMenuEvents();
    }
    if (!mounted) return;
    if (activeHouseholdId != null && sharedMenuError != null) {
      final private = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Gemeinsame Menüs'),
          content: Text(sharedMenuError!),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Schließen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Zum privaten Bereich'),
            ),
          ],
        ),
      );
      if (private != true || !mounted || cloudOffline) return;
      await chooseAccountScope(null);
      if (!mounted || activeHouseholdId != null) return;
    }
    if (activeHouseholdId == null && menuLoadError != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(menuLoadError!)));
      return;
    }
    final owner = widget.user?.id, scope = offlineScope;
    final route = MaterialPageRoute<DateTime>(
      builder: (_) => MenuEventsPage(
        initial: [...visibleMenuEvents],
        initialDate: DateTime(week.year, week.month, week.day + selectedDay),
        catalog: [...recipes, if (widget.isDemo) ...menuDemoRecipes],
        storagePrefix: menuDraftScopePrefix(menuDraftPrefix),
        cookingStoragePrefix: menuDraftScopePrefix(menuCookingPrefix),
        leftoverStoragePrefix: menuLeftoverPrefix,
        ledger: {...shoppingPurchaseLedger},
        templates: [...menuTemplates],
        costEstimates: {...recipeCostEstimates},
        members: menuMembers,
        scopeLabel: activeHousehold?.name ?? 'Privat',
        host: MenuGuest(
          id: 'host',
          name: 'Du',
          diet:
              activeHouseholdId == null &&
                  {'Ohne Einschränkung', ...planningDiets}.contains(diet)
              ? diet
              : 'Ohne Einschränkung',
          exclusions: activeHouseholdId == null
              ? {...exclusions, ...personalExclusions}
              : {},
        ),
        allowRecipe: basicMenuRecipe,
        allowForGuests: menuRecipeForGuests,
        onSave: saveMenu,
        onDelete: deleteMenu,
        onSaveTemplate: (template) => saveMenuTemplates([
          ...menuTemplates.where((t) => t.id != template.id),
          template,
        ]),
        onDeleteTemplate: (id) =>
            saveMenuTemplates(menuTemplates.where((t) => t.id != id).toList()),
        onShare: activeHouseholdId == null && accountConnected
            ? shareMenu
            : null,
        onLeftovers: transferMenuLeftovers,
        onSwitchPrivate: activeHouseholdId == null
            ? null
            : () async {
                Navigator.of(context).pop();
                await chooseAccountScope(null);
                if (mounted && activeHouseholdId == null) await openMenus();
              },
        onRefresh: activeHouseholdId == null
            ? null
            : () async {
                await loadSharedMenuEvents();
                if (sharedMenuError != null) throw StateError(sharedMenuError!);
                return [...sharedMenuEvents];
              },
        pantry: pantry.map((p) => Map<String, dynamic>.from(p)).toList(),
        readOnly:
            readOnlyPlanning ||
            (accountConnected && (!accountReady || accountError != null)),
      ),
    );
    final subscription = widget.client?.auth.onAuthStateChange.listen((event) {
      if (event.session?.user.id != owner && route.isActive) {
        final navigator = route.navigator;
        navigator?.popUntil((r) => r == route);
        if (route.isActive) navigator?.removeRoute(route);
      }
    });
    DateTime? shoppingDate;
    try {
      shoppingDate = await Navigator.of(context).push(route);
    } finally {
      await subscription?.cancel();
    }
    if (!mounted ||
        owner != widget.user?.id ||
        scope != offlineScope ||
        shoppingDate == null) {
      return;
    }
    final target = mondayOf(shoppingDate);
    if (dateKey(target) != dateKey(week)) {
      final delta =
          DateTime.utc(
            target.year,
            target.month,
            target.day,
          ).difference(DateTime.utc(week.year, week.month, week.day)).inDays ~/
          7;
      await changeWeek(delta);
      if (!mounted || dateKey(week) != dateKey(target)) return;
    }
    selectTab(AppSection.shopping);
  }

  Widget guestMenusEntry() => Card(
    child: ListTile(
      key: const ValueKey('guest-menus-entry'),
      leading: const CircleAvatar(
        backgroundColor: AppColors.softGreen,
        child: Icon(Icons.celebration_outlined, color: AppColors.sage),
      ),
      title: const Text('Gäste & Menüs'),
      subtitle: Text(
        activeHouseholdId != null
            ? 'Gemeinsam planen · ${activeHousehold!.name}'
            : menuLoadError != null
            ? 'Ein Menü konnte nicht geladen werden – bitte Kontostand prüfen'
            : menusThisWeek.isEmpty
            ? 'Besuch planen · Gäste, drei Gänge und Einkauf'
            : '${menusThisWeek.length} ${menusThisWeek.length == 1 ? 'Menü' : 'Menüs'} in dieser Woche · Privat',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: menuBusy || loading || saving || accountLoading ? null : openMenus,
    ),
  );

  List<Widget> guestMenuWeekCards() => [
    for (final event in menusThisWeek)
      Card(
        child: ListTile(
          leading: const Icon(Icons.restaurant_menu),
          title: Text(event.title),
          subtitle: Text(
            '${_PlanningPageState.days[event.date.weekday - 1]} · ${event.timeLabel} Uhr · ${event.guests.length} Personen · ${event.confirmed ? 'Bestätigt' : 'Entwurf'}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: openMenus,
        ),
      ),
  ];

  Map<String, dynamic> menuDraftExport() {
    final result = <String, dynamic>{};
    for (final key in LocalStore.instance.keys.where(
      (k) => k.startsWith(menuDraftPrefix),
    )) {
      try {
        result[key.substring(menuDraftPrefix.length)] = jsonDecode(
          LocalStore.instance.read(key)!,
        );
      } catch (_) {
        /* Damaged drafts do not block the rest of the export. */
      }
    }
    return result;
  }

  Map<String, dynamic> menuCookingExport() {
    final result = <String, dynamic>{};
    for (final key in LocalStore.instance.keys.where(
      (key) => key.startsWith(menuCookingPrefix),
    )) {
      try {
        result[key.substring(menuCookingPrefix.length)] = jsonDecode(
          LocalStore.instance.read(key)!,
        );
      } catch (_) {
        /* A damaged timer must not prevent the account export. */
      }
    }
    return result;
  }
}
