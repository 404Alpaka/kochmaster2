import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/meal_planning/application/planning_draft_store.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

void main() {
  final recipes = DemoRecipeRepository().getAll();
  PlanningDraft draft(int portions) => PlanningDraft(
    meals: {0: PlannedMeal(recipes.first, portions)},
    acceptedDays: {0},
    editing: true,
    allowRepeats: false,
  );

  test(
    'Draft writes are scoped, deduplicated and retain the existing codec',
    () {
      final values = <String, String?>{};
      var writes = 0;
      final store = PlanningDraftStore(
        read: (key) => values[key],
        write: (key, value) {
          writes++;
          values[key] = value;
        },
      );
      store.save('week-a', draft(2));
      expect(writes, 0);
      expect(store.restore('week-a', recipes), isNull);
      store.save('week-b', draft(2));
      expect(writes, 0);
      store.save('week-a', draft(2));
      store.save('week-a', draft(2));
      expect(writes, 1);
      final saved = jsonDecode(values['week-a']!) as Map<String, dynamic>;
      expect(saved['version'], 1);
      expect(saved['accepted'], [0]);
      expect(saved['editing'], isTrue);
      expect(store.restore('week-a', recipes)?.meals[0]?.servings, 2);
      store.save('week-a', draft(4));
      expect(writes, 2);
      expect(store.restore('week-a', recipes)?.meals[0]?.servings, 4);
      store.pause();
      store.save('week-a', null);
      expect(writes, 2);
      expect(values['week-a'], isNotNull);
    },
  );

  test('Malformed drafts cannot prevent a fresh draft from being saved', () {
    final values = <String, String?>{'week': '{invalid'};
    final store = PlanningDraftStore(
      read: (key) => values[key],
      write: (key, value) => values[key] = value,
    );
    expect(store.restore('week', recipes), isNull);
    store.save('week', draft(2));
    expect(store.restore('week', recipes)?.acceptedDays, {0});
  });
}
