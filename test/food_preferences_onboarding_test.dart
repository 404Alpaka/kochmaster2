import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/presentation/food_preferences_page.dart';

import 'scroll_helpers.dart';

void main() {
  for (final (width, height, scale, dark) in [
    (320.0, 568.0, 1.6, false),
    (390.0, 844.0, 1.0, false),
    (1280.0, 900.0, 1.0, true),
  ]) {
    testWidgets('Guided answers survive back navigation at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      FoodPreferences? result;
      final week = DateTime(2026, 12, 14);
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Starten'),
                onPressed: () async {
                  result = await Navigator.of(context).push<FoodPreferences>(
                    MaterialPageRoute(
                      builder: (_) => FoodPreferencesPage(
                        creatingPlan: true,
                        week: week,
                        initial: const FoodPreferences(
                          diet: 'Ohne Einschränkung',
                          exclusions: {},
                          servings: 2,
                          days: 3,
                          selectedDays: {0, 2, 4},
                          minutes: 30,
                          budget: null,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap(find.text('Starten'));
      expect(
        tester
            .widget<InkWell>(
              find.byKey(const ValueKey('onboarding-market-Penny')),
            )
            .onTap,
        isNull,
      );
      await tap(find.byKey(const ValueKey('onboarding-market-REWE')));
      await advanceOnboarding(tester, 1);
      await tap(find.byTooltip('Mehr Personen'));
      await tap(find.byKey(const ValueKey('onboarding-back')));
      expect(find.bySemanticsLabel('REWE'), findsOneWidget);
      await advanceOnboarding(tester, 1);
      expect(find.text('3'), findsOneWidget);
      await advanceOnboarding(tester, 1);
      final selectedDay = find.byKey(const ValueKey('planning-day-2'));
      final background = tester
          .widget<Material>(
            find
                .ancestor(of: selectedDay, matching: find.byType(Material))
                .first,
          )
          .color!
          .computeLuminance();
      final foreground = tester
          .widget<Text>(
            find.descendant(of: selectedDay, matching: find.text('Mittwoch')),
          )
          .style!
          .color!
          .computeLuminance();
      final contrast = background < foreground
          ? (foreground + .05) / (background + .05)
          : (background + .05) / (foreground + .05);
      expect(contrast, greaterThanOrEqualTo(4.5));
      await tap(find.byKey(const ValueKey('planning-day-0')));
      await advanceOnboarding(tester, 1);
      await tap(find.text('Budget festlegen'));
      expect(find.text('75 €'), findsOneWidget);
      await advanceOnboarding(tester, 1);
      await tap(find.byKey(const ValueKey('onboarding-diet-Vegan')));
      await advanceOnboarding(tester, 1);
      final search = find.byKey(const ValueKey('onboarding-exclusion-search'));
      await tester.ensureVisible(search);
      await tester.enterText(search, 'Erd');
      await tester.pumpAndSettle();
      expect(find.text('Milch'), findsNothing);
      await tap(find.byKey(const ValueKey('onboarding-exclusion-Erdnüsse')));
      FocusManager.instance.primaryFocus?.unfocus();
      await advanceOnboarding(tester, 1);
      await tap(find.byKey(const ValueKey('onboarding-minutes-45')));
      expect(result, isNull);
      await advanceOnboarding(tester, 1);
      expect(result!.supermarkets, {'REWE'});
      expect(result!.servings, 3);
      expect(result!.selectedDays, {2, 4});
      expect(result!.days, 2);
      expect(result!.budget, 75);
      expect(result!.diet, 'Vegan');
      expect(result!.exclusions, {'Erdnüsse'});
      expect(result!.minutes, 45);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Invalid saved budget returns to its question before accepting', (
    tester,
  ) async {
    FoodPreferences? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('Starten'),
              onPressed: () async {
                result = await Navigator.of(context).push<FoodPreferences>(
                  MaterialPageRoute(
                    builder: (_) => const FoodPreferencesPage(
                      creatingPlan: true,
                      initial: FoodPreferences(
                        diet: 'Ohne Einschränkung',
                        exclusions: {},
                        servings: 2,
                        days: 3,
                        minutes: 30,
                        budget: double.nan,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Starten'));
    await tester.pumpAndSettle();
    await advanceOnboarding(tester, 7);
    expect(result, isNull);
    expect(find.byKey(const ValueKey('onboarding-page-3')), findsOneWidget);
    expect(find.textContaining('Bitte ein Budget'), findsOneWidget);
    // Let the validation notice leave the fixed navigation button uncovered.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final toggle = find.widgetWithText(SwitchListTile, 'Budget festlegen');
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await finishOnboarding(tester);
    expect(result, isNotNull);
    expect(result!.budget, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
