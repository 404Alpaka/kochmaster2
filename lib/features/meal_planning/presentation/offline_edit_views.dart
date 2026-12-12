part of 'planning_page.dart';

extension _OfflineEditViews on _PlanningPageState {
  bool get offlineEditsAvailable =>
      cloudOffline &&
      accountReady &&
      !readOnlyShared &&
      offlineCache.readAccount() != null;
  bool get readOnlyPlanEdits =>
      readOnlyShared || (cloudOffline && !offlineEditsAvailable);

  Future<void> saveOfflinePreferences(Map<String, dynamic> snapshot) async {
    if (!offlineEditsAvailable) {
      offlineEditMessage();
      return;
    }
    final scope = offlineScope;
    final earlier = offlineCache.readAccountEdit(scope);
    final edit = {
      'basePersonal':
          earlier?['basePersonal'] ?? copyAccountData(personalCloudData),
      'baseShared': earlier?['baseShared'] ?? copyAccountData(lastSharedData),
      'localPersonal': privateAccountData(
        snapshot,
        personalCloudData,
        householdActive: activeHouseholdId != null,
      ),
      'localShared': activeHouseholdId == null
          ? <String, dynamic>{}
          : sharedAccountData(snapshot),
    };
    updatePlanning(() => accountPending++);
    try {
      await offlineCache.saveAccountEdit(scope, edit);
      if (mounted) {
        updatePlanning(
          () => offlineNotice = 'Deine Änderungen sind lokal gespeichert und warten auf den Abgleich.',
        );
      }
    } catch (_) {
      if (mounted) {
        updatePlanning(
          () => accountError = 'Die Offline-Änderung konnte nicht dauerhaft gespeichert werden. Bitte Gerätespeicher prüfen.',
        );
      }
    } finally {
      if (mounted) updatePlanning(() => accountPending--);
    }
  }

  String offlineConflictLabel(String path) {
    final field = path.split('.').first;
    const labels = {
      'pantry': 'Vorrat',
      'weekTemplates': 'Wochenvorlagen',
      'receiptExpenses': 'Bonbeträge',
      'budget': 'Budget',
      'servings': 'Personenzahl',
    };
    var title = labels[field] ?? 'Deine Einstellungen';
    if (path.startsWith('pantry.')) {
      try {
        title =
            (jsonDecode(
                  path.substring(path.indexOf('['), path.lastIndexOf(']') + 1),
                ) as List)[1]
                as String;
      } catch (_) {
        /* Legacy stock keeps a general label. */
      }
    }
    return title;
  }

  String offlineValueLabel(dynamic value) {
    if (value == null) return 'Entfernt';
    if (value is bool) return value ? 'Aktiviert' : 'Deaktiviert';
    if (value is Map) {
      return '${value['name'] ?? ''} ${value['amount'] ?? ''}'.trim();
    }
    if (value is List) return value.map(offlineValueLabel).join(', ');
    return '$value';
  }

