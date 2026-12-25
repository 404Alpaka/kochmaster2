part of 'planning_page.dart';

extension _WeekTemplateViews on _PlanningPageState {
  Future<void> saveWeekTemplate() async {
    final meals = plan.entries
        .where((entry) => entry.value.preparedMealId == null)
        .toList();
    if (weekControlsBlocked || meals.isEmpty) return;
    var name = '';
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Wochenvorlage speichern'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Name der Vorlage'),
            onChanged: (value) => name = value.trim(),
            validator: (_) =>
                name.isEmpty ? 'Bitte einen Namen eingeben.' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Vorlage speichern'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted || weekControlsBlocked) return;
    updatePlanning(
      () => weekTemplates.add({
        'id': '${DateTime.now().microsecondsSinceEpoch}',
        'name': name,
        'meals': [
          for (final entry in meals)
            {
              'day': entry.key,
              'recipeId': entry.value.recipe.id,
              if (entry.value.recipe.sideDishIds != null)
                'sideDishIds': entry.value.recipe.sideDishIds,
              'name': entry.value.recipe.name,
              'servings': entry.value.servings,
            },
        ],
      }),
    );
    savePreferences();
  }

  Future<void> manageWeekTemplates() async {
    if (weekControlsBlocked) return;
    final selection = await showDialog<Object>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Wochenplan-Vorlagen'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (weekTemplates.isEmpty)
                    const Text(
                      'Speichere eine geplante Woche als Vorlage. Einkaufsstatus und reservierte Restportionen werden nicht kopiert.',
                    ),
                  for (final template in weekTemplates)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(template['name'] as String),
                      subtitle: Text(
                        '${(template['meals'] as List).length} Gerichte · als Entwurf verwenden',
                      ),
                      onTap: () => Navigator.pop(context, template),
                      trailing: IconButton(
                        tooltip: 'Vorlage entfernen: ${template['name']}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          updatePlanning(() => weekTemplates.remove(template));
                          savePreferences();
                          refresh(() {});
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Schließen'),
            ),
            if (plan.values.any((meal) => meal.preparedMealId == null))
              FilledButton.icon(
                onPressed: () => Navigator.pop(context, 'save'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Aktuelle Woche speichern'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selection == null || weekControlsBlocked) return;
    if (selection == 'save') {
      await saveWeekTemplate();
      return;
    }
    final template = selection as Map<String, dynamic>;
    var portions = '$servings';
    final form = GlobalKey<FormState>();
    final scope = activeHouseholdId;
    final targetWeek = dateKey(week);
    final count = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(template['name'] as String),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Als Entwurf öffnen und vor dem Übernehmen prüfen. Zutatenmengen und Vorratsabgleich richten sich nach den neuen Portionen. Deine aktuellen Ernährungsregeln werden beim Bestätigen geprüft.',
              ),
              gap(16),
              Form(
                key: form,
                child: TextFormField(
                  initialValue: portions,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Portionen je Gericht',
                  ),
                  onChanged: (value) => portions = value,
                  validator: (_) =>
                      int.tryParse(portions) == null ||
                          int.parse(portions) < 1 ||
                          int.parse(portions) > 30
                      ? 'Bitte 1 bis 30 Portionen wählen.'
                      : null,
                ),
              ),
            ],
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
                Navigator.pop(context, int.parse(portions));
              }
            },
            child: const Text('Entwurf öffnen'),
          ),
        ],
      ),
    );
    if (count == null ||
        !mounted ||
        weekControlsBlocked ||
        activeHouseholdId != scope ||
        dateKey(week) != targetWeek) {
      return;
    }
    final meals = <int, PlannedMeal>{};
    final missing = <String>[];
    for (final row in (template['meals'] as List).cast<Map>()) {
      var recipe = recipes
          .where((recipe) => recipe.id == row['recipeId'])
          .firstOrNull;
      if (recipe == null) {
        missing.add(row['name'] as String);
        continue;
      }
      if (row['sideDishIds'] is List) {
        final ids = (row['sideDishIds'] as List).cast<String>();
        final options = recipe.sideOptions;
        if (options == null ||
            !options.sides.map((s) => s.id).toSet().containsAll(ids)) {
          missing.add(row['name'] as String);
          continue;
        }
        recipe = options.compose(ids);
      }
      final day = (row['day'] as num).toInt();
      if (day >= 0 && day < 7) meals[day] = PlannedMeal(recipe, count);
    }
    if (meals.isNotEmpty) {
      updatePlanning(() {
        draft = meals;
        editingPlan = plan.isNotEmpty;
        proposalConfirmed = false;
        allowPlanRepeats = true;
        plannerResult = null;
        acceptedDays.clear();
        changedProposalDays
          ..clear()
          ..addAll(meals.keys);
      });
    }
    if (missing.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nicht mehr verfügbare Rezepte wurden ausgelassen: ${missing.join(', ')}.',
          ),
        ),
      );
    }
  }
}
