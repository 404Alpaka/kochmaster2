part of 'planning_page.dart';

typedef _MealDrag = ({
  String scope,
  int day,
  PlannedMeal meal,
  Map<int, PlannedMeal> meals,
});

extension _MealDragViews on _PlanningPageState {
  bool _lockedMeal(int day, PlannedMeal meal) {
    final date = dateKey(week.add(Duration(days: day)));
    return meal.preparedMealId != null ||
        mealWasCooked(day, meal) ||
        cookingSession.key == '$date:${meal.recipe.id}' ||
        (plan[day]?.recipe.id == meal.recipe.id &&
            actualCookingStatus(day) == 'cooked');
  }

  Widget mealDropZone(int day, Widget card, {bool draggable = true}) {
    final meals = draft ?? plan;
    final meal = meals[day];
    final colors = Theme.of(context).colorScheme;
    Widget content = card;
    if (draggable &&
        meal != null &&
        !weekControlsBlocked &&
        !_lockedMeal(day, meal)) {
      content = Builder(
        builder: (source) => LongPressDraggable<_MealDrag>(
          data: (scope: weeklyHiddenKey, day: day, meal: meal, meals: meals),
          maxSimultaneousDrags: 1,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          onDragUpdate: (details) {
            if (!source.mounted) return;
            final scroll = Scrollable.maybeOf(source);
            if (scroll == null) return;
            final box = scroll.context.findRenderObject();
            if (box is! RenderBox || !box.hasSize) return;
            final y = box.globalToLocal(details.globalPosition).dy;
            final delta = y < 85
                ? -12.0
                : y > box.size.height - 155
                ? 12.0
                : 0.0;
            if (delta == 0) return;
            final pos = scroll.position;
            pos.jumpTo(
              (pos.pixels + delta)
                  .clamp(pos.minScrollExtent, pos.maxScrollExtent)
                  .toDouble(),
            );
          },
          feedback: Transform.translate(
            offset: const Offset(-110, -90),
            child: Material(
              elevation: 10,
              color: colors.surface,
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                width: 220,
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: SizedBox(
                          width: 52,
                          child: recipePhoto(meal.recipe, height: 52),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          meal.recipe.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: .4, child: card),
          child: card,
        ),
      );
    }
    return DragTarget<_MealDrag>(
      onWillAcceptWithDetails: (event) =>
          event.data.day != day &&
          event.data.scope == weeklyHiddenKey &&
          identical(event.data.meals, meals) &&
          !weekControlsBlocked,
      onAcceptWithDetails: (event) => unawaited(_dropMeal(event.data, day)),
      builder: (context, candidates, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: colors.primary.withValues(alpha: candidates.isEmpty ? 0 : .12),
          border: Border.all(
            width: 2,
            color: candidates.isEmpty ? Colors.transparent : colors.primary,
          ),
        ),
        child: content,
      ),
    );
  }

  Future<void> _dropMeal(_MealDrag drag, int target) async {
    final meals = draft ?? plan;
    final source = drag.day;
    if (weekControlsBlocked ||
        drag.scope != weeklyHiddenKey ||
        !identical(drag.meals, meals) ||
        !identical(meals[source], drag.meal) ||
        source == target)
      return;
    final other = meals[target];
    final messenger = ScaffoldMessenger.of(context);
    void message(String text, {SnackBarAction? action}) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(text), action: action));
    }

    if (_lockedMeal(source, drag.meal) ||
        other != null && _lockedMeal(target, other)) {
      message(
        'Gekochte, vorbereitete oder gerade zubereitete Gerichte bleiben an ihrem Tag.',
      );
      return;
    }
    final profile = PlannerProfile(
      diet: diet,
      exclusions: {...exclusions, ...personalExclusions},
      diners: planningDiners,
      hidden: {...hiddenRecipes, ...deferredRecipes},
      ratings: recipeRatings,
    );
    final next = Map<int, PlannedMeal>.of(meals)..remove(source);
    for (final entry in {
      target: drag.meal,
      if (other != null) source: other,
    }.entries) {
      final day = entry.key;
      final meal = entry.value;
      final date = week.add(Duration(days: day));
      final limit = dayTimeLimits[dateKey(date)] ?? maxMinutes;
      final existing = meals[day];
      final factor = meal.eatLeftoversNextDay ? 2 : 1;
      final people = existing == null
          ? dinerPortionsOnDay(day)
          : existing.servings ~/ (existing.eatLeftoversNextDay ? 2 : 1);
      final count = people * factor;
      // Only the date changes, so an existing booking must not block itself.
      if (count < 1 ||
          count > 99 ||
          !const WeeklyPlanner().eligible(
            meal.recipe,
            PlannerDay(
              date,
              dinerIds: dinerIdsOnDay(day),
              servings: count,
              maxMinutes: limit,
            ),
            profile,
            const [],
            allowRepeats: true,
          )) {
        final reason = limit > 0 && meal.recipe.minutes > limit
            ? 'Die Kochzeit ist auf $limit Min. begrenzt.'
            : 'Bitte prüfe die Mitessenden und Rezeptvorgaben.';
        message(
          '${_PlanningPageState.days[day]}: ${meal.recipe.name} passt hier nicht. $reason',
        );
        return;
      }
      next[day] = meal.withServings(count);
    }
    final before = Map<int, PlannedMeal>.of(meals);
    final pins = {...acceptedDays};
    final changed = {...changedProposalDays};
    final checks = {...checked};
    final days = {source, target};
    final proposal = draft != null;
    if (proposal) {
      updatePlanning(() {
        meals
          ..clear()
          ..addAll(next);
        changedProposalDays.addAll(days);
        acceptedDays.removeAll(days);
        if (pins.contains(source)) acceptedDays.add(target);
        if (other != null && pins.contains(target)) acceptedDays.add(source);
      });
    } else if (!await saveMeals(next))
      return;
    if (!mounted ||
        weeklyHiddenKey != drag.scope ||
        !identical(draft ?? plan, meals))
      return;
    unawaited(HapticFeedback.lightImpact());
    final after = Map<int, PlannedMeal>.of(meals);
    final savedChecks = {...checked};
    message(
      other == null
          ? 'Auf ${_PlanningPageState.days[target]} verschoben.'
          : 'Gerichte getauscht.',
      action: SnackBarAction(
        label: 'Rückgängig',
        onPressed: () async {
          if (!mounted) return;
          if (weekControlsBlocked ||
              drag.scope != weeklyHiddenKey ||
              !identical(draft ?? plan, meals) ||
              days.any(
                (d) =>
                    !identical(after[d], meals[d]) ||
                    (meals[d] != null && _lockedMeal(d, meals[d]!)),
              ) ||
              (!proposal &&
                  (after.length != meals.length ||
                      after.keys.any((d) => !identical(after[d], meals[d])) ||
                      savedChecks.length != checked.length ||
                      !checked.containsAll(savedChecks)))) {
            message('Der Plan wurde inzwischen geändert.');
            return;
          }
          if (proposal) {
            updatePlanning(() {
              for (final day in days) {
                meals.remove(day);
                if (before[day] != null) meals[day] = before[day]!;
                acceptedDays.remove(day);
                if (pins.contains(day)) acceptedDays.add(day);
                changedProposalDays.remove(day);
                if (changed.contains(day)) changedProposalDays.add(day);
              }
            });
          } else {
            await persist(before, checks);
          }
        },
      ),
    );
  }
}
