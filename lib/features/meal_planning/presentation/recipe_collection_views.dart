part of 'planning_page.dart';

extension _RecipeCollectionViews on _PlanningPageState {
  List<Widget> recipeCollectionFlow() => switch (collectionPage) {
    CollectionScreen.personalEditor => personalRecipeEditorView(),
    CollectionScreen.importRecipe => recipeImportView(),
    CollectionScreen.importPreview => personalRecipeEditorView(),
    _ => recipeCollectionView(),
  };
  Map<String, dynamic>? personalRecipeRecord(String id) {
    for (final r in personalRecipes) {
      if ((r['recipe'] as Map)['id'] == id) return r;
    }
    return null;
  }

  bool recipeWasCooked(String id) =>
      cookingSession.cookedEntries.any((key) => key.endsWith(':$id'));
  List<Recipe> get collectedRecipes {
    final pool = <String, Recipe>{
      for (final m in plan.values)
        if (m.preparedMealId == null) m.recipe.id: m.recipe,
      for (final r in recipes) r.id: r,
    };
    return pool.values
        .where(
          (r) =>
              isDinnerRecipe(r) &&
              (personalRecipeRecord(r.id) != null ||
                  rememberedRecipes.contains(r.id) ||
                  favoriteRecipes.contains(r.id) ||
                  recipeWasCooked(r.id)),
        )
        .toList();
  }

  /// Alle Rezepte, die in Ordnern liegen können (Katalog und Plan).
  Map<String, Recipe> get collectionPool => {
    for (final m in plan.values)
      if (m.preparedMealId == null) m.recipe.id: m.recipe,
    for (final r in recipes) r.id: r,
  };

  /// Feste Ordner zuerst, dann die eigenen.
  List<(String, String, IconData)> get recipeFolderList => [
    ('favorites', 'Favoriten', Icons.favorite_border),
    ('remembered', 'Alle gemerkten', Icons.bookmark_border),
    for (final folder in recipeFolders)
      (folder['id'] as String, folder['name'] as String, Icons.folder_outlined),
    ('own', 'Eigene & importierte', Icons.edit_note_outlined),
    ('cooked', 'Schon gekocht', Icons.history),
  ];

  Map<String, dynamic>? customRecipeFolder(String id) {
    for (final folder in recipeFolders) {
      if (folder['id'] == id) return folder;
    }
    return null;
  }

  List<Recipe> recipesInFolder(String id) {
    final custom = customRecipeFolder(id);
    if (custom != null) {
      final pool = collectionPool;
      return [
        for (final rid in List<String>.from(custom['recipes'] as List))
          ?pool[rid],
      ];
    }
    return collectedRecipes
        .where(
          (r) => switch (id) {
            'favorites' => favoriteRecipes.contains(r.id),
            'remembered' => rememberedRecipes.contains(r.id),
            'own' => personalRecipeRecord(r.id) != null,
            'cooked' => recipeWasCooked(r.id),
            _ => false,
          },
        )
        .toList();
  }

  String emptyFolderText(String id) => switch (id) {
    'favorites' => 'Noch keine Favoriten. Tippe bei einem Rezept auf das Herz und wähle „Als Favorit speichern“.',
    'remembered' => 'Noch nichts gemerkt. Tippe bei einem Rezept auf das Herz und wähle „Merken“.',
    'own' => 'Noch keine eigenen oder importierten Rezepte.',
    'cooked' => 'Sobald du ein Rezept gekocht hast, findest du es hier.',
    _ => 'Dieser Ordner ist noch leer. Über das Herz eines Rezepts und „In Ordner legen …“ kommen Rezepte hinein.',
  };

