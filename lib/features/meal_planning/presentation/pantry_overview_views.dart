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
      tab == AppSection.pantry &&
      pantryPage == PantryScreen.overview &&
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
        child: Align(
          alignment: Alignment.centerRight,
          heightFactor: 1,
          child: IconButton.filled(
            key: const ValueKey('pantry-add-item'),
            tooltip: 'Vorrat hinzufügen',
            onPressed: pantryActionsBlocked
                ? null
                : cloudOffline
                ? addPantryItem
                : showPantryCapture,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(48),
              shape: const CircleBorder(),
            ),
            icon: const Icon(Icons.add),
          ),
        ),
      ),
    ),
  );

  String pantryStorage(Map<String, dynamic> item) {
    return PantryItem.fromJson(item).storage;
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
    updateUi(() => item['amount'] = result);
    savePreferences();
  }

  void consumePantryItem(Map<String, dynamic> item) {
    if (pantryActionsBlocked) return;
    final index = pantry.indexOf(item);
    if (index < 0) return;
    updateUi(() => pantry.removeAt(index));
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
            updateUi(() => pantry.insert(index.clamp(0, pantry.length), item));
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

  void openPantryRecipes({bool urgent = false}) {
    if (promptGuest(AppSection.pantry)) return;
    if (!mounted || readOnlyPlanEdits) return;
    if (tab != AppSection.pantry) selectTab(AppSection.pantry);
    updateUi(() {
      pantrySuggestionPortions = servings;
      pantryUseLeftovers = urgent;
      pantrySuggestionFilter = urgent
          ? PantryCookingFilter.urgent
          : PantryCookingFilter.all;
      pantrySuggestionMaxMinutes = 0;
      pantryMaxExtraCents = null;
      preferredPantryItems.clear();
      pantryPage = PantryScreen.suggestions;
    });
  }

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

  Future<void> clearPantry() async {
    if (pantryActionsBlocked) return;
    final scope = (widget.user?.id, activeHouseholdId);
    String snapshot() => jsonEncode([pantry, preparedMeals]);
    final before = snapshot();
    final reserved = preparedMeals.where((m) => preparedReserved(m) > 0).length;
    final count = pantry.length + preparedMeals.length - reserved;
    if (count == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          scope.$2 == null
              ? 'Vorrat leeren?'
              : 'Gemeinsamen Vorrat für alle leeren?',
        ),
        content: Text(
          'Du entfernst ${pantry.length} Vorratsartikel und '
          '${preparedMeals.length - reserved} gekochte Mahlzeiten aus allen Lagerorten. '
          'Für den Wochenplan reservierte Mahlzeiten bleiben erhalten.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Vorrat leeren'),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirmed != true ||
        pantryActionsBlocked ||
        scope != (widget.user?.id, activeHouseholdId))
      return;
    if (snapshot() != before) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Der Vorrat hat sich geändert. Bitte erneut prüfen.'),
        ),
      );
      return;
    }
    updatePlanning(() {
      pantry.clear();
      preparedMeals.removeWhere((meal) => preparedReserved(meal) == 0);
      pantryFilter = 'Alle';
    });
    savePreferences();
  }

  List<Widget> pantryView() {
    final colors = Theme.of(context).colorScheme;
    final empty = pantry.isEmpty && preparedMeals.isEmpty;
    final matches = pantry.isEmpty ? null : pantryRecipeMatches(servings);
    final ideas = matches == null
        ? <PantryCookingIdea>[]
        : _tabs.ideas.read(matches, () => pantryCookingIdeas(matches));
    final ready = ideas.where((i) => i.match.immediatelyCookable).length;
    final best = ideas
        .where((i) => i.match.availableCount > 0 || i.match.withAlternatives)
        .firstOrNull
        ?.match;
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
          Expanded(child: kitchenHeading('Dein Vorrat')),
          if (empty && pantryOverviewActive && !cloudOffline)
            IconButton(
              tooltip: 'Weitere Vorratsoptionen',
              onPressed: pantryActionsBlocked ? null : showPantryCapture,
              icon: const Icon(Icons.more_horiz),
            ),
          IconButton(
            tooltip: 'Haltbarkeit verwalten',
            onPressed: () => updateUi(() => pantryPage = PantryScreen.expiry),
            icon: const Icon(Icons.calendar_month_outlined),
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
      if (!empty) ...[
        gap(4),
        Text(
          '${pantry.length} Lebensmittel${preparedMeals.isEmpty ? '' : ' · ${preparedMeals.length} gekocht'}',
          style: muted,
        ),
      ],
      gap(16),
      if (pantry.isNotEmpty)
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
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 19, color: colors.onPrimaryContainer),
            ),
            subtitle: Text(
              best == null
                  ? 'Passende Rezepte aus deinem Vorrat.'
                  : '$ready sofort kochbar · ${best.recipe.name}',
            ),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: openPantryRecipes,
          ),
        ),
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
                  onPressed: () => updateUi(
                    () => pantryShowAllUrgent = !pantryShowAllUrgent,
                  ),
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
      if (empty) ...[
        gap(20),
        emptyKitchenView(
          image: 'assets/images/zutio-pantry.png',
          heading: 'Was hast du zu Hause?',
          description:
              'Scanne deinen Bon und finde Rezepte mit deinen Zutaten.',
          action: 'Kassenbon scannen',
          icon: Icons.receipt_long_outlined,
          onAction: pantryActionsBlocked || cloudOffline
              ? null
              : receiptCaptureInfo,
          secondary: 'Artikel manuell hinzufügen',
          onSecondary: pantryActionsBlocked ? null : addPantryItem,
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
                onSelected: (_) => updateUi(() => pantryFilter = label),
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
                    title: Text(meal.name),
                    subtitle: Text(
                      '${meal.portions} Portionen · ${meal.location}',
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
        if (!readOnlyPlanEdits &&
            (pantry.isNotEmpty ||
                preparedMeals.any((m) => preparedReserved(m) == 0))) ...[
          gap(20),
          FilledButton.icon(
            onPressed: pantryActionsBlocked ? null : clearPantry,
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Vorrat leeren'),
          ),
        ],
      ],
    ];
  }

  Widget pantryRecipeCard(PantryCookingIdea idea) {
    final match = idea.match;
    final colors = Theme.of(context).colorScheme;
    final missing = match.matches
        .where((item) => item.state != PantryIngredientState.full)
        .toList();
    void showRecipe() {
      details(match.recipe);
      updateUi(() => detailServings = match.portions);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (recipeImageSource(match.recipe) != null) ...[
                  InkWell(
                    onTap: showRecipe,
                    child: SizedBox(
                      width: 74,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: recipePhoto(match.recipe, height: 70),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    match.recipe.name,
                    style: homeText(18, weight: FontWeight.w700),
                  ),
                ),
                recipeHeartButton(match.recipe),
              ],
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
            if (match.dueSoon.isNotEmpty) ...[
              gap(6),
              Text(
                pantryUseLeftovers
                    ? (match.dueSoon.entries.toList()
                            ..sort((a, b) => a.value.compareTo(b.value)))
                          .map(
                            (e) =>
                                '${e.key} · ${switch (e.value) {
                                  0 => "heute",
                                  1 => "morgen",
                                  _ => "in ${e.value} Tagen",
                                }}',
                          )
                          .join('\n')
                    : 'Bald verbrauchen · ${match.dueSoon.keys.join(', ')}',
                style: homeText(14, color: pantryUrgentInk),
              ),
            ],
            if (missing.isNotEmpty) ...[
              gap(6),
              Text(
                idea.extraCents == null
                    ? 'Zusatzkosten unbekannt'
                    : 'Zukauf ca. ${formatEuroCents(idea.extraCents!)}',
                style: muted,
              ),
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
              for (final item in missing)
                if (item.alternative != null)
                  Text(
                    'Möglicher Ersatz: ${item.alternative}. Bitte prüfen – die fehlende Zutat bleibt auf der Liste.',
                    style: muted,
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

  Widget pantryCookingFilters(List<String> names) {
    Widget dropdown(
      String label,
      int value,
      List<int> choices,
      String Function(int) display,
      ValueChanged<int> change,
    ) => DropdownButtonFormField<int>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final option in choices)
          DropdownMenuItem(
            value: option,
            child: Text(
              display(option),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) => updateUi(() => change(v!)),
    );
    final time = dropdown(
      'Zubereitungszeit',
      pantrySuggestionMaxMinutes,
      [0, 15, 30, 45, 60],
      (v) => v == 0 ? 'Alle Zeiten' : 'Bis $v Min.',
      (v) => pantrySuggestionMaxMinutes = v,
    );
    final cost = dropdown(
      'Max. Zukauf',
      pantryMaxExtraCents ?? -1,
      [-1, 0, 200, 500, 1000, 1500, 2000],
      (v) => v < 0 ? 'Kein Limit' : formatEuroCents(v),
      (v) => pantryMaxExtraCents = v < 0 ? null : v,
    );
    return homeSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$pantrySuggestionPortions ${pantrySuggestionPortions == 1 ? 'Person' : 'Personen'}',
                    style: homeText(16, weight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Weniger Portionen',
                  onPressed: pantrySuggestionPortions > 1
                      ? () => updateUi(() => pantrySuggestionPortions--)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                IconButton(
                  tooltip: 'Mehr Portionen',
                  onPressed: pantrySuggestionPortions < 30
                      ? () => updateUi(() => pantrySuggestionPortions++)
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            gap(8),
            LayoutBuilder(
              builder: (context, box) {
                if (box.maxWidth <
                    320 * MediaQuery.textScalerOf(context).scale(1)) {
                  return Column(children: [time, gap(14), cost]);
                }
                return Row(
                  children: [
                    Expanded(child: time),
                    const SizedBox(width: 10),
                    Expanded(child: cost),
                  ],
                );
              },
            ),
            if (names.isNotEmpty) ...[
              gap(6),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 6),
                title: Text(
                  preferredPantryItems.isEmpty
                      ? 'Zutaten bevorzugen'
                      : 'Bevorzugt · ${preferredPantryItems.length}',
                  style: homeText(15, weight: FontWeight.w600),
                ),
                children: [
                  Text(
                    'Mindestens eine der ausgewählten Zutaten verwenden.',
                    style: muted,
                  ),
                  gap(6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final name in names)
                        FilterChip(
                          label: Text(name, overflow: TextOverflow.ellipsis),
                          selected: preferredPantryItems.contains(name),
                          onSelected: (value) => updateUi(() {
                            if (value) {
                              preferredPantryItems.add(name);
                            } else {
                              preferredPantryItems.remove(name);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> pantryRecipeSuggestionsView() {
    final matches = pantryRecipeMatches(pantrySuggestionPortions);
    final names = matches.expand((m) => m.stockNames).toSet().toList()..sort();
    final options = planningOfferOptions;
    final pricing = options.marketKey == null
        ? null
        : pricingSnapshot(
            options.copyWith(enabled: true, purchaseDate: pantryToday),
          );
    final ideas = pantryCookingIdeas(
      matches,
      prices: pricing,
      useLeftovers: pantryUseLeftovers,
      maxMinutes: pantrySuggestionMaxMinutes,
      maxExtraCents: pantryMaxExtraCents,
      preferred: preferredPantryItems.intersection(names.toSet()),
    );
    final visible = ideas
        .where((i) => pantrySuggestionFilter.accepts(i.match))
        .toList();
    final incomplete = pantry
        .where((p) => pantryAmount(p)?.$2 == 'Packung')
        .length;
    final relevant = visible
        .where((i) => i.match.availableCount > 0 || i.match.withAlternatives)
        .toList();
    final others = visible
        .where((i) => i.match.availableCount == 0 && !i.match.withAlternatives)
        .toList();
    return [
      proposalBack(
        'Zurück zum Vorrat',
        () => updateUi(() => pantryPage = PantryScreen.overview),
      ),
      gap(12),
      title('Damit kannst du kochen'),
      gap(6),
      Text('Kochen aus dem Vorrat · Mengen für deine Portionen', style: muted),
      gap(14),
      if (pantry.isEmpty)
        surveyCard(
          'Noch keine Zutaten erfasst',
          'Füge Lebensmittel hinzu, um passende Rezepte zu berechnen.',
          color: homeColors.primaryContainer,
        )
      else ...[
        SwitchListTile(
          key: const ValueKey('use-leftovers'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Resteverwertung'),
          subtitle: const Text(
            'Zuerst das früheste Ablaufdatum, dann möglichst wenig Zukauf.',
          ),
          value: pantryUseLeftovers,
          onChanged: (value) => updateUi(() => pantryUseLeftovers = value),
        ),
        pantryCookingFilters(names),
        gap(12),
        if (incomplete > 0) ...[
          Text(
            '${incomplete == 1 ? 'Eine Packungsangabe ist' : '$incomplete Packungsangaben sind'} ohne Inhalt. Ergänze die Menge im Vorrat für den Abgleich.',
            style: muted,
          ),
          gap(10),
        ],
        if (pricing?.available == true || pantryMaxExtraCents != null) ...[
          Text(
            pricing?.available == true
                ? 'Heutige REWE-Packungspreise, soweit verfügbar. Unbekanntes Pfand ist nicht enthalten.'
                : 'Keine aktuellen REWE-Preise. Mit Kostenlimit erscheinen nur Rezepte ohne Zukauf.',
            style: muted,
          ),
          gap(8),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final filter in PantryCookingFilter.values)
              FilterChip(
                key: ValueKey('cook-filter-${filter.name}'),
                label: Text(
                  '${filter.label} · ${ideas.where((i) => filter.accepts(i.match)).length}',
                  overflow: TextOverflow.ellipsis,
                ),
                selected: pantrySuggestionFilter == filter,
                onSelected: (on) => updateUi(
                  () => pantrySuggestionFilter = on
                      ? filter
                      : PantryCookingFilter.all,
                ),
              ),
          ],
        ),
        gap(12),
        if (pantryUseLeftovers ||
            pantrySuggestionFilter != PantryCookingFilter.all ||
            pantryMaxExtraCents != null ||
            pantrySuggestionMaxMinutes != 0 ||
            preferredPantryItems.isNotEmpty)
          TextButton(
            onPressed: () => updateUi(() {
              pantrySuggestionMaxMinutes = 0;
              pantryMaxExtraCents = null;
              preferredPantryItems.clear();
              pantryUseLeftovers = false;
              pantrySuggestionFilter = PantryCookingFilter.all;
            }),
            child: const Text('Filter zurücksetzen'),
          ),
        if (visible.isEmpty)
          surveyCard(
            'Keine passenden Rezepte',
            'Passe die Filter an oder ergänze weitere Vorräte.',
            color: homeColors.primaryContainer,
          ),
        if (relevant.isNotEmpty) ...[
          homeSection('Passend zu deinem Vorrat'),
          for (final idea in relevant) pantryRecipeCard(idea),
        ],
        if (others.isNotEmpty) ...[
          gap(12),
          homeSection('Weitere Ideen ohne Vorratstreffer'),
          for (final idea in others) pantryRecipeCard(idea),
        ],
      ],
    ];
  }
}
