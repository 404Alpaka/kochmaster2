import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/meal_planning/presentation/food_preferences_page.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';

import 'dart:convert';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'Guided preferences, safe proposal and confirmation at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = MemoryWeekStore();
        final recipes = DemoRecipeRepository().getAll();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: PlanningPage(recipes: recipes, isDemo: true, store: store),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder, {double delta = 150}) async {
          if (finder.evaluate().isEmpty) {
            await reveal(tester, finder, delta: delta);
          }
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await tap(find.text('Plan'));
        await tap(find.byKey(const ValueKey('week-primary-action')));
        expect(find.byType(FoodPreferencesPage), findsOneWidget);
        expect(
          tester
              .widget<InkWell>(
                find.byKey(const ValueKey('onboarding-market-Lidl')),
              )
              .onTap,
          isNull,
        );
        await tap(find.byKey(const ValueKey('onboarding-market-REWE')));
        await advanceOnboarding(tester, 4);
        await tap(find.byKey(const ValueKey('onboarding-diet-Vegetarisch')));
        await advanceOnboarding(tester, 1);
        await tap(find.byKey(const ValueKey('onboarding-exclusion-Erdnüsse')));
        await finishOnboarding(tester);
        expect(find.textContaining('0 von '), findsOneWidget);
        expect(store.saveCalls, 0);
        await tap(find.text('Präferenzen ändern'), delta: -150);
        await tap(find.widgetWithText(ChoiceChip, 'Alles'));
        await tap(find.widgetWithText(FilterChip, 'Erdnüsse'));
        await tap(find.text('Präferenzen übernehmen'));
        expect(find.text('Dein Wochenvorschlag'), findsOneWidget);
        expect(
          find.text('Dein Budget gilt für die geplanten Abendessen.'),
          findsNothing,
        );
        expect(
          find.text('Deine Vorgaben bleiben deine Vorgaben.'),
          findsNothing,
        );
        await tap(find.text('Wochenplan übernehmen'));
        final key = dateKey(mondayOf(DateTime.now()));
        final expectedMeals = DateTime.now().weekday == 7 ? 1 : 2;
        expect(
          WeeklyPlan.fromJson(store.rows[key]!, recipes).meals.length,
          expectedMeals,
        );
        await tap(find.byTooltip('Wochenplan bearbeiten'));
        await tap(
          find.byKey(ValueKey('proposal-free-${DateTime.now().weekday - 1}')),
        );
        await tap(find.text('Bearbeiten abbrechen'), delta: -150);
        expect(
          WeeklyPlan.fromJson(store.rows[key]!, recipes).meals.length,
          expectedMeals,
        );
        await tap(find.byTooltip('Wochenplan bearbeiten'));
        await tap(
          find.byKey(ValueKey('proposal-free-${DateTime.now().weekday - 1}')),
        );
        await tap(find.text('Wochenplan übernehmen'));
        expect(
          WeeklyPlan.fromJson(store.rows[key]!, recipes).meals.length,
          expectedMeals - 1,
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('System back cancels unfinished answers without saving them', (
    tester,
  ) async {
    final store = MemoryWeekStore();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PlanningPage(
          recipes: DemoRecipeRepository().getAll(),
          isDemo: true,
          store: store,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    final start = find.byKey(const ValueKey('week-primary-action'));
    await reveal(tester, start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onboarding-market-REWE')));
    await advanceOnboarding(tester, 1);
    await tester.tap(find.byTooltip('Mehr Personen'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-page-0')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FoodPreferencesPage), findsNothing);
    expect(store.saveCalls, 0);
    await reveal(tester, start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    await advanceOnboarding(tester, 1);
    expect(find.text('2'), findsOneWidget);
    await finishOnboarding(tester);
    final saved = jsonDecode(readSession('mise-preferences-guest')!) as Map;
    expect(saved['survey']['supermarkets'], isEmpty);
    expect(saved['survey']['completed'], isTrue);
    expect(saved['planBudget'], isNull);
    expect(store.saveCalls, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
