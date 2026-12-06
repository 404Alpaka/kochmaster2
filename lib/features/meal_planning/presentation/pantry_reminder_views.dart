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

  Widget urgentPantryHomeCard() => panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Haltbarkeit prüfen',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        gap(6),
        Text(
          urgentPantry.take(3).map((p) => p['name']).join(', '),
          style: muted,
        ),
        TextButton(
          onPressed: () => update(() {
            tab = 2;
            pantryPage = 6;
            pantrySuggestionPortions = servings;
          }),
          child: const Text('Passende Rezepte finden'),
        ),
      ],
    ),
    color: AppColors.softGreen,
  );
}