  Future<String?> askFolderName({String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    final form = GlobalKey<FormState>();
    final name = await showEditSheet<String>(
      context: context,
      builder: (context) => Form(
        key: form,
        child: EditSheet(
          eyebrow: 'Gemerkt',
          title: initial.isEmpty ? 'Neuer Ordner' : 'Ordner umbenennen',
          primaryLabel: initial.isEmpty ? 'Anlegen' : 'Speichern',
          onPrimary: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, controller.text.trim());
            }
          },
          children: [
            EditField(
              label: 'Name',
              hint: 'Zum Beispiel „Schnell unter der Woche“ oder „Für Gäste“.',
              child: TextFormField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Ordnername'),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Bitte einen Namen eingeben.'
                    : null,
                onFieldSubmitted: (_) {
                  if (form.currentState!.validate()) {
                    Navigator.pop(context, controller.text.trim());
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
    return name == null || name.isEmpty ? null : name;
  }

  Future<String?> createRecipeFolder() async {
    if (cloudOffline) {
      offlineEditMessage();
      return null;
    }
    final name = await askFolderName();
    if (name == null || !mounted) return null;
    final id = 'f${DateTime.now().microsecondsSinceEpoch}';
    updateUi(() => recipeFolders.add({'id': id, 'name': name, 'recipes': []}));
    savePreferences();
    return id;
  }

  Future<void> renameRecipeFolder(String id) async {
    final folder = customRecipeFolder(id);
    if (folder == null) return;
    final name = await askFolderName(initial: folder['name'] as String);
    if (name == null || !mounted) return;
    updateUi(() => folder['name'] = name);
    savePreferences();
  }

  Future<void> deleteRecipeFolder(String id) async {
    final folder = customRecipeFolder(id);
    if (folder == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('„${folder['name']}“ löschen?'),
        content: const Text(
          'Nur der Ordner wird gelöscht. Die Rezepte bleiben gemerkt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ordner löschen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    updateUi(() {
      recipeFolders.remove(folder);
      openRecipeFolder = null;
    });
    savePreferences();
  }

  /// Blatt „Gemerkt“: Favoriten und eigene Ordner an- und abwählen,
  /// neuen Ordner anlegen oder das Rezept nicht mehr merken.
  Future<void> chooseRecipeFolders(Recipe recipe) async {
    if (promptGuest(AppSection.recipes)) return;
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    void setIn(List<dynamic> ids, bool value) {
      if (value) {
        if (!ids.contains(recipe.id)) ids.add(recipe.id);
        rememberedRecipes.add(recipe.id);
      } else {
        ids.remove(recipe.id);
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refresh) {
          Widget folderTile({
            required IconData icon,
            required String name,
            required bool value,
            required ValueChanged<bool> onChanged,
          }) => CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.trailing,
            secondary: Icon(
              icon,
              color: Theme.of(sheetContext).colorScheme.primary,
            ),
            title: Text(name),
            value: value,
            onChanged: (v) {
              updateUi(() => onChanged(v ?? false));
              savePreferences();
              refresh(() {});
            },
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                eyebrow('Gemerkt'),
                gap(6),
                Text(
                  recipe.name,
                  style: Theme.of(sheetContext).textTheme.headlineSmall
                      ?.copyWith(fontSize: 24, height: 1.2),
                ),
                gap(4),
                Text('In welche Ordner gehört es?', style: muted),
                gap(10),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        folderTile(
                          icon: Icons.favorite_border,
                          name: 'Favoriten',
                          value: favoriteRecipes.contains(recipe.id),
                          onChanged: (v) {
                            if (v) {
                              favoriteRecipes.add(recipe.id);
                              rememberedRecipes.add(recipe.id);
                            } else {
                              favoriteRecipes.remove(recipe.id);
                            }
                          },
                        ),
                        for (final folder in recipeFolders)
                          folderTile(
                            icon: Icons.folder_outlined,
                            name: folder['name'] as String,
                            value: (folder['recipes'] as List).contains(
                              recipe.id,
                            ),
                            onChanged: (v) =>
                                setIn(folder['recipes'] as List, v),
                          ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      final id = await createRecipeFolder();
                      final folder = id == null ? null : customRecipeFolder(id);
                      if (folder != null) {
                        updateUi(() => setIn(folder['recipes'] as List, true));
                        savePreferences();
                      }
                      refresh(() {});
                    },
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('Neuer Ordner'),
                  ),
                ),
                gap(8),
                OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  overflowAlignment: OverflowBarAlignment.end,
                  overflowSpacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () {
                        updateUi(() {
                          rememberedRecipes.remove(recipe.id);
                          favoriteRecipes.remove(recipe.id);
                          for (final folder in recipeFolders) {
                            (folder['recipes'] as List).remove(recipe.id);
                          }
                        });
                        savePreferences();
                        Navigator.pop(sheetContext);
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(sheetContext)
                            .colorScheme
                            .error,
                      ),
                      icon: const Icon(
                        Icons.bookmark_remove_outlined,
                        size: 18,
                      ),
                      label: const Text('Nicht mehr merken'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Fertig'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget recipeFolderTile(String id, String name, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    final items = recipesInFolder(id);
    Recipe? cover;
    for (final r in items) {
      if (recipeImageSource(r) != null) {
        cover = r;
        break;
      }
    }
    return Card(
      key: ValueKey('recipe-folder-$id'),
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => updateUi(() => openRecipeFolder = id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 96,
              child: cover != null
                  ? recipePhoto(cover, height: 96)
                  : ColoredBox(
                      color: colors.primaryContainer,
                      child: Icon(icon, color: colors.primary, size: 30),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: colors.secondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${items.length} ${items.length == 1 ? 'Rezept' : 'Rezepte'}',
                          style: muted.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> recipeFolderView(String id) {
    final entry = recipeFolderList.firstWhere(
      (f) => f.$1 == id,
      orElse: () => (id, 'Ordner', Icons.folder_outlined),
    );
    final items = recipesInFolder(id);
    final custom = customRecipeFolder(id) != null;
    return [
      proposalBack(
        'Alle Ordner',
        () => updateUi(() => openRecipeFolder = null),
      ),
      gap(14),
      eyebrow(custom ? 'Eigener Ordner' : 'Gemerkt'),
      gap(6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: title(entry.$2)),
          if (custom)
            PopupMenuButton<String>(
              tooltip: 'Ordneroptionen',
              icon: const Icon(Icons.more_horiz),
              onSelected: (value) => value == 'rename'
                  ? renameRecipeFolder(id)
                  : deleteRecipeFolder(id),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'rename', child: Text('Umbenennen')),
                PopupMenuItem(value: 'delete', child: Text('Ordner löschen')),
              ],
            ),
        ],
      ),
      gap(6),
      Text(
        '${items.length} ${items.length == 1 ? 'Rezept' : 'Rezepte'}',
        style: muted,
      ),
      gap(20),
      if (items.isEmpty)
        surveyCard(
          'Hier ist noch Platz.',
          emptyFolderText(id),
          color: Theme.of(context).colorScheme.primaryContainer,
        )
      else
        recipeGrid(items),
    ];
  }

  List<Widget> recipeCollectionView() {
    final folder = openRecipeFolder;
    if (folder != null) return recipeFolderView(folder);
    final all = collectedRecipes;
    final query = collectionQuery.trim().toLowerCase();
    final results = query.isEmpty
        ? const <Recipe>[]
        : collectionPool.values.where((r) {
            final inCollection =
                all.contains(r) ||
                recipeFolders.any((f) => (f['recipes'] as List).contains(r.id));
            final notes = personalRecipeRecord(r.id)?['notes'] as String? ?? '';
            final haystack =
                '${r.name} $notes ${r.ingredients.map((i) => i.name).join(' ')}'
                    .toLowerCase();
            return inCollection && haystack.contains(query);
          }).toList();
    return [
      proposalBack(
        'Rezepte entdecken',
        () => updateUi(() => collectionPage = CollectionScreen.discovery),
      ),
      gap(14),
      title('Gemerkt'),
      gap(6),
      Text(
        '${all.length} ${all.length == 1 ? 'Rezept' : 'Rezepte'} · deine Sammlung in Ordnern',
        style: muted,
      ),
      gap(18),
      TextFormField(
        initialValue: collectionQuery,
        decoration: const InputDecoration(
          labelText: 'Sammlung durchsuchen',
          hintText: 'Rezepte, Zutaten oder Notizen',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (v) => updateUi(() => collectionQuery = v),
      ),
      gap(22),
      if (query.isNotEmpty) ...[
        section('Treffer'),
        if (results.isEmpty)
          Text('Für diese Suche gibt es keine Treffer.', style: muted)
        else
          recipeGrid(results),
      ] else ...[
        section(
          'Ordner',
          action: TextButton.icon(
            key: const ValueKey('create-recipe-folder'),
            onPressed: createRecipeFolder,
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: const Text('Neuer Ordner'),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 700 ? 3 : 2;
            final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (id, name, icon) in recipeFolderList)
                  SizedBox(
                    width: width,
                    child: recipeFolderTile(id, name, icon),
                  ),
              ],
            );
          },
        ),
      ],
      gap(24),
      recipeAction(
        'Rezept importieren →',
        false,
        () => updateUi(() {
          collectionImportReturnPage = CollectionScreen.folders;
          collectionPage = CollectionScreen.importRecipe;
          personalRecipeError = null;
        }),
      ),
      gap(14),
      Text(
        'Eigene Rezepte, Ordner und Notizen werden lokal gespeichert und nicht automatisch mit einem Haushalt geteilt.',
        style: muted,
      ),
    ];
  }

  void editPersonalRecipe([Map<String, dynamic>? record]) {
    if (promptGuest(AppSection.recipes)) return;
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    final recipe = record == null
        ? null
        : recipeFromSnapshot(
            Map<String, dynamic>.from(record['recipe'] as Map),
          );
    updateUi(() {
      openedRecipe = null;
      collectionPage = CollectionScreen.personalEditor;
      importedPreview = false;
      personalRecipeError = null;
      personalRecipeDraft = {
        'id': recipe?.id ?? 'personal-${DateTime.now().microsecondsSinceEpoch}',
        'existing': record != null,
        'kind': record?['kind'] ?? 'own',
        'name': recipe?.name ?? '',
        'servings': '${recipe?.servings ?? 2}',
        'minutes': '${recipe?.minutes ?? 30}',
        'image_url': recipe?.imageUrl,
        'nutrition_recipe': recipe == null ? null : recipeSnapshot(recipe),
        'planning': {
          for (final field in recipePlanningFields)
            field: recipe == null ? null : recipeSnapshot(recipe)[field],
        },
        'categories': recipe?.categories.toList() ?? <String>[],
        'meal_types':
            recipe?.mealTypes?.toList() ??
            <String>[
              if (recipe == null || isDinnerRecipe(recipe))
                'dinner'
              else if (recipe.categories.contains('breakfast'))
                'breakfast'
              else
                'dessert',
            ],
        'source': record?['source'] ?? '',
        'notes': record?['notes'] ?? '',
        'ingredients': recipe == null
            ? <Map<String, dynamic>>[]
            : [
                for (final i in recipe.ingredients)
                  {
                    'key':
                        '${DateTime.now().microsecondsSinceEpoch}-${i.ingredientId}',
                    'id': i.ingredientId,
                    'step_key': i.referenceKey,
                    'name': i.name,
                    'quantity': '${i.quantity}',
                    'unit': i.unit,
                  },
              ],
        'steps': recipe == null
            ? <Map<String, dynamic>>[]
            : [
                for (var i = 0; i < recipe.steps.length; i++)
                  {'key': 'step-$i', 'text': recipe.steps[i]},
              ],
      };
    });
  }

  List<Map<String, dynamic>> get personalIngredientRows =>
      (personalRecipeDraft['ingredients'] as List).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get personalStepRows =>
      (personalRecipeDraft['steps'] as List).cast<Map<String, dynamic>>();
  Map<String, dynamic> get personalPlanningMetadata =>
      personalRecipeDraft['planning'] as Map<String, dynamic>;
  Widget personalField(
    String field,
    String label, {
    bool number = false,
    int lines = 1,
  }) => TextFormField(
    key: ValueKey('${personalRecipeDraft['id']}-$field'),
    initialValue: personalRecipeDraft[field] as String? ?? '',
    decoration: InputDecoration(labelText: label),
    maxLines: lines,
    keyboardType: number
        ? TextInputType.number
        : lines > 1
        ? TextInputType.multiline
        : TextInputType.text,
    onChanged: (v) => personalRecipeDraft[field] = v,
  );
  List<Widget> personalRecipeEditorView() => [
    proposalBack(
      'Meine Sammlung',
      () => updateUi(() => collectionPage = CollectionScreen.folders),
    ),
    gap(14),
    title(
      importedPreview
          ? personalRecipeDraft['kind'] == 'assistant'
                ? 'Rezeptidee prüfen.'
                : 'Import prüfen.'
          : personalRecipeDraft['existing'] == true
          ? 'Rezept bearbeiten.'
          : 'Dein eigenes Rezept.',
    ),
    gap(12),
    Text(
      importedPreview
          ? personalRecipeDraft['kind'] == 'assistant'
                ? 'Koch-Assistent · Entwurf noch nicht gespeichert. Prüfe alle Angaben.'
                : 'Importvorschau · noch nicht gespeichert. Prüfe alle Angaben.'
          : 'Ein persönlicher Entwurf für deine Sammlung.',
      style: muted,
    ),
    gap(18),
    personalField('name', 'Rezeptname'),
    gap(18),
    Row(
      children: [
        Expanded(child: personalField('servings', 'Portionen', number: true)),
        const SizedBox(width: 12),
        Expanded(
          child: personalField(
            'minutes',
            'Gesamtzeit in Minuten',
            number: true,
          ),
        ),
      ],
    ),
    gap(18),
    section('Kategorien'),
    RecipeMealTypes(
      value: (personalRecipeDraft['meal_types'] as List).cast<String>().toSet(),
      onChanged: (v) =>
          updateUi(() => personalRecipeDraft['meal_types'] = v.toList()),
    ),
    gap(16),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in recipeCategoryLabels.entries)
          FilterChip(
            label: Text(entry.value),
            selected: (personalRecipeDraft['categories'] as List).contains(
              entry.key,
            ),
            onSelected: (selected) => updateUi(() {
              final values = personalRecipeDraft['categories'] as List;
              if (selected) {
                if (['meat', 'fish'].contains(entry.key)) {
                  values.removeWhere(
                    (v) => ['vegetarian', 'vegan'].contains(v),
                  );
                }
                if (['vegetarian', 'vegan'].contains(entry.key)) {
                  values.removeWhere((v) => ['meat', 'fish'].contains(v));
                }
                values.add(entry.key);
              } else {
                values.remove(entry.key);
              }
            }),
          ),
      ],
    ),
    gap(18),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Planungsmerkmale'),
          Text(
            'Geprüfte Angaben helfen bei Kochzeit, Abwechslung und Budget. Leere Felder bleiben unbekannt.',
            style: muted,
          ),
          gap(12),
          RecipePlanningFields(
            key: ValueKey('personal-planning-${personalRecipeDraft['id']}'),
            values: personalPlanningMetadata,
            totalMinutes: () =>
                int.tryParse(personalRecipeDraft['minutes'] as String),
            activeMinutesText:
                personalRecipeDraft['active_minutes_text'] as String?,
            onActiveMinutesChanged: (value) =>
                personalRecipeDraft['active_minutes_text'] = value,
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
    ),
    gap(18),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Zutaten · für die angegebenen Portionen'),
          for (final row in personalIngredientRows) ...[
            TextFormField(
              key: ValueKey('ingredient-${row['key']}'),
              initialValue: row['name'] as String,
              decoration: const InputDecoration(labelText: 'Zutat'),
              onChanged: (v) {
                row['name'] = v;
                row['id'] = null;
              },
            ),
            gap(8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('quantity-${row['key']}'),
                    initialValue: row['quantity'] as String,
                    decoration: const InputDecoration(labelText: 'Menge'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) => row['quantity'] = v,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('unit-${row['key']}'),
                    initialValue: row['unit'] as String,
                    decoration: const InputDecoration(
                      labelText: 'Einheit, z. B. g',
                    ),
                    onChanged: (v) => row['unit'] = v,
                  ),
                ),
                IconButton(
                  tooltip: 'Zutat entfernen',
                  onPressed: () =>
                      updateUi(() => personalIngredientRows.remove(row)),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            gap(14),
          ],
          recipeAction(
            'Zutat hinzufügen +',
            false,
            () => updateUi(
              () => personalIngredientRows.add({
                'key': '${DateTime.now().microsecondsSinceEpoch}',
                'name': '',
                'quantity': '',
                'unit': 'g',
              }),
            ),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
    ),
    gap(18),
    panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Zubereitung'),
          for (var i = 0; i < personalStepRows.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('step-${personalStepRows[i]['key']}'),
                    initialValue: personalStepRows[i]['text'] as String,
                    decoration: InputDecoration(labelText: 'Schritt ${i + 1}'),
                    maxLines: 3,
                    onChanged: (v) => personalStepRows[i]['text'] = v,
                  ),
                ),
                IconButton(
                  tooltip: 'Schritt entfernen',
                  onPressed: () => updateUi(() => personalStepRows.removeAt(i)),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            gap(14),
          ],
          recipeAction(
            'Schritt hinzufügen +',
            false,
            () => updateUi(
              () => personalStepRows.add({
                'key': '${DateTime.now().microsecondsSinceEpoch}',
                'text': '',
              }),
            ),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
    ),
    gap(18),
    personalField('source', 'Quelle oder Rezept-Link (optional)'),
    gap(18),
    personalField('notes', 'Private Notizen (optional)', lines: 3),
    gap(18),
    surveyCard(
      'Zutaten & Allergene noch prüfen',
      'Als persönliches Rezept speicherbar. Angaben sind nicht redaktionell geprüft und gelten nicht als verlässliche Allergendaten für die automatische Planung mit festen Ausschlüssen. Nährwerte werden nicht geschätzt.',
      color: AppColors.warningBackground,
    ),
    gap(18),
    if (personalRecipeDraft['existing'] == true) ...[
      surveyCard(
        'Bestehende Pläne nicht still verändern.',
        'Gemerkt-, Favoriten- und Gekocht-Status bleiben erhalten. Bereits geplante Gerichte behalten ihren gespeicherten Rezeptstand.',
        color: AppColors.cream,
      ),
      TextButton(
        onPressed: deletePersonalRecipe,
        child: const Text('Eigenes Rezept löschen'),
      ),
    ],
    if (personalRecipeError != null) ...[
      gap(14),
      Text(
        personalRecipeError!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ],
  ];

  String personalIngredientId(Map<String, dynamic> row) {
    if (row['id'] is String) return row['id'] as String;
    final name = (row['name'] as String).trim().toLowerCase();
    for (final r in recipes) {
      for (final i in r.ingredients) {
        if (i.name.toLowerCase() == name) return i.ingredientId;
      }
    }
    return 'personal-ingredient-${Uri.encodeComponent(name)}';
  }

  void savePersonalRecipe() {
    if (cloudOffline) {
      offlineEditMessage();
      return;
    }
    final name = (personalRecipeDraft['name'] as String).trim();
    if ((personalRecipeDraft['meal_types'] as List? ?? []).isEmpty) {
      updateUi(
        () => personalRecipeError =
            'Bitte mindestens eine passende Mahlzeit auswählen.',
      );
      return;
    }
    final portions = int.tryParse(personalRecipeDraft['servings'] as String);
    final minutes = int.tryParse(personalRecipeDraft['minutes'] as String);
    final activeTimeError = validateActiveMinutes(
      personalRecipeDraft['active_minutes_text'] as String? ??
          personalPlanningMetadata['active_minutes']?.toString(),
      minutes,
    );
    if (activeTimeError != null) {
      updateUi(() => personalRecipeError = activeTimeError);
      return;
    }
    final invalidIngredients = personalIngredientRows.any((r) {
      final q = double.tryParse((r['quantity'] as String).replaceAll(',', '.'));
      return (r['name'] as String).trim().isEmpty ||
          (r['unit'] as String).trim().isEmpty ||
          q == null ||
          !q.isFinite ||
          q <= 0;
    });
    if (name.isEmpty ||
        portions == null ||
        portions < 1 ||
        portions > 99 ||
        minutes == null ||
        minutes < 1 ||
        minutes > 10080 ||
        personalIngredientRows.isEmpty ||
        invalidIngredients ||
        personalStepRows.isEmpty ||
        personalStepRows.any((s) => (s['text'] as String).trim().isEmpty)) {
      updateUi(
        () => personalRecipeError = 'Bitte Name, 1–99 Portionen, gültige Kochzeit, mindestens eine Zutat mit positiver Menge und Einheit sowie vollständige Kochschritte angeben.',
      );
      return;
    }
    var recipe = Recipe(
      id: personalRecipeDraft['id'] as String,
      name: name,
      minutes: minutes,
      servings: portions,
      imageUrl: personalRecipeDraft['image_url'] as String?,
      primarySide: personalPlanningMetadata['primary_side'] as String?,
      dishType: personalPlanningMetadata['dish_type'] as String?,
      mainIngredient: personalPlanningMetadata['main_ingredient'] as String?,
      activeMinutes: personalPlanningMetadata['active_minutes'] as int?,
      preparationMethod:
          personalPlanningMetadata['preparation_method'] as String?,
      flavors: (personalPlanningMetadata['flavors'] as List? ?? [])
          .cast<String>()
          .toSet(),
      costClass: personalPlanningMetadata['cost_class'] as String?,
      categories: (personalRecipeDraft['categories'] as List)
          .cast<String>()
          .toSet(),
      mealTypes: (personalRecipeDraft['meal_types'] as List)
          .cast<String>()
          .toSet(),
      ingredients: [
        for (final row in personalIngredientRows)
          IngredientAmount(
            personalIngredientId(row),
            (row['name'] as String).trim(),
            double.parse((row['quantity'] as String).replaceAll(',', '.')),
            (row['unit'] as String).trim(),
            stepKey: row['step_key'] as String?,
          ),
      ],
      steps: [
        for (final row in personalStepRows) (row['text'] as String).trim(),
      ],
    );
    final oldSnapshot =
        personalRecipeDraft['nutrition_recipe'] as Map<String, dynamic>?;
    if (oldSnapshot != null) {
      final oldRecipe = recipeFromSnapshot(oldSnapshot);
      String foodSignature(Recipe value) => jsonEncode([
        for (final item in value.ingredients)
          [item.ingredientId, item.name, item.quantity, item.unit],
        value.steps,
      ]);
      if (foodSignature(recipe) == foodSignature(oldRecipe)) {
        recipe = recipeFromSnapshot({
          ...recipeSnapshot(recipe),
          for (final field in recipeNutritionFields)
            field: oldSnapshot[field] == null
                ? null
                : (oldSnapshot[field] as num) * oldRecipe.servings / portions,
          'nutrition_is_estimated': oldRecipe.nutritionIsEstimated,
        });
      }
    }
    final report = inspectRecipeQuality(recipe);
    if (report.hasBlockingIssues) {
      updateUi(
        () => personalRecipeError = report.issues
            .firstWhere((issue) => issue.blocking)
            .message,
      );
      return;
    }
    final record = {
      'recipe': recipeSnapshot(recipe),
      'kind': personalRecipeDraft['kind'],
      'source': personalRecipeDraft['source'],
      'notes': personalRecipeDraft['notes'],
    };
    updateUi(() {
      personalRecipes.removeWhere(
        (r) => (r['recipe'] as Map)['id'] == recipe.id,
      );
      personalRecipes.add(record);
      collectionPage = CollectionScreen.folders;
      openedRecipe = null;
      collectionFilters.clear();
      collectionQuery = '';
      personalRecipeError = null;
      importedPreview = false;
    });
    savePreferences();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Persönliches Rezept lokal gespeichert.')),
    );
  }

