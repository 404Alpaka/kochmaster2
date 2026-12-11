part of 'planning_page.dart';

extension _PantryOverviewViews on _PlanningPageState {
  Color get pantryUrgentSurface =>
      Theme.of(context).brightness == Brightness.dark
      ? AppColors.darkWarningBackground
      : AppColors.cream;
  Color get pantryUrgentInk => Theme.of(context).brightness == Brightness.dark
      ? AppColors.darkWarningText
      : AppColors.warningText;
  bool get pantryOverviewActive =>
      tab == 2 &&
      pantryPage == 0 &&
      cookingSession.page == 0 &&
      !readOnlyPlanEdits;

  bool get pantryActionsBlocked =>
      readOnlyPlanEdits ||
      accountLoading ||
      (accountConnected && (!accountReady || accountError != null));

  Widget pantryListDock() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: Padding(
        key: const ValueKey('pantry-list-dock'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey('pantry-add-item'),
                onPressed: pantryActionsBlocked ? null : addPantryItem,
                icon: const Icon(Icons.add, size: 20),
                label: const Text(
                  'Artikel hinzufügen',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.outlined(
              tooltip: 'Vorrat hinzufügen',
              onPressed: pantryActionsBlocked || cloudOffline
                  ? null
                  : showPantryCapture,
              style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              icon: const Icon(Icons.more_horiz),
            ),
          ],
        ),
      ),
    ),
  );

  String pantryStorage(Map<String, dynamic> item) {
    final location = item['location'] as String?;
    return location == null || location.trim().isEmpty ? 'Trocken' : location;
  }

  IconData pantryStorageIcon(String location) => switch (location) {
    'Kühlschrank' => Icons.kitchen_outlined,
    'Gefrierfach' => Icons.ac_unit_outlined,
    'Gekocht' => Icons.restaurant_outlined,
    _ => Icons.inventory_2_outlined,
  };

  String pantryExpiryBadge(Map<String, dynamic> item) {
    final days = daysUntilDue(item);
    if (days == null) return 'Datum ergänzen';
    if (days < 0) return 'Datum prüfen';
    if (days == 0) return 'Heute prüfen';
    if (days == 1) return 'Morgen';
    if (days <= 2) return '$days Tage';
    return dueLabel(item);
  }

  Future<void> changePantryAmount(Map<String, dynamic> item) async {
    if (pantryActionsBlocked) return;
    var amount = item['amount'] as String? ?? '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Menge ändern'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item['name'] as String),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('pantry-amount-input'),
                  initialValue: amount,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Neue Menge, z. B. 250 g',
                  ),
                  onChanged: (value) => amount = value,
                  validator: (value) => parseQuantity(value) == null
                      ? 'Bitte eine positive Menge eingeben, z. B. 250 g.'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, amount.trim());
              }
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (!mounted ||
        result == null ||
        pantryActionsBlocked ||
        !pantry.contains(item)) {
      return;
    }
    update(() => item['amount'] = result);
    savePreferences();
  }

  void consumePantryItem(Map<String, dynamic> item) {
    if (pantryActionsBlocked) return;
    final index = pantry.indexOf(item);
    if (index < 0) return;
    update(() => pantry.removeAt(index));
    savePreferences();
    final scope = activeHouseholdId;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        content: Text('${item['name']} als verbraucht markiert.'),
        action: SnackBarAction(
          label: 'Rückgängig',
          onPressed: () {
            if (!mounted ||
                pantryActionsBlocked ||
                activeHouseholdId != scope ||
                pantry.contains(item)) {
              return;
            }
            update(() => pantry.insert(index.clamp(0, pantry.length), item));
            savePreferences();
          },
        ),
      ),
    );
  }

  Widget pantryProductTile(
    Map<String, dynamic> item, {
    bool showLocation = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final urgent = daysUntilDue(item) != null && daysUntilDue(item)! <= 2;
    final name = item['name'] as String;
    final amount = Tooltip(
      message: 'Menge ändern: $name',
      child: OutlinedButton.icon(
        onPressed: pantryActionsBlocked ? null : () => changePantryAmount(item),
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          side: BorderSide(color: colors.outlineVariant),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        ),
        icon: Icon(Icons.edit_outlined, size: 15, color: colors.primary),
        label: Text(
          item['amount'] as String? ?? '',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final title = InkWell(
                onTap: pantryActionsBlocked
                    ? null
                    : () => editPantryProduct(item: item),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
              if (constraints.maxWidth >= 290 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 18) {
                return Row(
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 8),
                    amount,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, amount],
              );
            },
          ),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: ShapeDecoration(
                  color: urgent ? pantryUrgentSurface : colors.primaryContainer,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  pantryExpiryBadge(item),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: urgent ? pantryUrgentInk : colors.primary,
                  ),
                ),
              ),
              if (showLocation)
                Text(pantryStorage(item), style: muted.copyWith(fontSize: 12)),
              TextButton.icon(
                onPressed: pantryActionsBlocked
                    ? null
                    : () => consumePantryItem(item),
                icon: const Icon(Icons.check, size: 17),
                label: const Text('Verbraucht'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void openPantryRecipes() => update(() {
    pantrySuggestionPortions = servings;
    pantryPage = 6;
  });

  void showPantryReminderSettings() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SwitchListTile(
            title: const Text('An bald ablaufende Vorräte erinnern'),
            subtitle: Text(
              kIsWeb
                  ? 'Beim Öffnen der App auf diesem Gerät. Bei geschlossener Web-App werden keine Erinnerungen gesendet.'
                  : 'Morgens ab 9 Uhr, ab zwei Tagen vor dem eingetragenen Datum.',
            ),
            value: pantryRemindersEnabled,
            onChanged: (value) async {
              await togglePantryReminders(value);
              if (context.mounted) refresh(() {});
            },
          ),
        ),
      ),
    ),
  );

  Widget pantryStorageCard(String location, List<Map<String, dynamic>> items) =>
      Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
              leading: homeIconBadge(pantryStorageIcon(location)),
              title: Text(
                location,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              trailing: Text('${items.length}', style: muted),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              pantryProductTile(items[i]),
            ],
          ],
        ),
      );

  List<Widget> pantryView() {
    final colors = Theme.of(context).colorScheme;
    final empty = pantry.isEmpty && preparedMeals.isEmpty;
    final visible = pantry
        .where(
          (item) =>
              pantryFilter == 'Alle' || pantryStorage(item) == pantryFilter,
        )
        .toList();
    final urgent =
        visible
            .where(
              (item) => daysUntilDue(item) != null && daysUntilDue(item)! <= 2,
            )
            .toList()
          ..sort((a, b) => daysUntilDue(a)!.compareTo(daysUntilDue(b)!));
    final normal = visible.where((item) => !urgent.contains(item)).toList();
    final locations = <String>{
      'Kühlschrank',
      'Gefrierfach',
      'Trocken',
      ...normal.map(pantryStorage),
    };
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              'Dein Vorrat',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontSize: 32,
                height: 1.15,
                letterSpacing: -0.7,
              ),
            ),
          ),
          IconButton.outlined(
            tooltip: 'Haltbarkeit & Erinnerungen',
            onPressed: showPantryReminderSettings,
            style: IconButton.styleFrom(
              side: BorderSide(color: colors.outlineVariant),
            ),
            icon: const Icon(Icons.notifications_none_outlined, size: 20),
          ),
        ],
      ),
      gap(4),
      Text(
        empty
            ? 'Weniger wegwerfen. Mehr draus machen.'
            : '${pantry.length} Lebensmittel${preparedMeals.isEmpty ? '' : ' · ${preparedMeals.length} gekocht'}',
        style: muted,
      ),
      gap(16),
      if (urgent.isNotEmpty) ...[
        Card(
          key: const ValueKey('pantry-urgent'),
          color: pantryUrgentSurface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Row(
                  children: [
                    Icon(Icons.schedule_outlined, color: pantryUrgentInk),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Bald verbrauchen',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(color: pantryUrgentInk),
                      ),
                    ),
                    Text(
                      '${urgent.length}',
                      style: TextStyle(color: pantryUrgentInk),
                    ),
                  ],
                ),
              ),
              for (final item in urgent.take(
                pantryShowAllUrgent ? urgent.length : 3,
              ))
                pantryProductTile(item, showLocation: true),
              if (urgent.length > 3)
                TextButton(
                  onPressed: () =>
                      update(() => pantryShowAllUrgent = !pantryShowAllUrgent),
                  child: Text(
                    pantryShowAllUrgent
                        ? 'Weniger anzeigen'
                        : 'Weitere ${urgent.length - 3} anzeigen',
                  ),
                ),
            ],
          ),
        ),
      ],
      Card(
        color: colors.primaryContainer,
        child: ListTile(
          key: const ValueKey('pantry-cook'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 10,
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.restaurant_menu_outlined,
              color: colors.primary,
              size: 20,
            ),
          ),
          title: Text(
            'Was kann ich kochen?',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontSize: 19,
              color: colors.onPrimaryContainer,
            ),
          ),
          subtitle: const Text('Passende Rezepte aus deinem Vorrat.'),
          trailing: const Icon(Icons.chevron_right, size: 20),
          onTap: openPantryRecipes,
        ),
      ),
      if (empty) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                emptyPantryIllustration(),
                gap(20),
                Text(
                  'Dein Vorrat ist noch leer',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                gap(8),
                Text(
                  'Ergänze deine Lebensmittel. Danach siehst du, was bald verbraucht werden sollte und was du damit kochen kannst.',
                  textAlign: TextAlign.center,
                  style: muted,
                ),
                gap(12),
                TextButton.icon(
                  onPressed: showPantryCapture,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Bon scannen oder importieren'),
                ),
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: startReceiptDemo,
          child: const Text('Beispiel-Bon ausprobieren'),
        ),
      ] else ...[
        gap(4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final label in [
              'Alle',
              'Kühlschrank',
              'Gefrierfach',
              'Trocken',
              'Gekocht',
            ])
              ChoiceChip(
                label: Text(label),
                selected: pantryFilter == label,
                showCheckmark: false,
                labelStyle: TextStyle(
                  fontWeight: pantryFilter == label
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: pantryFilter == label
                      ? colors.surface
                      : colors.onSurface,
                ),
                onSelected: (_) => update(() => pantryFilter = label),
              ),
          ],
        ),
        gap(16),
        for (final location in locations)
          if (normal.any((item) => pantryStorage(item) == location))
            pantryStorageCard(
              location,
              normal.where((item) => pantryStorage(item) == location).toList(),
            ),
        if ((pantryFilter == 'Alle' || pantryFilter == 'Gekocht') &&
            preparedMeals.isNotEmpty)
          Card(
            child: Column(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                  leading: homeIconBadge(pantryStorageIcon('Gekocht')),
                  title: Text(
                    'Gekocht',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  trailing: Text('${preparedMeals.length}', style: muted),
                ),
                for (final meal in preparedMeals)
                  ListTile(
                    title: Text(meal['name'] as String),
                    subtitle: Text(
                      '${meal['portions']} Portionen · ${meal['location']}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: openPreparedMeals,
                  ),
              ],
            ),
          ),
        if (visible.isEmpty &&
            (pantryFilter != 'Alle' && pantryFilter != 'Gekocht' ||
                preparedMeals.isEmpty))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'Hier ist noch Platz. Füge neue Vorräte hinzu.',
              style: muted,
            ),
          ),
      ],
    ];
  }

  Widget pantryRecipeCard(PantryRecipeMatch match) {
    final colors = Theme.of(context).colorScheme;
    final missing = match.matches
        .where((item) => item.state != PantryIngredientState.full)
        .toList();
    void showRecipe() {
      detailServings = pantrySuggestionPortions;
      details(match.recipe);
      pantryPage = 0;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              match.recipe.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            gap(4),
            Text(
              '${match.recipe.minutes} Min. · ${match.portions} Portionen',
              style: muted,
            ),
            gap(10),
            Text(
              missing.isEmpty
                  ? 'Alle Zutaten vorhanden'
                  : '${match.requiredCount - missing.length} von ${match.requiredCount} Zutaten vollständig da',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: colors.primary,
              ),
            ),
            if (missing.isNotEmpty) ...[
              gap(8),
              Text(
                'Das fehlt noch:',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final item in missing)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    '${amountLabel(item.missingQuantity, item.unit)} ${item.ingredient.name}${item.state == PantryIngredientState.partial ? ' · ${amountLabel(item.availableQuantity, item.unit)} vorhanden' : ''}',
                    style: muted,
                  ),
                ),
              gap(12),
              OutlinedButton(
                onPressed: pantryActionsBlocked
                    ? null
                    : () => addMissingIngredients(match),
                child: const Text(
                  'Fehlende Zutaten zur Einkaufsliste',
                  textAlign: TextAlign.center,
                ),
              ),
            ] else ...[
              gap(12),
              FilledButton.icon(
                onPressed: () =>
                    openCooking(match.recipe, portions: match.portions),
                icon: const Icon(Icons.restaurant_outlined, size: 20),
                label: const Text('Jetzt kochen'),
              ),
            ],
            TextButton(
              onPressed: showRecipe,
              child: const Text('Rezept ansehen'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> pantryRecipeSuggestionsView() {
    final matches = pantryRecipeMatches();
    return [
      proposalBack('Zurück zum Vorrat', () => update(() => pantryPage = 0)),
      gap(14),
      title('Damit kannst du kochen'),
      gap(8),
      Text(
        'Mengen für deine Portionen geprüft. Fehlende Zutaten siehst du direkt beim Rezept.',
        style: muted,
      ),
      if (pantry.isEmpty) ...[
        gap(18),
        surveyCard(
          'Noch keine Zutaten erfasst',
          'Füge Lebensmittel hinzu, um passende Rezepte zu berechnen.',
          color: Theme.of(context).colorScheme.primaryContainer,
        ),
      ] else ...[
        gap(16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$pantrySuggestionPortions Personen',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Weniger Portionen',
                      onPressed: pantrySuggestionPortions > 1
                          ? () => update(() => pantrySuggestionPortions--)
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    IconButton(
                      tooltip: 'Mehr Portionen',
                      onPressed: pantrySuggestionPortions < 30
                          ? () => update(() => pantrySuggestionPortions++)
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                gap(8),
                DropdownButtonFormField<int>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: pantrySuggestionMaxMinutes,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Maximale Zubereitungszeit',
                  ),
                  items: [
                    for (final value in [0, 15, 30, 45, 60])
                      DropdownMenuItem(
                        value: value,
                        child: Text(
                          value == 0 ? 'Alle Zeiten' : 'Bis $value Minuten',
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      update(() => pantrySuggestionMaxMinutes = value ?? 0),
                ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 8,
          children: [
            for (final entry in const [
              (0, 'Alle Vorschläge'),
              (1, 'Sofort kochbar'),
              (2, 'Maximal 2 Zutaten fehlen'),
            ])
              FilterChip(
                label: Text(entry.$2),
                selected: pantrySuggestionFilter == entry.$1,
                onSelected: (_) =>
                    update(() => pantrySuggestionFilter = entry.$1),
              ),
          ],
        ),
        gap(16),
        if (matches.isEmpty)
          surveyCard(
            'Keine passenden Rezepte',
            'Passe die Filter an oder ergänze weitere Vorräte.',
            color: Theme.of(context).colorScheme.primaryContainer,
          ),
        for (final group in PantryRecipeGroup.values)
          if (matches.any((match) => match.group == group)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(switch (group) {
                PantryRecipeGroup.cookable => 'Direkt aus deinem Vorrat',
                PantryRecipeGroup.nearly => 'Fast alles da',
                PantryRecipeGroup.other => 'Weitere Ideen',
              }, style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final match in matches.where((match) => match.group == group))
              pantryRecipeCard(match),
          ],
      ],
    ];
  }
}