  Future<Map<String, bool>?> chooseOfflineDataConflicts(
    HouseholdDataConflict conflict,
  ) async {
    final choices = <String, bool>{};
    return showDialog<Map<String, bool>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AlertDialog(
          title: const Text('Offline-Änderungen vergleichen'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Diese Angaben wurden auf diesem Gerät und in der Cloud geändert. Wähle je Angabe den gewünschten Stand. Andere Änderungen bleiben erhalten.',
                  ),
                  for (final path in conflict.paths) ...[
                    Text(
                      offlineConflictLabel(path),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    RadioGroup<bool>(
                      groupValue: choices[path],
                      onChanged: (value) =>
                          change(() => choices[path] = value!),
                      child: Column(
                        children: [
                          RadioListTile<bool>(
                            value: true,
                            title: const Text('Dieses Gerät'),
                            subtitle: Text(
                              offlineValueLabel(conflict.values[path]?.$1),
                            ),
                          ),
                          RadioListTile<bool>(
                            value: false,
                            title: const Text('Cloud'),
                            subtitle: Text(
                              offlineValueLabel(conflict.values[path]?.$2),
                            ),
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
              onPressed: () => Navigator.pop(context),
              child: const Text('Später'),
            ),
            FilledButton(
              onPressed: choices.length == conflict.paths.length
                  ? () => Navigator.pop(context, choices)
                  : null,
              child: const Text('Auswahl abgleichen'),
            ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> mergeOfflineDocument(
    Map<String, dynamic> base,
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) async {
    try {
      return mergeHouseholdData(base, local, remote);
    } on HouseholdDataConflict catch (conflict) {
      final choices = await chooseOfflineDataConflicts(conflict);
      return choices == null
          ? null
          : mergeHouseholdData(base, local, remote, localChoices: choices);
    }
  }

  Future<void> syncOfflinePreferences() async {
    final scope = offlineScope;
    final edit = offlineCache.readAccountEdit(scope);
    if (edit == null) return;
    if (readOnlyShared) {
      offlineNotice = 'Lokale Änderungen bleiben erhalten. Zum Abgleichen fehlen aktuell Bearbeitungsrechte.';
      return;
    }
    Map<String, dynamic> map(String key) =>
        Map<String, dynamic>.from(edit[key] as Map);
    final personal = await mergeOfflineDocument(
      map('basePersonal'),
      map('localPersonal'),
      personalCloudData,
    );
    final shared = activeHouseholdId == null
        ? <String, dynamic>{}
        : await mergeOfflineDocument(
            map('baseShared'),
            map('localShared'),
            lastSharedData,
          );
    if (!mounted) return;
    if (personal == null || shared == null) {
      applyPreferences({
        ...preferencesData(),
        ...map('localPersonal'),
        if (activeHouseholdId != null) ...map('localShared'),
      });
      accountOffline = true;
      offlineNotice =
          'Nicht abgeglichene Änderungen bleiben auf diesem Gerät gespeichert.';
      return;
    }
    personalRevision = await accountRepository!.save(
      personal,
      personalRevision,
    );
    personalCloudData = copyAccountData(personal);
    if (activeHouseholdId != null) {
      sharedRevision = await householdRepository!.saveState(
        activeHouseholdId!,
        shared,
        sharedRevision,
      );
      lastSharedData = copyAccountData(
        householdRepository!.savedState(activeHouseholdId!)!.data,
      );
    }
    applyPreferences({
      ...defaultAccountData,
      ...personalCloudData,
      if (activeHouseholdId != null) ...lastSharedData,
    });
    await offlineCache.clearAccountEdit(scope);
    offlineNotice = 'Deine Offline-Änderungen wurden abgeglichen.';
  }

  Future<Map<int, bool>?> chooseOfflineWeekConflicts(
    HouseholdWeekConflict conflict,
  ) async {
    final choices = <int, bool>{};
    String meal(PlannedMeal? value) => value == null
        ? 'Freier Tag'
        : '${value.recipe.name} · ${value.servings} Portionen';
    return showDialog<Map<int, bool>>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AlertDialog(
          title: const Text('Offline-Wochenplan vergleichen'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final day in conflict.days) ...[
                    Text(_PlanningPageState.days[day]),
                    RadioGroup<bool>(
                      groupValue: choices[day],
                      onChanged: (value) => change(() => choices[day] = value!),
                      child: Column(
                        children: [
                          RadioListTile<bool>(
                            value: true,
                            title: const Text('Dieses Gerät'),
                            subtitle: Text(meal(conflict.local.meals[day])),
                          ),
                          RadioListTile<bool>(
                            value: false,
                            title: const Text('Cloud'),
                            subtitle: Text(meal(conflict.remote.meals[day])),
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
              onPressed: () => Navigator.pop(context),
              child: const Text('Später'),
            ),
            FilledButton(
              onPressed: choices.length == conflict.days.length
                  ? () => Navigator.pop(context, choices)
                  : null,
              child: const Text('Auswahl abgleichen'),
            ),
          ],
        ),
      ),
    );
  }
}
