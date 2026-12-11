part of 'planning_page.dart';

extension _OnboardingState on _PlanningPageState {
  String get guestPlanHandoffKey =>
      'mise-guest-plan:${Uri.encodeComponent(widget.client?.rest.url ?? 'local')}';
  String get planningDraftKey =>
      'mise-draft:${Uri.encodeComponent(widget.client?.rest.url ?? (widget.isDemo ? 'demo' : 'local'))}:${widget.user?.id ?? 'guest'}:$offlineScope:${dateKey(week)}';

  void savePlanningDraft() {
    if (loadedDraftKey != planningDraftKey) return;
    final value = draft == null
        ? null
        : jsonEncode({
            'version': 1,
            'plan': WeeklyPlan(meals: draft!).toJson(),
            'accepted': acceptedDays.toList()..sort(),
            'editing': editingPlan,
            'allowRepeats': allowPlanRepeats,
          });
    if (lastDraftJson == value) return;
    lastDraftJson = value;
    LocalStore.instance.writeLater(planningDraftKey, value);
  }

  void restorePlanningDraft() {
    loadedDraftKey = planningDraftKey;
    lastDraftJson = LocalStore.instance.read(planningDraftKey);
    try {
      if (lastDraftJson != null) {
        final value = jsonDecode(lastDraftJson!) as Map<String, dynamic>;
        if (value['version'] == 1) {
          final restored = WeeklyPlan.fromJson(
            Map<String, dynamic>.from(value['plan'] as Map),
            recipes,
          );
          draftStorageReady = false;
          update(() {
            draft = restored.meals;
            acceptedDays
              ..clear()
              ..addAll((value['accepted'] as List).cast<int>());
            editingPlan = value['editing'] == true;
            allowPlanRepeats = value['allowRepeats'] == true;
            plannerResult = null;
          });
        }
      }
    } catch (_) {
      // An unreadable draft must never prevent access to the saved week.
      lastDraftJson = null;
    }
    draftStorageReady = true;
  }

  void prepareGuestPlanHandoff() {
    final meals = draft ?? plan;
    if (meals.isEmpty) return;
    writeSession(
      guestPlanHandoffKey,
      jsonEncode({
        'week': dateKey(week),
        'plan': WeeklyPlan(meals: meals).toJson(),
        'preferences': preferencesData(),
      }),
    );
  }

  Map<String, dynamic>? readGuestPlanHandoff() {
    try {
      final raw = readSession(guestPlanHandoffKey);
      if (raw == null) return null;
      final value = jsonDecode(raw) as Map<String, dynamic>;
      if (value['owner'] != null && value['owner'] != widget.user?.id) {
        return null;
      }
      WeeklyPlan.fromJson(
        Map<String, dynamic>.from(value['plan'] as Map),
        recipes,
      );
      final target = DateTime.parse(value['week'] as String);
      if (dateKey(mondayOf(target)) != dateKey(target)) return null;
      return value;
    } catch (_) {
      return null;
    }
  }

  Future<void> reviewGuestPlan() async {
    if (pendingGuestPlan == null || loading || saving || cloudOffline) return;
    if (draft != null) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Aktuellen Entwurf ersetzen?'),
          content: const Text(
            'Der lokale Plan ersetzt deinen unbestätigten Entwurf. Dein gespeicherter Wochenplan bleibt erhalten.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Entwurf ersetzen'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    final value = pendingGuestPlan!;
    // Review in the private scope; never silently replace a household plan.
    if (activeHouseholdId != null) {
      await chooseAccountScope(null);
      if (!mounted || activeHouseholdId != null) return;
    }
    final target = DateTime.parse(value['week'] as String);
    if (dateKey(target) != dateKey(week)) {
      final offset =
          DateTime.utc(
            target.year,
            target.month,
            target.day,
          ).difference(DateTime.utc(week.year, week.month, week.day)).inDays ~/
          7;
      await changeWeek(offset);
      if (!mounted || dateKey(target) != dateKey(week)) return;
    }
    if (loadError != null) return;
    final restored = WeeklyPlan.fromJson(
      Map<String, dynamic>.from(value['plan'] as Map),
      recipes,
    );
    update(() {
      draft = Map<int, PlannedMeal>.from(restored.meals);
      editingPlan = true;
      changedProposalDays
        ..clear()
        ..addAll(draft!.keys);
      acceptedDays.clear();
      plannerResult = null;
      proposalConfirmed = false;
      proposalExpandedDays.clear();
      tab = 1;
      pendingGuestPlan = null;
    });
    writeSession(guestPlanHandoffKey, null);
  }

  Widget guestPlanNotice() => panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dein lokaler Plan ist noch da',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        gap(6),
        Text(
          'Prüfe ihn als Entwurf, bevor du ihn in dein Konto übernimmst. Dein gespeicherter Plan bleibt bis zur Bestätigung erhalten.',
          style: muted,
        ),
        gap(10),
        OutlinedButton.icon(
          onPressed: reviewGuestPlan,
          icon: const Icon(Icons.calendar_month_outlined),
          label: const Text('Lokalen Plan ansehen'),
        ),
      ],
    ),
  );
}
