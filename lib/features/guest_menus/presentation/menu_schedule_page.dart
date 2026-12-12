import '../../../core/formatters.dart';

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/local_store.dart';
import '../../meal_planning/domain/cooking_timer.dart';
import '../domain/menu_cooking_progress.dart';
import '../domain/menu_event.dart';
import '../domain/menu_schedule.dart';
import '../domain/menu_timing.dart';
import 'menu_timing_editor.dart';

String _clock(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
String _day(DateTime date) => formatDisplayDate(date);
String _duration(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

class MenuSchedulePage extends StatefulWidget {
  const MenuSchedulePage({
    super.key,
    required this.initial,
    required this.storageKey,
    required this.onSave,
    this.readOnly = false,
  });
  final MenuEvent initial;
  final String storageKey;
  final Future<String?> Function(MenuEvent) onSave;
  final bool readOnly;
  @override
  State<MenuSchedulePage> createState() => _MenuSchedulePageState();
}

class _MenuSchedulePageState extends State<MenuSchedulePage>
    with WidgetsBindingObserver {
  late MenuEvent event;
  late MenuSchedule schedule;
  late MenuCookingProgress progress;
  MenuEvent? pendingEvent;
  Timer? ticker;
  int? lastMinute;
  bool busy = false;
  String? error, restoreNotice, timerNotice;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    event = widget.initial;
    schedule = MenuSchedule(event);
    progress = MenuCookingProgress(schedule.signature);
    try {
      final raw = LocalStore.instance.read(widget.storageKey);
      if (raw != null && raw.length < 200000) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final saved = MenuCookingProgress.fromJson(data);
        if (saved.signature == schedule.signature) {
          progress = saved;
          progress.completed.retainAll(schedule.tasks.map((t) => t.key));
          if (data['pending_event'] is Map) {
            final pending = MenuEvent.fromJson(
              Map<String, dynamic>.from(data['pending_event'] as Map),
            );
            if (pending.id == event.id) pendingEvent = pending;
          }
        } else {
          restoreNotice = 'Das Menü oder seine Zeiten wurden geändert. Frühere Timer und Erledigt-Markierungen gelten für diesen Ablauf nicht mehr.';
        }
      }
    } catch (_) {
      restoreNotice = 'Der gespeicherte Kochfortschritt konnte nicht gelesen werden. Bitte prüfe deine Schritte und Timer.';
    }
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) tick();
    });
  }

  void persistProgress() => LocalStore.instance.writeLater(
    widget.storageKey,
    jsonEncode({
      ...progress.toJson(),
      if (pendingEvent != null) 'pending_event': pendingEvent!.toJson(),
    }),
  );
  void tick() {
    if (!mounted) return;
    final ended = progress.announceElapsed();
    if (ended.isNotEmpty) {
      timerNotice =
          'Timer beendet: ${ended.join(', ')}. Bitte den Schritt prüfen und selbst als erledigt markieren.';
      persistProgress();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(timerNotice!)));
    }
    final minute = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final minuteChanged = minute != lastMinute;
    lastMinute = minute;
    if (ended.isNotEmpty ||
        minuteChanged ||
        progress.timers.values.any((t) => t.timer.running)) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) tick();
  }

  void toggleTask(MenuTask task, bool done) => setState(() {
    done
        ? progress.completed.add(task.key)
        : progress.completed.remove(task.key);
    persistProgress();
  });
  void taskTimer(MenuTask task) {
    if (busy) return;
    if (!progress.timers.containsKey(task.key) &&
        progress.timers.length >= 24) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Es können höchstens 24 Timer gleichzeitig gespeichert werden.',
          ),
        ),
      );
      return;
    }
    setState(() {
      progress.timers
          .putIfAbsent(
            task.key,
            () => MenuNamedTimer(task.label, CookingTimer(task.minutes * 60)),
          )
          .timer
          .toggle();
      persistProgress();
    });
  }

  Future<void> saveEvent(MenuEvent next) async {
    if (busy || widget.readOnly) return;
    final nextSchedule = MenuSchedule(next);
    if (nextSchedule.signature == schedule.signature) return;
    if (progress.completed.isNotEmpty || progress.timers.isNotEmpty) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Kochzeitplan neu berechnen?'),
          content: const Text(
            'Die bisherigen Timer und Erledigt-Markierungen dieses Menüs werden auf diesem Gerät zurückgesetzt.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Neu berechnen'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    String? failure;
    try {
      failure = await widget.onSave(next);
    } catch (_) {
      failure = 'Die Zeitangaben konnten nicht gespeichert werden. Bitte erneut versuchen.';
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      error = failure;
      if (failure == null) {
        event = next;
        schedule = nextSchedule;
        progress = MenuCookingProgress(schedule.signature);
        timerNotice = null;
        restoreNotice = null;
        pendingEvent = null;
        persistProgress();
      } else {
        pendingEvent = next;
        persistProgress();
      }
    });
  }

  Future<void> editTiming(MenuCourse course) async {
    final editable = pendingEvent ?? event;
    final currentCourse = editable.courses.firstWhere(
      (c) => c.key == course.key,
    );
    final timing = await editMenuTiming(context, editable, currentCourse);
    if (timing == null || !mounted) return;
    await saveEvent(
      editable.withSchedule(
        courses: [
          for (final current in editable.courses)
            if (current.key == course.key)
              current.copyWith(timing: timing)
            else
              current,
        ],
      ),
    );
  }

  Future<void> editKitchen() async {
    final form = GlobalKey<FormState>();
    final editable = pendingEvent ?? event;
    final values = [
      editable.kitchen.people,
      editable.kitchen.hobs,
      editable.kitchen.ovenSlots,
    ];
    final result = await showDialog<MenuKitchen>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Deine Küche'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'So viele Aufgaben können gleichzeitig stattfinden. Ofenplätze müssen unabhängig nutzbar sein; Temperatur und Zubehör bitte zusätzlich prüfen.',
                ),
                for (var index = 0; index < 3; index++)
                  TextFormField(
                    initialValue: '${values[index]}',
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: [
                        'Helfende Personen',
                        'Kochfelder',
                        'Unabhängige Ofenplätze',
                      ][index],
                    ),
                    onChanged: (v) => values[index] = int.tryParse(v) ?? -1,
                    validator: (_) =>
                        values[index] < (index == 0 ? 1 : 0) ||
                            values[index] > 12
                        ? 'Bitte ${index == 0 ? '1' : '0'} bis 12 eingeben.'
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
                Navigator.pop(
                  context,
                  MenuKitchen(
                    people: values[0],
                    hobs: values[1],
                    ovenSlots: values[2],
                  ),
                );
              }
            },
            child: const Text('Küche übernehmen'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      await saveEvent(editable.withSchedule(kitchen: result));
    }
  }

  Future<void> addTimer() async {
    if (busy || progress.timers.length >= 24) return;
    var label = '', minutes = '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<MenuNamedTimer>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Weiterer Timer'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const ValueKey('menu-timer-name'),
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Name'),
                  onChanged: (v) => label = v.trim(),
                  validator: (_) =>
                      label.isEmpty ? 'Bitte benenne den Timer.' : null,
                ),
                TextFormField(
                  key: const ValueKey('menu-timer-minutes'),
                  decoration: const InputDecoration(
                    labelText: 'Dauer in Minuten',
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (v) => minutes = v.trim(),
                  validator: (_) {
                    final n = int.tryParse(minutes);
                    return n == null || n < 1 || n > 1440
                        ? 'Bitte 1 bis 1.440 Minuten eingeben.'
                        : null;
                  },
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
                Navigator.pop(
                  context,
                  MenuNamedTimer(label, CookingTimer(int.parse(minutes) * 60)),
                );
              }
            },
            child: const Text('Timer starten'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      setState(() {
        result.timer.toggle();
        progress.timers['manual:${DateTime.now().microsecondsSinceEpoch}'] =
            result;
        persistProgress();
      });
    }
  }

  String taskTime(MenuTask task) => task.previousDay
      ? '${_day(task.start)} · Vortag, Zeit frei wählbar'
      : '${_day(task.start)} · ${_clock(task.start)} Uhr';
  Widget taskCard(MenuTask task, {bool next = false}) {
    final done = progress.completed.contains(task.key);
    final late =
        !task.previousDay && task.start.isBefore(DateTime.now()) && !done;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (next)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Als Nächstes',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            Text(taskTime(task), style: Theme.of(context).textTheme.labelLarge),
            Text(task.label, style: Theme.of(context).textTheme.titleMedium),
            Text(task.course.recipe.name),
            if (task.minutes > 0) Text('${task.minutes} Min.'),
            if (task.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(task.note),
              ),
            if (late)
              const Text(
                'Die geplante Startzeit ist erreicht. Prüfe deinen tatsächlichen Fortschritt.',
              ),
            CheckboxListTile(
              key: ValueKey('menu-task-${next ? 'next-' : ''}${task.key}'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Schritt erledigt'),
              value: done,
              onChanged: busy ? null : (v) => toggleTask(task, v == true),
            ),
            if (task.minutes > 0)
              OutlinedButton.icon(
                onPressed: busy ? null : () => taskTimer(task),
                icon: const Icon(Icons.timer_outlined),
                label: Text(
                  progress.timers[task.key]?.timer.running == true
                      ? 'Timer pausieren'
                      : 'Timer starten / fortsetzen',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget timerCard(String key, MenuNamedTimer named) {
    final timer = named.timer;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(named.label, style: Theme.of(context).textTheme.titleMedium),
            Text(
              _duration(timer.remaining),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              timer.running
                  ? 'Läuft'
                  : timer.started && timer.remaining == 0
                  ? 'Beendet – bitte prüfen'
                  : timer.started
                  ? 'Pausiert'
                  : 'Bereit',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          timer.toggle();
                          persistProgress();
                        }),
                  child: Text(
                    timer.running
                        ? 'Pause'
                        : timer.remaining == 0
                        ? 'Neu starten'
                        : 'Starten / Fortsetzen',
                  ),
                ),
                TextButton(
                  onPressed: busy || timer.seconds + 60 > 86400
                      ? null
                      : () => setState(() {
                          timer.addMinute();
                          persistProgress();
                        }),
                  child: const Text('+1 Minute'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          timer.reset();
                          persistProgress();
                        }),
                  child: const Text('Zurücksetzen'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          progress.timers.remove(key);
                          persistProgress();
                        }),
                  child: const Text('Entfernen'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final next = schedule.nextTask(progress.completed);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Kochzeitplan')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  event.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text('${_day(event.date)} · Essen ab ${event.timeLabel} Uhr'),
                const SizedBox(height: 12),
                const Text(
                  'Startzeiten entstehen aus deinen bestätigten Zeiten für die geplanten Portionen. Zeitbedarf wird nicht automatisch mit der Portionszahl multipliziert.',
                ),
                if (!event.confirmed)
                  const Text(
                    'Menüentwurf · Der Einkauf zählt erst nach der Menübestätigung.',
                  ),
                if (widget.readOnly)
                  const Text(
                    'Gespeicherter Zeitplan · Bearbeiten ist derzeit nicht möglich. Timer und Häkchen bleiben auf diesem Gerät.',
                  ),
                if (restoreNotice != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(restoreNotice!),
                  ),
                ValueListenableBuilder<String?>(
                  valueListenable: LocalStore.instance.issue,
                  builder: (_, issue, _) => issue == null
                      ? const SizedBox()
                      : Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(issue),
                        ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (pendingEvent != null) ...[
                  const Text(
                    'Zeitangaben sind noch nicht gespeichert. Der bisherige Ablauf gilt weiter.',
                  ),
                  FilledButton(
                    onPressed: busy || widget.readOnly
                        ? null
                        : () => saveEvent(pendingEvent!),
                    child: const Text('Zeitangaben erneut speichern'),
                  ),
                ],
                if (busy) const LinearProgressIndicator(),
                const SizedBox(height: 14),
                Text(
                  'Zeiten je Gang',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final course in event.courses)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${course.type.label} · ${course.recipe.name}',
                      ),
                      subtitle: Text(
                        course.timing?.appliesTo(
                                  course.recipe,
                                  course.portions,
                                ) ==
                                true
                            ? 'Für ${course.portions.toString().replaceFirst(RegExp(r'\.0$'), '')} Portionen bestätigt'
                            : course.timing == null
                            ? 'Zeitangaben fehlen'
                            : 'Zeiten für diese Portionen und dieses Rezept erneut prüfen',
                      ),
                      trailing: widget.readOnly
                          ? null
                          : const Icon(Icons.edit_outlined),
                      key: ValueKey('menu-timing-${course.key}'),
                      onTap: busy || widget.readOnly
                          ? null
                          : () => editTiming(course),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: busy || widget.readOnly ? null : editKitchen,
                  icon: const Icon(Icons.kitchen_outlined),
                  label: Text(
                    '${event.kitchen.people} ${event.kitchen.people == 1 ? 'Person' : 'Personen'} · '
                    '${event.kitchen.hobs} ${event.kitchen.hobs == 1 ? 'Kochfeld' : 'Kochfelder'} · '
                    '${event.kitchen.ovenSlots} ${event.kitchen.ovenSlots == 1 ? 'Ofenplatz' : 'Ofenplätze'}',
                  ),
                ),
                const SizedBox(height: 14),
                if (schedule.missing.isNotEmpty)
                  Text(
                    'Noch ohne Startzeiten: ${schedule.missing.map((c) => c.type.label).join(', ')}. Ergänze und bestätige die Zeitangaben oben.',
                  ),
                if (schedule.conflicts.isNotEmpty)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Überschneidungen prüfen',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Text(
                            'Passe Servierzeiten, Arbeitsaufteilung oder Kapazität an. Die App verschiebt keine Arbeit unbemerkt.',
                          ),
                          for (final conflict in schedule.conflicts)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                '${_day(conflict.start)} ${_clock(conflict.start)}–${_clock(conflict.end)} · ${conflict.resource}: ${conflict.tasks.map((t) => t.label).join(', ')}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (next != null)
                  taskCard(next, next: true)
                else if (schedule.tasks.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Alle geplanten Schritte sind abgehakt.'),
                  ),
                const SizedBox(height: 14),
                Text(
                  'Deine Timer',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (timerNotice != null)
                  Semantics(liveRegion: true, child: Text(timerNotice!)),
                for (final entry in progress.timers.entries)
                  timerCard(entry.key, entry.value),
                OutlinedButton.icon(
                  key: const ValueKey('add-menu-timer'),
                  onPressed: busy || progress.timers.length >= 24
                      ? null
                      : addTimer,
                  icon: const Icon(Icons.add_alarm),
                  label: const Text('Timer hinzufügen'),
                ),
                const Text(
                  'Timer laufen nach Uhrzeit weiter und werden beim Wiederöffnen nachgerechnet. Hinweise erscheinen in der App. Schritte werden nicht automatisch abgehakt.',
                ),
                const SizedBox(height: 20),
                if (schedule.tasks.isNotEmpty) ...[
                  Text(
                    'Dein Ablauf',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final task in schedule.tasks) taskCard(task),
                ],
                const SizedBox(height: 14),
                for (final course in event.courses)
                  ExpansionTile(
                    title: Text('${course.type.label}: Zubereitung'),
                    children: [
                      for (final entry in course.steps.asMap().entries)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('${entry.key + 1}. ${entry.value}'),
                          ),
                        ),
                    ],
                  ),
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
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    super.dispose();
  }
}
