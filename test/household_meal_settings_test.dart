import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/features/meal_planning/domain/household_meal_options.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_diner.dart';
import 'package:kochmaster/features/meal_planning/presentation/household_meal_settings_page.dart';
import 'package:kochmaster/features/meal_planning/presentation/household_diners_page.dart';

void main() {
  testWidgets(
    'Daily attendance and planning mode are editable on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      HouseholdMealSettings? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () async {
                  saved = await Navigator.of(context)
                      .push<HouseholdMealSettings>(
                        MaterialPageRoute(
                          builder: (_) => HouseholdMealSettingsPage(
                            initial: const HouseholdMealSettings(),
                            week: DateTime(2026, 12, 7),
                            diners: const [
                              PlanningDiner(
                                id: 'a',
                                name: 'Anna',
                                confirmed: true,
                              ),
                              PlanningDiner(
                                id: 'b',
                                name: 'Ben',
                                confirmed: true,
                              ),
                            ],
                          ),
                        ),
                      );
                },
                child: const Text('Öffnen'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Öffnen'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('attendance-0-b')));
      await tester.tap(find.byKey(const ValueKey('attendance-0-b')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Essensplanung speichern'));
      await tester.pumpAndSettle();
      expect(saved!.dayDiners['2026-12-07'], {'a'});
      expect(saved!.mode, HouseholdMealMode.adapt);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'A viewer can edit their own profile while other profiles stay disabled',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: HouseholdDinersPage(
            readOnly: true,
            currentUserId: 'a',
            initial: [
              PlanningDiner(id: 'a', name: 'Anna', confirmed: true),
              PlanningDiner(id: 'b', name: 'Ben', confirmed: true),
            ],
          ),
        ),
      );
      final buttons = find.widgetWithText(
        TextButton,
        'Feste Regeln bearbeiten',
      );
      expect(tester.widget<TextButton>(buttons.at(0)).onPressed, isNotNull);
      expect(tester.widget<TextButton>(buttons.at(1)).onPressed, isNull);
      await tester.tap(buttons.first);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'Mag ich nicht'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextFormField, 'Lieblingszutaten'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
