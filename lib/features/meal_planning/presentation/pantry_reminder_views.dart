part of 'planning_page.dart';

extension _PantryReminderViews on _PlanningPageState {
  String get reminderScope =>
      '${Uri.encodeComponent(widget.client?.rest.url ?? 'local')}:${widget.user?.id ?? 'guest'}:$offlineScope';
  String get reminderKey => 'mise-pantry-reminders:$reminderScope';
  bool get pantryRemindersEnabled =>
      LocalStore.instance.read(reminderKey) == '1';
  Future<void> syncPantryReminders() =>
      PantryReminders.sync(reminderScope, pantry, pantryRemindersEnabled);
  Future<void> togglePantryReminders(bool enabled) async {
    final scope = reminderScope;
    if (enabled && !await PantryReminders.requestPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Benachrichtigungen sind nicht freigegeben. Die Hinweise in der App bleiben verfügbar.',
            ),
          ),
        );
      }
      return;
    }
    if (!mounted || scope != reminderScope) return;
    LocalStore.instance.writeLater(reminderKey, enabled ? '1' : null);
    update(() {});
    await syncPantryReminders();
  }

  Widget urgentPantryHomeCard() => InkWell(
    key: const ValueKey('home-urgent-pantry'),
    borderRadius: BorderRadius.circular(16),
    onTap: () => update(() {
      tab = 2;
      pantryPage = 6;
      pantrySuggestionPortions = servings;
    }),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            Icons.eco_outlined,
            color: Theme.of(context).colorScheme.secondary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  daysUntilDue(urgentPantry.first)! < 0
                      ? 'Haltbarkeit prüfen'
                      : 'Bald aufbrauchen',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                gap(3),
                Text(
                  '${urgentPantry.first['name']} · ${dueLabel(urgentPantry.first)}',
                  style: muted,
                ),
                if (urgentPantry.length > 1)
                  Text(
                    '${urgentPantry.length - 1} weitere im Vorrat',
                    style: muted,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const Icon(Icons.north_east, size: 19),
        ],
      ),
    ),
  );
}
