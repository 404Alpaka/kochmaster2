import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/local_store.dart';
import '../../recipes/domain/recipe.dart';
import '../../shopping/domain/shopping_pantry.dart';
import '../domain/menu_event.dart';
import '../domain/menu_timing.dart';
import 'menu_schedule_page.dart';
import '../domain/menu_reuse.dart';
import '../domain/menu_leftovers.dart';
import '../domain/menu_preparation_task.dart';
import 'menu_alternative_editor.dart';
import 'menu_cost_page.dart';
import 'menu_tasks_page.dart';
import 'menu_leftovers_page.dart';

typedef SaveMenu = Future<String?> Function(MenuEvent event);

String menuDateLabel(DateTime date) => '${date.day}.${date.month}.${date.year}';
String menuPortions(double value) => value
    .toStringAsFixed(3)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');
String menuAmount(double value) => value
    .toStringAsFixed(3)
    .replaceFirst(RegExp(r'\.?0+$'), '')
    .replaceAll('.', ',');

class MenuEventsPage extends StatefulWidget {
  const MenuEventsPage({
    super.key,
    required this.initial,
    required this.initialDate,
    required this.catalog,
    required this.storagePrefix,
    required this.host,
    required this.allowRecipe,
    required this.onSave,
    required this.onDelete,
    required this.pantry,
    this.readOnly = false,
    this.cookingStoragePrefix,
    this.templates = const [],
    this.onSaveTemplate,
    this.onDeleteTemplate,
    this.onShare,
    this.onLeftovers,
    this.leftoverStoragePrefix = 'menu-leftover:',
    this.ledger = const {},
    this.costEstimates = const {},
    this.members = const {},
    this.scopeLabel = 'Privat',
    this.allowForGuests,
    this.onRefresh,
    this.onSwitchPrivate,
  });
  final List<MenuEvent> initial;
  final DateTime initialDate;
  final List<Recipe> catalog;
  final String storagePrefix;
  final MenuGuest host;
  final bool Function(Recipe) allowRecipe;
  final SaveMenu onSave;
  final Future<String?> Function(String id) onDelete;
  final List<Map<String, dynamic>> pantry;
  final bool readOnly;
  final String? cookingStoragePrefix;
  final List<MenuTemplate> templates;
  final Future<String?> Function(MenuTemplate)? onSaveTemplate;
  final Future<String?> Function(String)? onDeleteTemplate;
  final Future<String?> Function(MenuEvent)? onShare;
  final Future<String?> Function(MenuEvent, MenuLeftoverBatch)? onLeftovers;
  final String leftoverStoragePrefix, scopeLabel;
  final Map<String, double> ledger, costEstimates;
  final Map<String, String> members;
  final bool Function(Recipe, Set<String>)? allowForGuests;
  final Future<List<MenuEvent>> Function()? onRefresh;
  final VoidCallback? onSwitchPrivate;
  @override
  State<MenuEventsPage> createState() => _MenuEventsPageState();
}

class _MenuEventsPageState extends State<MenuEventsPage> {
  late final events = [...widget.initial];
  late final templates = [...widget.templates];
  late final localLedger = {...widget.ledger};
  String? error;
  bool busy = false;
  Future<String?> saveAndRemember(MenuEvent next) async {
    final failure = await widget.onSave(next);
    if (failure == null && mounted) {
      setState(() {
        events.removeWhere((e) => e.id == next.id);
        events.add(next);
      });
    }
    return failure;
  }

