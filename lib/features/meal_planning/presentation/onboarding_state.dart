part of 'planning_page.dart';

extension _OnboardingState on _PlanningPageState {
  String get guestPlanHandoffKey =>
      'mise-guest-plan:${Uri.encodeComponent(widget.client?.rest.url ?? 'local')}';
  String get planningDraftKey =>
      'mise-draft:${Uri.encodeComponent(widget.client?.rest.url ?? (widget.isDemo ? 'demo' : 'local'))}:${widget.user?.id ?? 'guest'}:$offlineScope:${dateKey(week)}';

  void savePlanningDraft() => planningDraftStore.save(
    planningDraftKey,
    draft == null
        ? null
        : PlanningDraft(
            meals: draft!,
            acceptedDays: acceptedDays,
            editing: editingPlan,
            allowRepeats: allowPlanRepeats,
          ),
  );

  void restorePlanningDraft() {
    final restored = planningDraftStore.restore(planningDraftKey, recipes);
    if (restored == null) return;
    updateUi(() {
      draft = restored.meals;
      acceptedDays
        ..clear()
        ..addAll(restored.acceptedDays);
      editingPlan = restored.editing;
      allowPlanRepeats = restored.allowRepeats;
      plannerResult = null;
    });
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
    updatePlanning(() {
      draft = Map<int, PlannedMeal>.from(restored.meals);
      editingPlan = true;
      changedProposalDays
        ..clear()
        ..addAll(draft!.keys);
      acceptedDays.clear();
      plannerResult = null;
      proposalConfirmed = false;
      proposalExpandedDays.clear();
      tab = AppSection.plan;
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
