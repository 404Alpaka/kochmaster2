import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

import 'planning_page_test.dart' show MemoryWeekStore;

void main() {
  testWidgets(
    'A named week template reuses current recipes with new portions without copying checks',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final recipes = DemoRecipeRepository().getAll();
      final store = MemoryWeekStore();
      final week = mondayOf(DateTime.now());
      store.rows[dateKey(week)] = WeeklyPlan(
        meals: {0: PlannedMeal(recipes.first, 2)},
        checked: {('pasta', 'g')},
      ).toJson();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningPage(recipes: recipes, store: store, isDemo: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Wochenplan-Vorlagen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aktuelle Woche speichern'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Schnelle Woche');
      await tester.tap(find.text('Vorlage speichern'));
      await tester.pumpAndSettle();
      final data = jsonDecode(readSession('mise-preferences-guest')!) as Map;
      final template = (data['weekTemplates'] as List).single as Map;
      expect(template['name'], 'Schnelle Woche');
      expect((template['meals'] as List).single['recipeId'], recipes.first.id);
      expect(template.containsKey('checked'), isFalse);
      await tester.tap(find.byTooltip('Nächste Woche'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Wochenplan-Vorlagen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Schnelle Woche'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '4');
      await tester.tap(find.text('Entwurf öffnen'));
      await tester.pumpAndSettle();
      expect(find.text('Dein Wochenvorschlag'), findsOneWidget);
      expect(store.rows[dateKey(week.add(const Duration(days: 7)))], isNull);
      await tester.tap(find.text('Wochenplan übernehmen'));
      await tester.pumpAndSettle();
      final saved = WeeklyPlan.fromJson(
        store.rows[dateKey(week.add(const Duration(days: 7)))]!,
        recipes,
      );
      expect(saved.meals[0]!.servings, 4);
      expect(saved.checked, isEmpty);
      expect(
        WeeklyPlan.fromJson(store.rows[dateKey(week)]!, recipes).checked,
        contains(('pasta', 'g')),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
