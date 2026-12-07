import 'package:material_ui/material_ui.dart';

import '../domain/menu_event.dart';
import '../domain/menu_preparation_task.dart';

class MenuTasksPage extends StatefulWidget {
  const MenuTasksPage({
    super.key,
    required this.initial,
    required this.onSave,
    this.members = const {},
    this.readOnly = false,
  });
  final MenuEvent initial;
  final Future<String?> Function(MenuEvent) onSave;
  final Map<String, String> members;
  final bool readOnly;
  @override
  State<MenuTasksPage> createState() => _MenuTasksPageState();
}

class _MenuTasksPageState extends State<MenuTasksPage> {
  late MenuEvent event = widget.initial;
  bool busy = false;
  String? error;
  Future<void> save(List<MenuPreparationTask> tasks) async {
    setState(() => busy = true);
    final next = event.withSchedule(tasks: tasks);
    final failure = await widget.onSave(next);
    if (!mounted) return;
    setState(() {
      busy = false;
      error = failure;
      if (failure == null) event = next;
    });
  }

  Future<void> add() async {
    var label = '', assignee = '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<MenuPreparationTask>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vorbereitungsaufgabe'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Was ist zu tun?',
                  ),
                  onChanged: (v) => label = v.trim(),
                  validator: (_) =>
                      label.isEmpty ? 'Bitte beschreibe die Aufgabe.' : null,
                ),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(18),
                  initialValue: '',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Zuständig'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Noch nicht zugeteilt'),
                    ),
                    for (final member in widget.members.entries)
                      DropdownMenuItem(
                        value: member.key,
                        child: Text(member.value),
                      ),
                  ],
                  onChanged: (v) => assignee = v!,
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
                  MenuPreparationTask(
                    id: 'task-${DateTime.now().microsecondsSinceEpoch}',
                    label: label,
                    assigneeId: assignee.isEmpty ? null : assignee,
                  ),
                );
              }
            },
            child: const Text('Aufgabe hinzufügen'),
          ),
        ],
      ),
    );
    if (result != null && mounted) await save([...event.tasks, result]);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Aufgaben verteilen')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                event.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(
                widget.members.isEmpty
                    ? 'Private Vorbereitungsliste. Im Haushalt kannst du Aufgaben Mitgliedern zuordnen.'
                    : 'Aufgaben und ihr Stand sind im Haushalt sichtbar.',
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              for (final task in event.tasks)
                Card(
                  child: CheckboxListTile(
                    title: Text(task.label),
                    subtitle: Text(
                      task.assigneeId == null
                          ? 'Noch nicht zugeteilt'
                          : widget.members[task.assigneeId] ?? 'Zuständigkeit prüfen – Mitglied nicht mehr verfügbar',
                    ),
                    value: task.done,
                    secondary: widget.readOnly
                        ? null
                        : PopupMenuButton<String>(
                            tooltip: 'Zuständigkeit ändern',
                            enabled: !busy,
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: '',
                                child: Text('Nicht zuteilen'),
                              ),
                              for (final m in widget.members.entries)
                                PopupMenuItem(
                                  value: m.key,
                                  child: Text(m.value),
                                ),
                              const PopupMenuItem(
                                value: '__remove__',
                                child: Text('Aufgabe entfernen'),
                              ),
                            ],
                            onSelected: (id) => save([
                              for (final t in event.tasks)
                                if (t.id != task.id)
                                  t
                                else if (id != '__remove__')
                                  t.copyWith(
                                    assigneeId: id.isEmpty ? null : id,
                                    unassign: id.isEmpty,
                                  ),
                            ]),
                          ),
                    onChanged: busy || widget.readOnly
                        ? null
                        : (v) => save([
                            for (final t in event.tasks)
                              t.id == task.id ? t.copyWith(done: v == true) : t,
                          ]),
                  ),
                ),
              if (!widget.readOnly)
                FilledButton.icon(
                  onPressed: busy || event.tasks.length >= 100 ? null : add,
                  icon: const Icon(Icons.add_task),
                  label: const Text('Aufgabe hinzufügen'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
