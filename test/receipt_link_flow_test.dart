import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/core/theme/app_theme.dart';

import 'scroll_helpers.dart';

void main() {
  testWidgets(
    'Bon → bestätigte Korrektur → Menge → Vorrat → Rezept und erneuter Import',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const name = 'Rinderhackfleisch, roh';
      const key = 'mise-preferences-guest';
      await writeSessionDurable(key, '{}');
      Future<void> start() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const PlanningPage(
              isDemo: true,
              recipes: [
                Recipe(
                  id: 'dish',
                  name: 'Pfanne',
                  minutes: 15,
                  servings: 2,
                  steps: ['Zubereiten'],
                  ingredients: [IngredientAmount('beef', name, 400, 'g')],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vorrat').last);
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        await reveal(tester, find.text(text));
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      Future<void> preview(String retailer, String price) async {
        final add = find.byTooltip('Vorrat hinzufügen');
        await tester.tap(
          add.evaluate().isEmpty
              ? find.byTooltip('Weitere Vorratsoptionen')
              : add,
        );
        await tester.pumpAndSettle();
        await tap('Bontext einfügen');
        await tester.enterText(
          find.byKey(const ValueKey('receipt-paste-text')),
          '$retailer\nRinderhackflrisch $price B\n2 Stk x ${price == '4,98' ? '2,49' : '2,99'}\nSUMME $price',
        );
        await tester.tap(find.text('Artikel erkennen'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rinderhackflrisch'));
        await tester.pumpAndSettle();
      }

      await start();
      await preview('REWE', '4,98');
      await tap('Als $name zuordnen?');
      expect(find.text('Rezeptzutat · $name'), findsOneWidget);
      await tap('Packungsinhalt ergänzen');
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextFormField),
            )
            .first,
        '250',
      );
      await tester.tap(find.text('Übernehmen'));
      await tester.pumpAndSettle();
      await tap('Fertig');
      expect(find.text('500 g'), findsOneWidget);
      expect(jsonDecode(readSession(key)!)['productMappings'], isNull);
      await tester.tap(find.text('1 Artikel übernehmen'));
      await tester.pumpAndSettle();
      final saved = jsonDecode(readSession(key)!);
      expect(saved['pantry'].single['ingredientId'], 'beef');
      expect(saved['pantry'].single['amount'], '500 g');
      expect(saved['productMappings'].values.single, 'beef');
      await tester.tap(find.text('Was kann ich kochen?'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Alle Zutaten vorhanden'));
      expect(find.text('Alle Zutaten vorhanden'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await start();
      await preview('REWE', '5,98');
      expect(find.text('Gemerkte Zutat · $name'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await start();
      await preview('EDEKA', '5,98');
      expect(find.text('Als $name zuordnen?'), findsOneWidget);
      await tap('Zutat auswählen');
      await tester.enterText(
        find.widgetWithText(TextField, 'Rezeptzutat suchen'),
        'Rinder',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, name));
      await tester.pumpAndSettle();
      expect(find.text('Rezeptzutat · $name'), findsOneWidget);
      await tap('Zuordnung ändern');
      await tester.tap(find.text('Ohne Zuordnung übernehmen'));
      await tester.pumpAndSettle();
      expect(find.text('Ohne Rezeptzuordnung'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
