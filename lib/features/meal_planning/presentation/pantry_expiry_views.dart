part of 'planning_page.dart';

extension _PantryExpiryViews on _PlanningPageState {
  Future<void> changeExpiry(Map<String, dynamic> item) async {
    if (pantryActionsBlocked) return;
    final scope = reminderScope;
    final previous = item['expires'];
    final today = pantryToday;
    final suggestion = suggestedStockDate(
      item,
      receiptArchive.where((r) => r.scope == offlineScope),
    );
    final initial =
        DateTime.tryParse(previous as String? ?? '') ?? suggestion ?? today;
    final value = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(PantryItem.fromJson(item).name),
                subtitle: Text(
                  suggestion == null
                      ? 'Übernimm das Datum von der Verpackung.'
                      : 'Schätzung aus früheren Einkäufen · ${displayDate(suggestion)}. Bitte mit der Verpackung abgleichen.',
                ),
              ),
              for (final days in [0, 1, 2, 3, 7])
                ListTile(
                  title: Text(switch (days) {
                    0 => 'Heute',
                    1 => 'Morgen',
                    _ => 'In $days Tagen',
                  }),
                  trailing: Text(
                    displayDate(
                      DateTime(today.year, today.month, today.day + days),
                    ),
                  ),
                  onTap: () => Navigator.pop(
                    sheet,
                    dateKey(
                      DateTime(today.year, today.month, today.day + days),
                    ),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: const Text('Datum wählen'),
                onTap: () async {
                  final date = await showDatePicker(
                    context: sheet,
                    initialDate: initial.year >= 2000 && initial.year <= 2100
                        ? initial
                        : today,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100, 12, 31),
                  );
                  if (date != null && sheet.mounted) {
                    Navigator.pop(sheet, dateKey(date));
                  }
                },
              ),
              if (previous != null)
                ListTile(
                  leading: const Icon(Icons.clear),
                  title: const Text('Datum entfernen'),
                  onTap: () => Navigator.pop(sheet, ''),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted ||
        value == null ||
        value == previous ||
        scope != reminderScope ||
        pantryActionsBlocked ||
        !pantry.contains(item) ||
        item['expires'] != previous) {
      return;
    }
    updateUi(() => item['expires'] = value.isEmpty ? null : value);
    savePreferences();
  }

  List<Widget> pantryExpiryView() {
    final today = pantryToday;
    final groups = <ExpiryGroup, List<(Map<String, dynamic>, int)>>{};
    for (final item in pantry) {
      final days = PantryItem.fromJson(item).daysUntilDue(today);
      (groups[ExpiryGroup.fromDays(days)] ??= []).add((item, days ?? 0));
    }
    for (final group in groups.values) {
      group.sort((a, b) => a.$2.compareTo(b.$2));
    }
    return [
      proposalBack(
        'Zurück zum Vorrat',
        () => updateUi(() => pantryPage = PantryScreen.overview),
      ),
      gap(12),
      title('Haltbarkeit'),
      Text('Tippe auf einen Artikel, um sein Datum zu ändern.', style: muted),
      gap(8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: showPantryReminderSettings,
            icon: const Icon(Icons.notifications_none),
            label: const Text('Erinnerungen'),
          ),
          if (!readOnlyPlanEdits &&
              (groups.containsKey(ExpiryGroup.today) ||
                  groups.containsKey(ExpiryGroup.soon)))
            FilledButton.icon(
              onPressed: () => openPantryRecipes(urgent: true),
              icon: const Icon(Icons.eco_outlined),
              label: const Text('Resteverwertung'),
            ),
        ],
      ),
      if (pantry.isEmpty)
        const ListTile(title: Text('Noch keine Vorratsartikel')),
      for (final group in ExpiryGroup.values)
        if (groups.containsKey(group)) ...[
          gap(18),
          homeSection('${group.label} · ${groups[group]!.length}'),
          gap(6),
          Card(
            child: Column(
              children: [
                for (final (item, days) in groups[group]!)
                  ListTile(
                    enabled: !pantryActionsBlocked,
                    onTap: () => changeExpiry(item),
                    title: Text(item['name'] as String? ?? 'Lebensmittel'),
                    subtitle: Text(
                      [
                        if (item['amount'] != null) item['amount'],
                        pantryStorage(item),
                        if (group != ExpiryGroup.missing)
                          displayDate(
                            DateTime(today.year, today.month, today.day + days),
                          ),
                      ].join(' · '),
                    ),
                    trailing: Icon(
                      group == ExpiryGroup.missing
                          ? Icons.add
                          : Icons.edit_calendar_outlined,
                      color: days <= 0 && group != ExpiryGroup.missing
                          ? pantryUrgentInk
                          : homeGreen,
                    ),
                  ),
              ],
            ),
          ),
        ],
    ];
  }
}