  Future<void> deletePersonalRecipe() async {
    final id = personalRecipeDraft['id'] as String;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eigenes Rezept löschen?'),
        content: const Text(
          'Das Rezept wird aus deiner Sammlung entfernt. Bereits gespeicherte Planplätze und gekochte Mahlzeiten behalten ihre Rezeptkopie.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    updateUi(() {
      personalRecipes.removeWhere((r) => (r['recipe'] as Map)['id'] == id);
      rememberedRecipes.remove(id);
      favoriteRecipes.remove(id);
      hiddenRecipes.remove(id);
      collectionPage = CollectionScreen.folders;
    });
    savePreferences();
  }

  List<Widget> recipeImportView() => [
    proposalBack(
      collectionImportReturnPage == CollectionScreen.folders
          ? 'Meine Sammlung'
          : 'Rezepte entdecken',
      () => updateUi(() => collectionPage = collectionImportReturnPage),
    ),
    gap(14),
    title('Lieblingsrezept gefunden?'),
    gap(12),
    Text(
      'Übernimm es in deine Sammlung. Vor dem Speichern prüfst du alle Angaben.',
      style: muted,
    ),
    gap(18),
    Row(
      children: [
        Expanded(
          child: recipeAction(
            'Rezept-Link',
            recipeImportLinkMode,
            () => updateUi(() => recipeImportLinkMode = true),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: recipeAction(
            'Rezepttext',
            !recipeImportLinkMode,
            () => updateUi(() => recipeImportLinkMode = false),
          ),
        ),
      ],
    ),
    gap(18),
    TextFormField(
      initialValue: recipeImportSource,
      decoration: const InputDecoration(
        labelText: 'Rezept-Link / Quelle (optional)',
      ),
      keyboardType: TextInputType.url,
      onChanged: (v) {
        if (recipeLoadedFrom != null && recipeLoadedFrom != v.trim()) {
          updateUi(() => recipeImportText = '');
        }
        recipeImportSource = v;
        recipeLoadedFrom = null;
      },
    ),
    gap(18),
    if (recipeImportLinkMode) ...[
      surveyCard(
        'Rezept automatisch übernehmen',
        'Füge einen Rezept-Link ein. Zutaten und Schritte werden geladen und vor dem Speichern geprüft. Falls die Seite nicht unterstützt wird, kannst du den Text unten einfügen.',
        color: AppColors.cream,
      ),
      gap(18),
      OutlinedButton.icon(
        onPressed: recipeImportLoading ? null : loadRecipeLink,
        icon: recipeImportLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.link),
        label: Text(
          recipeImportLoading
              ? 'Rezept wird geladen …'
              : 'Rezept vom Link laden',
        ),
      ),
      gap(18),
    ],
    TextFormField(
      key: ValueKey('import-text-$recipeImportText'),
      initialValue: recipeImportText,
      maxLines: 12,
      decoration: const InputDecoration(
        labelText: 'Rezepttext',
        hintText: 'Rezeptname\nPortionen: 2\nZeit: 30\nZutaten:\n150 g Reis\n1 Stück Zucchini\nZubereitung:\nReis garen.\nZucchini anbraten.',
      ),
      onChanged: (v) => recipeImportText = v,
    ),
    gap(18),
    surveyCard(
      'Du behältst die Kontrolle.',
      '1 Quelle und Rezepttext übernehmen\n2 Portionen, Mengen und Schritte prüfen\n3 Mit Quelle in deiner Sammlung speichern. Nicht erkannte Angaben bleiben in der Originaltext-Notiz erhalten.',
      color: AppColors.softGreen,
    ),
    gap(14),
    TextButton(
      onPressed: () => updateUi(() {
        recipeImportText = 'Zitronen-Reispfanne\nPortionen: 2\nZeit: 25\nZutaten:\n150 g Basmatireis\n1 Stück Zucchini\n1 Stück Zitrone\n1 EL Olivenöl\nZubereitung:\nReis garen.\nZucchini in Öl anbraten.\nReis unterheben und mit Zitrone abschmecken.';
        recipeImportSource = '';
      }),
      child: const Text('Beispieltext laden · Demo'),
    ),
    if (personalRecipeError != null)
      Text(
        personalRecipeError!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
  ];
  Future<void> loadRecipeLink() async {
    if (recipeImportLoading) return;
    final importer =
        widget.recipeLinkImporter ??
        (widget.client == null
            ? null
            : SupabaseRecipeLinkImporter(widget.client!));
    if (importer == null) {
      updateUi(
        () => personalRecipeError = 'Für den Linkimport bitte die Online-App öffnen. Rezepttext kannst du auch hier einfügen.',
      );
      return;
    }
    final source = recipeImportSource.trim();
    updateUi(() {
      recipeImportLoading = true;
      personalRecipeError = null;
    });
    try {
      final text = await importer.load(source);
      if (!mounted || source != recipeImportSource.trim()) return;
      updateUi(() {
        recipeImportText = text;
        recipeLoadedFrom = source;
      });
    } catch (error) {
      if (mounted) {
        updateUi(
          () => personalRecipeError = error is FormatException ? error.message : 'Die Rezeptseite konnte nicht geladen werden. Bitte erneut versuchen oder Rezepttext einfügen.',
        );
      }
    } finally {
      if (mounted) updateUi(() => recipeImportLoading = false);
    }
  }

  Future<void> previewRecipeImport() async {
    if (recipeImportLoading) return;
    if (recipeImportLinkMode && recipeImportText.trim().isEmpty) {
      await loadRecipeLink();
      if (!mounted) return;
    }
    final text = recipeImportText.trim();
    if (text.isEmpty) {
      updateUi(
        () => personalRecipeError = 'Bitte zuerst einen Rezepttext einfügen.',
      );
      return;
    }
    final source = recipeImportSource.trim();
    if (recipeImportLinkMode && source.isNotEmpty) {
      final uri = Uri.tryParse(source);
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty) {
        updateUi(
          () => personalRecipeError = 'Bitte einen gültigen http(s)-Link eingeben oder Rezepttext wählen.',
        );
        return;
      }
    }
    editPersonalRecipe();
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    var section = '';
    personalRecipeDraft['name'] = lines.first;
    personalRecipeDraft['servings'] = '';
    personalRecipeDraft['minutes'] = '';
    personalRecipeDraft['kind'] = 'imported';
    personalRecipeDraft['source'] = source;
    personalRecipeDraft['notes'] = 'Originaltext:\n$text';
    for (final line in lines.skip(1)) {
      final portions = RegExp(
        r'^(?:Portionen|Personen)\s*:\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(line);
      final time = RegExp(
        r'^(?:Zeit|Gesamtzeit|Kochzeit)\s*:\s*(\d+)',
        caseSensitive: false,
      ).firstMatch(line);
      if (portions != null) {
        personalRecipeDraft['servings'] = portions.group(1)!;
        continue;
      }
      if (time != null) {
        personalRecipeDraft['minutes'] = time.group(1)!;
        continue;
      }
      if (RegExp(r'^Zutaten\s*:?$', caseSensitive: false).hasMatch(line)) {
        section = 'ingredients';
        continue;
      }
      if (RegExp(
        r'^(?:Zubereitung|Schritte)\s*:?$',
        caseSensitive: false,
      ).hasMatch(line)) {
        section = 'steps';
        continue;
      }
      if (section == 'ingredients') {
        final match = RegExp(
          r'^[-•]?\s*(\d+(?:[.,]\d+)?)\s+(g|kg|ml|l|EL|TL|Stück|Dose[n]?|Packung(?:en)?)\s+(.+)$',
          caseSensitive: false,
        ).firstMatch(line);
        personalIngredientRows.add({
          'key': 'import-${personalIngredientRows.length}',
          'name': match?.group(3) ?? line,
          'quantity': match?.group(1) ?? '',
          'unit': match?.group(2) ?? '',
        });
      } else if (section == 'steps') {
        personalStepRows.add({
          'key': 'import-${personalStepRows.length}',
          'text': line.replaceFirst(RegExp(r'^\d+[.)]\s*'), ''),
        });
      }
    }
    updateUi(() {
      importedPreview = true;
      collectionPage = CollectionScreen.importPreview;
      personalRecipeError = null;
    });
  }

  Widget recipeCollectionActionBar() {
    final label = collectionPage == CollectionScreen.folders
        ? 'Eigenes Rezept erstellen +'
        : collectionPage == CollectionScreen.importRecipe
        ? 'Importvorschau öffnen'
        : importedPreview
        ? 'Mit Prüfhinweis speichern'
        : personalRecipeDraft['existing'] == true
        ? 'Änderungen speichern'
        : 'Eigenes Rezept speichern';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                  onPressed: () {
                    if (collectionPage == CollectionScreen.folders) {
                      editPersonalRecipe();
                    } else if (collectionPage ==
                        CollectionScreen.importRecipe) {
                      previewRecipeImport();
                    } else {
                      savePersonalRecipe();
                    }
                  },
                  child: Text(label, textAlign: TextAlign.center),
                ),
              ),
              gap(8),
              Text(
                collectionPage == CollectionScreen.importRecipe
                    ? 'Quelle bleibt erhalten · vor dem Speichern prüfen.'
                    : 'Persönliche Sammlung · lokal gespeichert.',
                textAlign: TextAlign.center,
                style: muted.copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
