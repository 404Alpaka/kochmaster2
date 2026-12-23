part of 'food_preferences_page.dart';

extension _FoodPreferencesOnboarding on _FoodPreferencesPageState {
  ColorScheme get onboardingColors => Theme.of(context).colorScheme;
  TextTheme get onboardingText => Theme.of(context).textTheme;
  Color get onboardingGreen => onboardingColors.primary;
  Color get onboardingInk => onboardingColors.onSurface;
  Color get onboardingMuted => onboardingColors.onSurfaceVariant;
  Color get onboardingLine => onboardingColors.outlineVariant;

  void changeOnboardingStep(int value) {
    FocusManager.instance.primaryFocus?.unfocus();
    updateOnboarding(() => onboardingStep = value);
    if (onboardingScroll.hasClients) onboardingScroll.jumpTo(0);
  }

  Widget onboardingView() {
    final choosing =
        onboardingStep == 0 &&
        supermarkets.contains('REWE') &&
        widget.offersController != null;
    final picker = choosing ? branchPicker.currentState : null;
    final busy = picker?.busy ?? false;
    final query = picker?.hasQuery ?? false;
    final results = picker?.hasResults ?? false;
    final needsBranch = choosing && (!offerPlanning.enabled || query);
    final section = switch (onboardingStep) {
      0 => 'Deine Märkte',
      1 => 'Personen & Portionen',
      2 => 'Deine Woche',
      3 => 'Dein Budget',
      4 => 'Deine Ernährung',
      5 => 'Deine Ausschlüsse',
      _ => 'Deine Kochzeit',
    };
    final title = switch (onboardingStep) {
      0 => 'Wo kaufst du normalerweise Lebensmittel ein?',
      1 => 'Für wie viele Personen kochst du normalerweise?',
      2 => 'An welchen Tagen möchtest du kochen?',
      3 => 'Was ist dein Wochenbudget für Lebensmittel?',
      4 => 'Was ist deine bevorzugte Ernährungsweise?',
      5 => 'Hast du Unverträglichkeiten oder feste Ausschlüsse?',
      _ => 'Wie viel Zeit möchtest du fürs Kochen einplanen?',
    };
    final subtitle = switch (onboardingStep) {
      0 => 'Wähle REWE und anschließend deine Filiale.',
      2 => 'Wähle die Abendessen für deinen Wochenplan.',
      3 => 'Für $servings ${servings == 1 ? 'Person' : 'Personen'}',
      5 => 'Wir berücksichtigen deine Angaben bei der Rezeptauswahl.',
      _ => null,
    };
    return PopScope(
      canPop: onboardingStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && onboardingStep > 0) {
          changeOnboardingStep(onboardingStep - 1);
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Row(
                      children: [
                        IconButton.outlined(
                          key: const ValueKey('onboarding-back'),
                          tooltip: onboardingStep == 0
                              ? 'Wochenplan verlassen'
                              : 'Vorherige Frage',
                          style: IconButton.styleFrom(
                            backgroundColor: onboardingColors.surface,
                            foregroundColor: onboardingInk,
                            side: BorderSide(color: onboardingLine),
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: () => onboardingStep == 0
                              ? Navigator.pop(context)
                              : changeOnboardingStep(onboardingStep - 1),
                          icon: const Icon(Icons.arrow_back, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Wochenplan erstellen',
                            style: onboardingText.titleMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Schritt ${onboardingStep + 1} von 7',
                          style: onboardingText.bodySmall?.copyWith(
                            color: onboardingMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          key: const ValueKey('onboarding-progress'),
                          value: (onboardingStep + 1) / 7,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(20),
                          semanticsLabel:
                              'Wochenplan erstellen, Schritt ${onboardingStep + 1} von 7',
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      key: ValueKey('onboarding-page-$onboardingStep'),
                      controller: onboardingScroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            section.toUpperCase(),
                            style: onboardingText.labelSmall?.copyWith(
                              color: onboardingColors.secondary,
                              fontSize: 11,
                              height: 1.3,
                              letterSpacing: 1.3,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: onboardingText.headlineMedium?.copyWith(
                                fontSize: 32,
                                height: 1.15,
                                letterSpacing: -.7,
                              ),
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              subtitle,
                              style: onboardingText.bodyMedium?.copyWith(
                                color: onboardingMuted,
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          switch (onboardingStep) {
                            0 => supermarketQuestion(),
                            1 => peopleQuestion(),
                            2 => daysQuestion(),
                            3 => onboardingBudgetQuestion(),
                            4 => onboardingDietQuestion(),
                            5 => onboardingExclusionsQuestion(),
                            _ => onboardingTimeQuestion(),
                          },
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: onboardingLine)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('onboarding-next'),
                          onPressed: busy
                              ? null
                              : () {
                                  if (needsBranch) {
                                    if (results) {
                                      branchPicker.currentState?.showResults();
                                    } else {
                                      branchPicker.currentState?.search();
                                    }
                                  } else if (onboardingStep < 6) {
                                    changeOnboardingStep(onboardingStep + 1);
                                  } else {
                                    acceptPreferences();
                                  }
                                },
                          icon: Icon(
                            needsBranch
                                ? (results
                                      ? Icons.storefront_outlined
                                      : Icons.search)
                                : onboardingStep < 6
                                ? Icons.arrow_forward
                                : Icons.check,
                            size: 18,
                          ),
                          label: Text(
                            busy
                                ? 'Märkte werden gesucht …'
                                : needsBranch
                                ? (results
                                      ? 'Filiale auswählen'
                                      : 'Märkte suchen')
                                : onboardingStep < 6
                                ? 'Weiter'
                                : 'Vorschlag ansehen',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (choosing)
                          TextButton(
                            onPressed: () {
                              offerPlanning = offerPlanning.copyWith(
                                enabled: false,
                              );
                              changeOnboardingStep(1);
                            },
                            child: const Text('Ohne Filiale fortfahren'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget onboardingChoice({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
    required Widget leading,
    double leadingWidth = 40,
    Key? key,
    String? subtitle,
  }) => Semantics(
    selected: selected,
    enabled: onTap != null,
    button: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: onTap == null
            ? onboardingColors.surfaceContainerLow
            : selected
            ? onboardingColors.primaryContainer
            : onboardingColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          side: BorderSide(color: selected ? onboardingGreen : onboardingLine),
        ),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: leadingWidth,
                  height: leadingWidth,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: onTap == null
                        ? onboardingColors.surfaceContainerHighest
                        : onboardingColors.primaryContainer,
                    borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                  ),
                  child: IconTheme(
                    data: IconThemeData(
                      color: onTap == null
                          ? onboardingMuted
                          : onboardingColors.onPrimaryContainer,
                      size: 24,
                    ),
                    child: leading,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: onboardingText.titleMedium?.copyWith(
                          color: onTap == null
                              ? onboardingMuted
                              : selected
                              ? onboardingColors.onPrimaryContainer
                              : onboardingInk,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: onboardingText.bodySmall?.copyWith(
                            color: onboardingMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check, color: onboardingGreen, size: 20),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget supermarketQuestion() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      onboardingChoice(
        key: const ValueKey('onboarding-market-REWE'),
        label: 'REWE',
        selected: supermarkets.contains('REWE'),
        leadingWidth: 48,
        leading: Image.asset(
          'assets/images/rewe_logo.png',
          width: 48,
          height: 48,
          excludeFromSemantics: true,
        ),
        onTap: () => selectRewe(!supermarkets.contains('REWE')),
      ),
      if (supermarkets.contains('REWE')) reweBranchPicker(),
      for (final market in planningSupermarkets.where(
        (market) => market != 'REWE',
      ))
        onboardingChoice(
          key: ValueKey('onboarding-market-$market'),
          label: market,
          selected: false,
          subtitle: 'Noch nicht angebunden',
          leading: const Icon(Icons.storefront_outlined),
          onTap: null,
        ),
      Text(
        'Weitere Märkte folgen. Du kannst auch ohne Marktauswahl weitergehen.',
        style: onboardingText.bodySmall?.copyWith(color: onboardingMuted),
      ),
    ],
  );

  Widget onboardingPanel(Widget child) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(24), child: child),
  );

  Widget peopleQuestion() => onboardingPanel(
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final increase in [false, true]) ...[
              if (increase)
                Flexible(
                  child: Text(
                    '$servings',
                    key: const ValueKey('onboarding-servings'),
                    style: onboardingText.displayMedium?.copyWith(
                      fontSize: 64,
                      color: onboardingGreen,
                    ),
                  ),
                ),
              IconButton.outlined(
                tooltip: increase ? 'Mehr Personen' : 'Weniger Personen',
                style: IconButton.styleFrom(
                  foregroundColor: onboardingInk,
                  backgroundColor: onboardingColors.surface,
                  side: BorderSide(color: onboardingLine),
                  minimumSize: const Size(56, 56),
                ),
                onPressed: (increase ? servings < 30 : servings > 1)
                    ? () =>
                          updateOnboarding(() => servings += increase ? 1 : -1)
                    : null,
                icon: Icon(increase ? Icons.add : Icons.remove, size: 28),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        Text(
          servings == 1 ? 'Person' : 'Personen',
          style: onboardingText.bodyLarge?.copyWith(color: onboardingMuted),
        ),
      ],
    ),
  );

  Widget daysQuestion() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.week != null) ...[
        for (var day = 0; day < 7; day++)
          if (showPastDays ||
              widget.week!
                  .add(Duration(days: day))
                  .isAfter(DateTime.now().subtract(const Duration(days: 1))) ||
              selectedDays.contains(day))
            onboardingChoice(
              key: ValueKey('planning-day-$day'),
              label: const [
                'Montag',
                'Dienstag',
                'Mittwoch',
                'Donnerstag',
                'Freitag',
                'Samstag',
                'Sonntag',
              ][day],
              subtitle:
                  '${widget.week!.add(Duration(days: day)).day}. '
                  '${widget.week!.add(Duration(days: day)).month}.',
              selected: selectedDays.contains(day),
              leading: const Icon(Icons.calendar_today_outlined),
              onTap: () => updateOnboarding(() {
                if (!selectedDays.contains(day)) {
                  selectedDays.add(day);
                } else if (selectedDays.length > 1) {
                  selectedDays.remove(day);
                }
                days = selectedDays.length;
              }),
            ),
        if (!showPastDays &&
            widget.week!.isBefore(
              DateTime.now().subtract(const Duration(days: 1)),
            ))
          TextButton(
            onPressed: () => updateOnboarding(() => showPastDays = true),
            child: const Text('Alle Wochentage anzeigen'),
          ),
        Text(
          '${selectedDays.length} Abendessen ausgewählt',
          style: onboardingText.bodySmall?.copyWith(color: onboardingMuted),
        ),
      ] else
        for (var count = 1; count <= 7; count++)
          onboardingChoice(
            label: '$count ${count == 1 ? 'Tag' : 'Tage'} pro Woche',
            selected: days == count,
            leading: const Icon(Icons.calendar_today_outlined),
            onTap: () => updateOnboarding(() => days = count),
          ),
    ],
  );

  Widget onboardingBudgetQuestion() {
    final amount = parseBudget(budget.text) ?? 75;
    final maximum = amount > 500 ? amount : 500.0;
    return onboardingPanel(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            limitBudget
                ? '${amount == amount.roundToDouble() ? amount.toInt() : amount.toStringAsFixed(2).replaceAll('.', ',')} €'
                : 'Flexibel',
            key: const ValueKey('onboarding-budget-value'),
            textAlign: TextAlign.center,
            style: onboardingText.displayMedium?.copyWith(
              fontSize: 52,
              color: onboardingGreen,
            ),
          ),
          const SizedBox(height: 24),
          Slider(
            key: const ValueKey('onboarding-budget-slider'),
            value: amount.clamp(5, maximum),
            min: 5,
            max: maximum,
            label: '${amount.round()} €',
            semanticFormatterCallback: (value) => '${value.round()} Euro',
            onChanged: (value) => updateOnboarding(() {
              limitBudget = true;
              budget.text = ((value / 5).round() * 5)
                  .clamp(5, maximum)
                  .toStringAsFixed(2)
                  .replaceAll('.', ',');
            }),
          ),
          const SizedBox(height: 24),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Budget festlegen'),
            value: limitBudget,
            onChanged: (value) => updateOnboarding(() => limitBudget = value),
          ),
          Text(
            'Dein Ziel für die geplanten Abendessen. Du kannst auch ohne festes Budget planen.',
            style: onboardingText.bodyMedium?.copyWith(color: onboardingMuted),
          ),
        ],
      ),
    );
  }

  Widget onboardingDietQuestion() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final value in ['Ohne Einschränkung', ...planningDiets])
        onboardingChoice(
          key: ValueKey('onboarding-diet-$value'),
          label: value == 'Ohne Einschränkung' ? 'Ich esse alles' : value,
          selected: diet == value,
          leading: Icon(switch (value) {
            'Vegetarisch' => Icons.eco_outlined,
            'Vegan' => Icons.spa_outlined,
            _ => Icons.restaurant_outlined,
          }),
          onTap: () => updateOnboarding(() => diet = value),
        ),
    ],
  );

  Widget onboardingExclusionsQuestion() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const ValueKey('onboarding-exclusion-search'),
        onChanged: (value) => updateOnboarding(() => exclusionSearch = value),
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        decoration: const InputDecoration(
          hintText: 'Suchen',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 22),
      for (final allergen in {...planningAllergens, ...exclusions})
        if (allergen.toLowerCase().contains(
          exclusionSearch.trim().toLowerCase(),
        ))
          onboardingChoice(
            key: ValueKey('onboarding-exclusion-$allergen'),
            label: allergen,
            selected: exclusions.contains(allergen),
            leading: Icon(switch (allergen) {
              'Milch' => Icons.local_drink_outlined,
              'Eier' => Icons.egg_outlined,
              'Gluten' => Icons.grass_outlined,
              'Soja' => Icons.eco_outlined,
              _ => Icons.no_food_outlined,
            }),
            onTap: () => updateOnboarding(() {
              if (!exclusions.add(allergen)) exclusions.remove(allergen);
            }),
          ),
      if (!{...planningAllergens, ...exclusions}.any(
        (value) =>
            value.toLowerCase().contains(exclusionSearch.trim().toLowerCase()),
      ))
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Text(
            'Keine passenden Ausschlüsse gefunden.',
            style: onboardingText.bodyMedium?.copyWith(color: onboardingMuted),
          ),
        ),
      TextButton.icon(
        onPressed: () => updateOnboarding(exclusions.clear),
        icon: Icon(exclusions.isEmpty ? Icons.check : Icons.clear, size: 18),
        label: const Text('Keine festen Ausschlüsse'),
      ),
      const SizedBox(height: 12),
      Text(
        'Bei festen Ausschlüssen schlagen wir nur Rezepte mit passenden geprüften Angaben vor. Bitte prüfe zusätzlich die Produktkennzeichnung.',
        style: onboardingText.bodySmall?.copyWith(color: onboardingMuted),
      ),
    ],
  );

  Widget onboardingTimeQuestion() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final count in {
        ...[15, 30, 45, 60, 0],
        minutes,
      })
        onboardingChoice(
          key: ValueKey('onboarding-minutes-$count'),
          label: count == 0 ? 'Ich bin flexibel' : 'Bis zu $count Minuten',
          selected: minutes == count,
          leading: const Icon(Icons.schedule_outlined),
          onTap: () => updateOnboarding(() => minutes = count),
        ),
      const SizedBox(height: 12),
      Text(
        'Alles bereit! Deine Antworten kannst du später unter Essenspräferenzen ändern.',
        style: onboardingText.bodyMedium?.copyWith(color: onboardingMuted),
      ),
    ],
  );
}