  Future<void> copy(MenuEvent source) async {
    var title = source.title, date = widget.initialDate, details = false;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Menü kopieren'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Neuer Anlass'),
                  onChanged: (v) => title = v.trim(),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final value = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (value != null) update(() => date = value);
                  },
                  child: Text(menuDateLabel(date)),
                ),
                CheckboxListTile(
                  title: const Text(
                    'Gästenamen und Ernährungsangaben mitkopieren',
                  ),
                  subtitle: const Text(
                    'Die Angaben müssen für den neuen Anlass erneut bestätigt werden.',
                  ),
                  value: details,
                  onChanged: (v) => update(() => details = v == true),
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
              onPressed: () {
                if (title.isNotEmpty) Navigator.pop(context, true);
              },
              child: const Text('Kopie als Entwurf öffnen'),
            ),
          ],
        ),
      ),
    );
    if (result != true || !mounted) return;
    await edit(
      null,
      seed: copyMenu(
        source,
        id: 'menu-${DateTime.now().microsecondsSinceEpoch}',
        date: date,
        title: title,
        keepGuestDetails: details,
      ),
    );
  }

  Future<void> saveTemplate(MenuEvent source) async {
    var name = source.title;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Als Menüvorlage speichern'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Rezepte, Portionen, Zeitangaben und Kostenschätzungen werden gespeichert. Gästenamen und Zuständigkeiten werden entfernt.',
            ),
            TextFormField(
              initialValue: name,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Name der Vorlage'),
              onChanged: (v) => name = v.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (name.isNotEmpty) Navigator.pop(context, true);
            },
            child: const Text('Vorlage speichern'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    final template = MenuTemplate.fromMenu(
      source,
      'template-${DateTime.now().microsecondsSinceEpoch}',
      name,
    );
    final failure = await widget.onSaveTemplate!(template);
    if (mounted) {
      setState(() {
        error = failure;
        if (failure == null) templates.add(template);
      });
    }
  }

  Future<void> openCosts(MenuEvent event) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MenuCostPage(
        initial: event,
        estimates: widget.costEstimates,
        readOnly: widget.readOnly,
        onSave: saveAndRemember,
      ),
    ),
  );
  Future<void> openTasks(MenuEvent event) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MenuTasksPage(
        initial: event,
        members: widget.members,
        readOnly: widget.readOnly,
        onSave: saveAndRemember,
      ),
    ),
  );
  Future<void> openLeftovers(MenuEvent event) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => MenuLeftoversPage(
            event: event,
            ledger: localLedger,
            storageKey: '${widget.leftoverStoragePrefix}${event.id}',
            onTransfer: (batch) async {
              final failure = await widget.onLeftovers!(event, batch);
              if (failure == null && mounted) {
                setState(
                  () => localLedger.putIfAbsent(
                    batch.ledgerKey(event),
                    () => batch.originalPortions,
                  ),
                );
              }
              return failure;
            },
          ),
        ),
      );
  Future<void> openSchedule(MenuEvent event) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MenuSchedulePage(
          initial: event,
          storageKey:
              '${widget.cookingStoragePrefix ?? '${widget.storagePrefix}cooking:'}${event.id}',
          readOnly: widget.readOnly,
          onSave: (next) async {
            final failure = await widget.onSave(next);
            if (failure == null && mounted) {
              setState(() {
                events.removeWhere((e) => e.id == next.id);
                events.add(next);
              });
            }
            return failure;
          },
        ),
      ),
    );
  }

  Future<void> edit(MenuEvent? event, {MenuEvent? seed}) async {
    final initial =
        seed ??
        event ??
        MenuEvent(
          id: 'menu-${DateTime.now().microsecondsSinceEpoch}',
          title: 'Essen mit Gästen',
          date: widget.initialDate,
          guests: [
            widget.host,
            const MenuGuest(id: 'guest-1', name: 'Gast 1'),
          ],
          courses: [],
        );
    final saved = await Navigator.of(context).push<MenuEvent>(
      MaterialPageRoute(
        builder: (_) => MenuEditorPage(
          initial: initial,
          catalog: widget.catalog,
          storageKey: '${widget.storagePrefix}${event?.id ?? 'new'}',
          isNew: event == null,
          readOnly: widget.readOnly,
          allowRecipe: widget.allowRecipe,
          allowForGuests: widget.allowForGuests,
          costEstimates: widget.costEstimates,
          pantry: widget.pantry,
          onSave: widget.onSave,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (saved != null) {
        events.removeWhere((e) => e.id == saved.id);
        events.add(saved);
      }
    });
  }

  Future<void> remove(MenuEvent event) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Menü entfernen?'),
        content: Text(
          '„${event.title}“ wird entfernt. Seine Zutaten zählen danach nicht mehr zum Einkauf.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Menü entfernen'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => busy = true);
    final failure = await widget.onDelete(event.id);
    if (!mounted) return;
    setState(() {
      busy = false;
      error = failure;
      if (failure == null) events.removeWhere((e) => e.id == event.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ordered = [...events]..sort((a, b) => a.date.compareTo(b.date));
    final resumable =
        LocalStore.instance.read('${widget.storagePrefix}new') != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gäste & Menüs'),
        actions: [
          if (widget.onRefresh != null)
            IconButton(
              tooltip: 'Menüs neu laden',
              onPressed: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      try {
                        final values = await widget.onRefresh!();
                        if (mounted) {
                          setState(() {
                            events
                              ..clear()
                              ..addAll(values);
                            error = null;
                          });
                        }
                      } catch (_) {
                        if (mounted) {
                          setState(
                            () => error =
                                'Menüs konnten nicht neu geladen werden.',
                          );
                        }
                      } finally {
                        if (mounted) setState(() => busy = false);
                      }
                    },
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                'Gemeinsam genießen',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Plane einen Anlass, deine Gäste und bis zu drei Gänge. Bestätigte Menüs ergänzen den Wocheneinkauf dieses Bereichs.',
              ),
              const SizedBox(height: 8),
              Text(
                widget.scopeLabel == 'Privat'
                    ? 'Privat · Gästeangaben werden nicht im Haushalt geteilt.'
                    : '${widget.scopeLabel} · Menü und Gästeangaben sind im Haushalt sichtbar.',
              ),
              if (widget.onSwitchPrivate != null)
                TextButton(
                  onPressed: widget.onSwitchPrivate,
                  child: const Text('Zum privaten Bereich'),
                ),
              const SizedBox(height: 20),
              if (!widget.readOnly && templates.isNotEmpty) ...[
                Text(
                  'Deine Menüvorlagen',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final template in templates)
                  ListTile(
                    title: Text(template.name),
                    subtitle: const Text('Für einen neuen Anlass verwenden'),
                    onTap: () => edit(
                      null,
                      seed: copyMenu(
                        template.prototype,
                        id: 'menu-${DateTime.now().microsecondsSinceEpoch}',
                        date: widget.initialDate,
                        title: template.name,
                      ),
                    ),
                    trailing: widget.onDeleteTemplate == null
                        ? null
                        : IconButton(
                            tooltip: 'Vorlage entfernen',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final failure = await widget.onDeleteTemplate!(
                                template.id,
                              );
                              if (mounted) {
                                setState(() {
                                  error = failure;
                                  if (failure == null) {
                                    templates.removeWhere(
                                      (t) => t.id == template.id,
                                    );
                                  }
                                });
                              }
                            },
                          ),
                  ),
              ],
              if (widget.readOnly)
                const Text(
                  'Gespeicherte Menüs sind lesbar. Zum Bearbeiten benötigst du Bearbeitungsrechte und eine Verbindung.',
                ),
              if (!widget.readOnly)
                FilledButton.icon(
                  key: const ValueKey('new-menu'),
                  onPressed: busy ? null : () => edit(null),
                  icon: const Icon(Icons.add),
                  label: Text(
                    resumable ? 'Menüentwurf fortsetzen' : 'Menü planen',
                  ),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              if (ordered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Text(
                    'Ein Samstagabend, ein Geburtstag oder einfach Besuch: Hier ist Platz für dein erstes Menü.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final event in ordered)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${menuDateLabel(event.date)} · ${event.timeLabel} Uhr · ${event.guests.length} Personen',
                        ),
                        const SizedBox(height: 6),
                        Text(
                          event.confirmed
                              ? 'Bestätigt · Zutaten im Wocheneinkauf'
                              : 'Entwurf · Noch ohne Einkauf',
                        ),
                        Text(
                          event.totalCost == null
                              ? 'Kosten noch unvollständig · bekannte Teilsumme ${menuEuro(event.knownCost)}'
                              : 'Ca. ${menuEuro(event.totalCost!)} gesamt · ${menuEuro(event.costPerGuest!)} pro Person',
                        ),
                        const SizedBox(height: 8),
                        for (final type in MenuCourseType.values)
                          for (final course in event.courses.where(
                            (c) => c.type == type,
                          ))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                '${type.label}: ${course.recipe.name} · ${menuPortions(course.portions)} Portionen',
                              ),
                            ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (!widget.readOnly)
                              TextButton.icon(
                                onPressed: busy ? null : () => copy(event),
                                icon: const Icon(Icons.copy),
                                label: const Text('Kopieren'),
                              ),
                            if (!widget.readOnly &&
                                widget.onSaveTemplate != null)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => saveTemplate(event),
                                child: const Text('Als Vorlage speichern'),
                              ),
                            TextButton(
                              onPressed: busy ? null : () => openCosts(event),
                              child: const Text('Kosten & Budget'),
                            ),
                            TextButton(
                              onPressed: busy ? null : () => openTasks(event),
                              child: const Text('Aufgaben'),
                            ),
                            if (!widget.readOnly &&
                                event.confirmed &&
                                widget.onLeftovers != null)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => openLeftovers(event),
                                child: const Text('Menüreste'),
                              ),
                            if (!widget.readOnly && widget.onShare != null)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () async {
                                        setState(() => busy = true);
                                        final failure = await widget.onShare!(
                                          event,
                                        );
                                        if (mounted) {
                                          setState(() {
                                            busy = false;
                                            error = failure;
                                          });
                                        }
                                      },
                                child: const Text('Im Haushalt teilen'),
                              ),
                            TextButton.icon(
                              onPressed: busy ? null : () => edit(event),
                              icon: const Icon(Icons.restaurant_menu),
                              label: Text(
                                widget.readOnly
                                    ? 'Menü ansehen'
                                    : 'Menü bearbeiten',
                              ),
                            ),
                            if (event.courses.isNotEmpty)
                              TextButton.icon(
                                onPressed: busy
                                    ? null
                                    : () => openSchedule(event),
                                icon: const Icon(Icons.schedule),
                                label: const Text('Kochzeitplan'),
                              ),
                            if (event.confirmed && !widget.readOnly)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => Navigator.pop(context, event.date),
                                child: const Text('Zum Wocheneinkauf'),
                              ),
                            if (!widget.readOnly)
                              IconButton(
                                tooltip: 'Menü ${event.title} entfernen',
                                onPressed: busy ? null : () => remove(event),
                                icon: const Icon(Icons.delete_outline),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class MenuEditorPage extends StatefulWidget {
  const MenuEditorPage({
    super.key,
    required this.initial,
    required this.catalog,
    required this.storageKey,
    required this.allowRecipe,
    required this.onSave,
    required this.pantry,
    this.isNew = false,
    this.readOnly = false,
    this.allowForGuests,
    this.costEstimates = const {},
  });
  final MenuEvent initial;
  final List<Recipe> catalog;
  final String storageKey;
  final bool isNew, readOnly;
  final bool Function(Recipe, Set<String>)? allowForGuests;
  final Map<String, double> costEstimates;
  final bool Function(Recipe) allowRecipe;
  final SaveMenu onSave;
  final List<Map<String, dynamic>> pantry;
  @override
  State<MenuEditorPage> createState() => _MenuEditorPageState();
}

class _MenuEditorPageState extends State<MenuEditorPage> {
  late String id;
  late final TextEditingController title;
  late DateTime date;
  late TimeOfDay time;
  late List<MenuGuest> guests;
  late MenuKitchen kitchen;
  late final Map<String, MenuCourse> courses;
  late final List<MenuPreparationTask> tasks;
  double? budget;
  bool busy = false, useStock = true;
  String? error;
  bool restored = false;

  String get base => widget.isNew ? 'new' : jsonEncode(widget.initial.toJson());
  @override
  void initState() {
    super.initState();
    var initial = widget.initial;
    if (!widget.readOnly) {
      try {
        final raw = LocalStore.instance.read(widget.storageKey);
        if (raw != null && raw.length < 500000) {
          final data = jsonDecode(raw) as Map<String, dynamic>;
          if (data['base'] == base) {
            initial = MenuEvent.fromJson(
              Map<String, dynamic>.from(data['event'] as Map),
            );
            restored = true;
          }
        }
      } catch (_) {
        /* An incomplete local copy never replaces the saved menu. */
      }
    }
    id = initial.id;
    title = TextEditingController(text: initial.title);
    date = initial.date;
    time = TimeOfDay(hour: initial.hour, minute: initial.minute);
    guests = [...initial.guests];
    kitchen = initial.kitchen;
    courses = {for (final course in initial.courses) course.key: course};
    tasks = [...initial.tasks];
    budget = initial.budget;
  }

  MenuEvent event({bool confirmed = false}) => MenuEvent(
    id: id,
    title: title.text.trim(),
    date: date,
    guests: [...guests],
    courses: [
      for (final type in MenuCourseType.values)
        ...courses.values.where((c) => c.type == type),
    ],
    hour: time.hour,
    minute: time.minute,
    confirmed: confirmed,
    kitchen: kitchen,
    tasks: tasks,
    budget: budget,
  );
  void change(VoidCallback action) {
    setState(() {
      action();
      error = null;
    });
    final snapshot = event();
    if (snapshot.validation() == null) {
      LocalStore.instance.writeLater(
        widget.storageKey,
        jsonEncode({'base': base, 'event': snapshot.toJson()}),
      );
    }
  }

  Future<void> save(bool confirm) async {
    if (busy || widget.readOnly) return;
    final next = event(confirmed: confirm);
    final problem = next.validation(
      forConfirmation: confirm,
      allowedForGuests: (r, ids) =>
          widget.allowForGuests?.call(r, ids) ?? widget.allowRecipe(r),
    );
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final failure = await widget.onSave(next);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        busy = false;
        error = failure;
      });
      return;
    }
    try {
      await LocalStore.instance.write(widget.storageKey, null);
    } catch (_) {
      /* Saved menu is authoritative. */
    }
    if (mounted) Navigator.pop(context, next);
  }

  void resizeGuests(bool children, int delta) {
    final before = event();
    final count = guests.where((g) => g.isChild == children).length;
    if ((!children && count + delta < 1) ||
        count + delta < 0 ||
        count + delta > 30 ||
        guests.length + delta > 60) {
      return;
    }
    change(() {
      if (delta > 0) {
        guests.add(
          MenuGuest(
            id: 'guest-${DateTime.now().microsecondsSinceEpoch}',
            name: children ? 'Kind ${count + 1}' : 'Gast $count',
            isChild: children,
          ),
        );
      } else {
        guests.removeAt(guests.lastIndexWhere((g) => g.isChild == children));
      }
      for (final entry in courses.entries.toList()) {
        final oldTargets = before.guestsFor(entry.value);
        final targets = oldTargets.intersection(
          guests.map((g) => g.id).toSet(),
        );
        final added = guests
            .map((g) => g.id)
            .toSet()
            .difference(before.guests.map((g) => g.id).toSet());
        if (before.courses.firstWhere((c) => c.type == entry.value.type).key ==
            entry.key) {
          targets.addAll(added);
        }
        if (targets.isEmpty) {
          courses.remove(entry.key);
          continue;
        }
        courses[entry.key] = entry.value.copyWith(
          guestIds: targets,
          portions: entry.value.portions == oldTargets.length
              ? targets.length.toDouble()
              : entry.value.portions,
        );
      }
    });
  }

  Future<void> editGuest(int index) async {
    final existing = guests[index];
    var name = existing.name, diet = existing.diet;
    final exclusions = {...existing.exclusions};
    var confirmed = existing.rulesKnown;
    final result = await showDialog<MenuGuest>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Gast & Ernährungswünsche'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  initialValue: name,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Name'),
                  onChanged: (v) => name = v.trim(),
                ),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: diet,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Ernährungsweise',
                  ),
                  items: [
                    for (final d in ['Ohne Einschränkung', ...planningDiets])
                      DropdownMenuItem(value: d, child: Text(d)),
                  ],
                  onChanged: (v) => update(() {
                    diet = v!;
                    confirmed = false;
                  }),
                ),
                const SizedBox(height: 12),
                const Text('Feste Ausschlüsse'),
                for (final allergen in planningAllergens)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(allergen),
                    value: exclusions.contains(allergen),
                    onChanged: (v) => update(() {
                      v == true
                          ? exclusions.add(allergen)
                          : exclusions.remove(allergen);
                      confirmed = false;
                    }),
                  ),
                for (final extra in exclusions.where(
                  (e) => !planningAllergens.contains(e),
                ))
                  Text('Weiterer fester Ausschluss: $extra'),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: confirmed,
                  title: const Text('Angaben mit dem Gast geprüft'),
                  onChanged: (v) => update(() => confirmed = v == true),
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
                if (name.isEmpty) return;
                Navigator.pop(
                  context,
                  MenuGuest(
                    id: existing.id,
                    name: name,
                    isChild: existing.isChild,
                    diet: diet,
                    exclusions: exclusions,
                    confirmed: confirmed,
                  ),
                );
              },
              child: const Text('Übernehmen'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) change(() => guests[index] = result);
  }

  Future<void> choose(MenuCourseType type, {MenuCourse? existing}) async {
    final targets = existing == null
        ? guests.map((g) => g.id).toSet()
        : event().guestsFor(existing);
    final selected = await Navigator.of(context).push<Recipe>(
      MaterialPageRoute(
        builder: (_) => MenuRecipePickerPage(
          type: type,
          catalog: widget.catalog,
          allowed: (r) =>
              (widget.allowForGuests?.call(r, targets) ??
                  widget.allowRecipe(r)) &&
              guests
                  .where((g) => targets.contains(g.id))
                  .every((g) => g.allows(r)),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    final old = existing ?? courses[type.name];
    final price = old?.recipe.id == selected.id
        ? old?.costPerPortion
        : widget.costEstimates[selected.id];
    change(
      () => courses[old?.key ?? type.name] = old == null
          ? MenuCourse(
              type: type,
              recipe: selected,
              portions: guests.length.toDouble(),
              costPerPortion: widget.costEstimates[selected.id],
            )
          : old.copyWith(
              recipe: selected,
              clearTiming:
                  old.timing?.recipeSignature != menuRecipeSignature(selected),
              costPerPortion: price,
              clearCost: price == null,
            ),
    );
  }

  Future<void> editPortions(MenuCourse course) async {
    var text = menuPortions(course.portions);
    final form = GlobalKey<FormState>();
    final result = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Portionen · ${course.type.label}'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: text,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Portionen',
              helperText: 'Auch halbe Portionen sind möglich, z. B. 4,5.',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) => text = v,
            validator: (_) {
              final value = double.tryParse(text.replaceAll(',', '.'));
              return value == null ||
                      !value.isFinite ||
                      value <= 0 ||
                      value > 120
                  ? 'Bitte mehr als 0 und höchstens 120 eingeben.'
                  : null;
            },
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
                Navigator.pop(context, double.parse(text.replaceAll(',', '.')));
              }
            },
            child: const Text('Übernehmen'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      change(() => courses[course.key] = course.copyWith(portions: result));
    }
  }

  Future<void> alternative(MenuCourse course) async {
    final result = await addMenuAlternative(
      context,
      event(),
      course,
      widget.catalog,
      (recipe, ids) =>
          widget.allowForGuests?.call(recipe, ids) ??
          widget.allowRecipe(recipe),
    );
    if (result != null && mounted) {
      change(
        () => courses
          ..clear()
          ..addEntries(result.map((c) => MapEntry(c.key, c))),
      );
    }
  }

  Future<void> removeCourse(MenuCourse course) async {
    final siblings = courses.values
        .where((c) => c.type == course.type && c.key != course.key)
        .toList();
    if (siblings.isNotEmpty) {
      final target = siblings.first;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Variante entfernen?'),
          content: Text(
            'Die Gäste und ${menuPortions(course.portions)} Portionen wechseln zu „${target.recipe.name}“. Bitte prüfe danach die Mengen und Ernährungswünsche.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Variante entfernen'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
      final ids = event().guestsFor(target).union(event().guestsFor(course));
      change(() {
        courses[target.key] = target.copyWith(
          guestIds: ids,
          portions: target.portions + course.portions,
        );
        courses.remove(course.key);
      });
    } else {
      change(() => courses.remove(course.key));
    }
  }

  Widget courseBlock(MenuCourse course) {
    final current = event(), targets = event().guestsFor(course);
    final allowed =
        (widget.allowForGuests?.call(course.recipe, targets) ??
            widget.allowRecipe(course.recipe)) &&
        current.courseRulesAllow(course);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          course.recipe.name,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          '${course.recipe.minutes} Min. · ${menuPortions(course.portions)} Portionen',
        ),
        Text(
          'Für: ${guests.where((g) => targets.contains(g.id)).map((g) => g.name).join(', ')}',
        ),
        if (!allowed)
          Text(
            'Bitte anderes Rezept wählen: Passt nicht zu den Ernährungsregeln dieser Gäste.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            TextButton(
              onPressed: busy || widget.readOnly
                  ? null
                  : () => choose(course.type, existing: course),
              child: const Text('Rezept ändern'),
            ),
            TextButton(
              key: ValueKey('menu-portions-${course.key}'),
              onPressed: busy || widget.readOnly
                  ? null
                  : () => editPortions(course),
              child: const Text('Portionen'),
            ),
            if (targets.length >= 2)
              TextButton(
                key: ValueKey('menu-alternative-${course.key}'),
                onPressed: busy || widget.readOnly
                    ? null
                    : () => alternative(course),
                child: const Text('Alternative für Gäste'),
              ),
            IconButton(
              tooltip: '${course.type.label} entfernen',
              onPressed: busy || widget.readOnly
                  ? null
                  : () => removeCourse(course),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Zutaten & Zubereitung'),
          children: [
            for (final item in course.ingredients)
              ListTile(
                dense: true,
                title: Text(item.name),
                trailing: Text('${menuAmount(item.quantity)} ${item.unit}'),
              ),
            for (final step in course.steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(step),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget countRow(String label, int value, bool children) => Row(
    children: [
      Expanded(child: Text(label)),
      IconButton(
        key: ValueKey('menu-${children ? 'children' : 'adults'}-less'),
        tooltip: 'Weniger $label',
        onPressed: busy || widget.readOnly || value <= (children ? 0 : 1)
            ? null
            : () => resizeGuests(children, -1),
        icon: const Icon(Icons.remove),
      ),
      Text('$value', style: Theme.of(context).textTheme.titleMedium),
      IconButton(
        key: ValueKey('menu-${children ? 'children' : 'adults'}-more'),
        tooltip: 'Mehr $label',
        onPressed: busy || widget.readOnly || value >= 30 || guests.length >= 60
            ? null
            : () => resizeGuests(children, 1),
        icon: const Icon(Icons.add),
      ),
    ],
  );
  Widget block(String heading, List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(heading, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final current = event();
    final purchases = shoppingPurchases(
      items: current.ingredients,
      recipeDemand: current.ingredients,
      pantry: widget.pantry,
      today: DateTime.now(),
      useStock: useStock,
    );
    final allKnown = guests.every((g) => g.rulesKnown);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.readOnly ? 'Dein Menü' : 'Menü planen'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (restored)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Dein lokaler Entwurf wurde wiederhergestellt.',
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Privat · Die Gästezahl enthält dich und alle Gastgeber. Jeder Gang ist optional.',
                  ),
                ),
                block('1. Dein Anlass', [
                  TextField(
                    key: const ValueKey('menu-title'),
                    controller: title,
                    maxLength: 100,
                    readOnly: busy || widget.readOnly,
                    decoration: const InputDecoration(labelText: 'Anlass'),
                    onChanged: (_) => change(() {}),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('menu-date'),
                        onPressed: busy || widget.readOnly
                            ? null
                            : () async {
                                final selected = await showDatePicker(
                                  context: context,
                                  initialDate: date,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2100),
                                );
                                if (selected != null && mounted) {
                                  change(() => date = selected);
                                }
                              },
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(menuDateLabel(date)),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy || widget.readOnly
                            ? null
                            : () async {
                                final selected = await showTimePicker(
                                  context: context,
                                  initialTime: time,
                                  builder: (context, child) => MediaQuery(
                                    data: MediaQuery.of(context)
                                        .copyWith(alwaysUse24HourFormat: true),
                                    child: child!,
                                  ),
                                );
                                if (selected != null && mounted) {
                                  change(() => time = selected);
                                }
                              },
                        icon: const Icon(Icons.schedule),
                        label: Text('${current.timeLabel} Uhr'),
                      ),
                    ],
                  ),
                ]),
                block('2. Deine Gäste', [
                  countRow('Erwachsene', current.adults, false),
                  countRow('Kinder', current.children, true),
                  const Text(
                    'Alle zählen zunächst als eine Portion. Kleinere Portionen kannst du je Gang einstellen.',
                  ),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    key: const ValueKey('menu-guest-rules'),
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Namen & Ernährungswünsche'),
                    subtitle: Text(
                      allKnown
                          ? 'Alle Angaben bestätigt'
                          : '${guests.where((g) => !g.rulesKnown).length} Angaben noch offen',
                    ),
                    children: [
                      for (var index = 0; index < guests.length; index++)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(guests[index].name),
                          subtitle: Text(
                            '${guests[index].diet}${guests[index].exclusions.isEmpty ? '' : ' · Ohne ${guests[index].exclusions.join(', ')}'} · ${guests[index].rulesKnown ? 'bestätigt' : 'noch prüfen'}',
                          ),
                          trailing: widget.readOnly
                              ? null
                              : const Icon(Icons.edit_outlined),
                          onTap: busy || widget.readOnly
                              ? null
                              : () => editGuest(index),
                        ),
                    ],
                  ),
                  CheckboxListTile(
                    key: const ValueKey('menu-confirm-guests'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Ich habe die Angaben für alle Gäste geprüft',
                    ),
                    subtitle: const Text(
                      'Voreingestellt ist „Ohne Einschränkung“. Abweichende Wünsche bitte oben eintragen.',
                    ),
                    value: allKnown,
                    onChanged: busy || widget.readOnly
                        ? null
                        : (v) => change(() {
                            guests = [
                              for (final g in guests)
                                MenuGuest(
                                  id: g.id,
                                  name: g.name,
                                  isChild: g.isChild,
                                  diet: g.diet,
                                  exclusions: g.exclusions,
                                  confirmed: v == true,
                                ),
                            ];
                          }),
                  ),
                ]),
                block('3. Deine Gänge', [
                  for (final type in MenuCourseType.values) ...[
                    Text(
                      type.label,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    for (final course in courses.values.where(
                      (c) => c.type == type,
                    ))
                      courseBlock(course),
                    if (!courses.values.any((c) => c.type == type))
                      OutlinedButton.icon(
                        key: ValueKey('menu-choose-${type.name}'),
                        onPressed: busy || widget.readOnly
                            ? null
                            : () => choose(type),
                        icon: const Icon(Icons.add),
                        label: Text('${type.label} auswählen'),
                      ),
                    const SizedBox(height: 18),
                  ],
                ]),
                block('4. Einkauf prüfen', [
                  if (courses.isEmpty)
                    const Text(
                      'Wähle einen Gang, um die gemeinsamen Zutaten zu sehen.',
                    ),
                  if (courses.isNotEmpty) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Vorrat berücksichtigen'),
                      value: useStock,
                      onChanged: (v) => setState(() => useStock = v),
                    ),
                    const Text(
                      'Vorschau nur für dieses Menü. Im Wocheneinkauf werden alle Gerichte gemeinsam abgeglichen; Vorrat wird einmal abgezogen.',
                    ),
                    const SizedBox(height: 8),
                    for (final purchase in purchases)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(purchase.item.name),
                        subtitle: purchase.stockQuantity > 0
                            ? Text(
                                '${menuAmount(purchase.stockQuantity)} ${purchase.item.unit} im Vorrat',
                              )
                            : null,
                        trailing: Text(
                          purchase.quantity == 0
                              ? 'Vorhanden'
                              : '${menuAmount(purchase.quantity)} ${purchase.item.unit}',
                        ),
                      ),
                    const SizedBox(height: 8),
                    const Text(
                      'Das Menü ergänzt deine regulären Abendessen. Beide zählen zum Einkauf. Entwürfe zählen erst nach „Menü bestätigen“.',
                    ),
                  ],
                ]),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                if (!widget.readOnly) ...[
                  FilledButton.icon(
                    key: const ValueKey('menu-confirm'),
                    onPressed: busy ? null : () => save(true),
                    icon: const Icon(Icons.check),
                    label: Text(
                      busy ? 'Wird gespeichert …' : 'Menü bestätigen',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    key: const ValueKey('menu-save-draft'),
                    onPressed: busy ? null : () => save(false),
                    child: const Text('Als Entwurf speichern'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Änderungen bleiben bis zum Speichern als lokaler Entwurf auf diesem Gerät erhalten.',
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }
}

class MenuRecipePickerPage extends StatefulWidget {
  const MenuRecipePickerPage({
    super.key,
    required this.type,
    required this.catalog,
    required this.allowed,
  });
  final MenuCourseType type;
  final List<Recipe> catalog;
  final bool Function(Recipe) allowed;
  @override
  State<MenuRecipePickerPage> createState() => _MenuRecipePickerPageState();
}

class _MenuRecipePickerPageState extends State<MenuRecipePickerPage> {
  String query = '';
  bool all = false;
  @override
  Widget build(BuildContext context) {
    final eligible = widget.catalog.where(
      (r) =>
          (widget.type == MenuCourseType.dessert || isDinnerRecipe(r)) &&
          r.servings > 0 &&
          r.ingredients.isNotEmpty &&
          widget.allowed(r),
    );
    final matches =
        eligible
            .where(
              (r) =>
                  (all || widget.type.suggests(r)) &&
                  '${r.name} ${r.ingredients.map((i) => i.name).join(' ')}'
                      .toLowerCase()
                      .contains(query.toLowerCase()),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      appBar: AppBar(title: Text('${widget.type.label} auswählen')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Rezept oder Zutat suchen',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => query = v.trim()),
                ),
              ),
              SwitchListTile(
                title: const Text('Alle Rezeptkategorien anzeigen'),
                subtitle: const Text('Ernährungsregeln gelten weiterhin.'),
                value: all,
                onChanged: (v) => setState(() => all = v),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (matches.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Keine passenden Rezepte. Suche anders oder zeige alle Kategorien. Bei festen Ausschlüssen sind entsprechend geprüfte Rezepte nötig.',
                        ),
                      ),
                    for (final recipe in matches)
                      Card(
                        child: ListTile(
                          title: Text(recipe.name),
                          subtitle: Text(
                            '${recipe.minutes} Min. · ${recipe.ingredients.map((i) => i.name).take(4).join(' · ')}',
                          ),
                          trailing: const Icon(Icons.add_circle_outline),
                          onTap: () => Navigator.pop(context, recipe),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
