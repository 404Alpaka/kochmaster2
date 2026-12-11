import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/app/kochmaster_app.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'scroll_helpers.dart';

void main() {
  testWidgets(
    'Rezeptaktionen merken, favorisieren und Vorschläge rückgängig ausblenden',
    (tester) async {
      await tester.pumpWidget(const KochmasterApp());
      await tester.tap(find.text('Rezepte'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Tomaten-Spinat');
      await tester.pumpAndSettle();
      Future<void> menu() async {
        await reveal(
          tester,
          find.byTooltip('Rezeptaktionen für Tomaten-Spinat-Pasta'),
        );
        await tester.longPress(
          find.byTooltip('Rezeptaktionen für Tomaten-Spinat-Pasta'),
        );
        await tester.pumpAndSettle();
      }

      // Langer Druck: nur noch Aktionen, kein Speichern.
      await menu();
      expect(find.widgetWithText(ListTile, 'Rezept ansehen'), findsOneWidget);
      expect(find.text('Zum Wochenplan hinzufügen'), findsOneWidget);
      expect(find.text('Nicht mehr vorschlagen'), findsOneWidget);
      expect(find.text('Merken'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 200));
      await tester.pumpAndSettle();
      // Ein Tipp aufs Lesezeichen merkt sofort.
      await tester.tap(find.byTooltip('Merken: Tomaten-Spinat-Pasta'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Gemerkt: Tomaten-Spinat-Pasta'), findsOneWidget);
      // Ein zweiter Tipp öffnet die Ordner: Favoriten anhaken.
      await tester.tap(find.byTooltip('Gemerkt: Tomaten-Spinat-Pasta'));
      await tester.pumpAndSettle();
      expect(find.text('Nicht mehr merken'), findsOneWidget);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Favoriten'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fertig'));
      await tester.pumpAndSettle();
      await menu();
      await tester.tap(find.text('Nicht mehr vorschlagen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Rezept wird nicht mehr vorgeschlagen.'),
        findsOneWidget,
      );
      expect(find.text('Tomaten-Spinat-Pasta'), findsNothing);
      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(find.text('Tomaten-Spinat-Pasta'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Auswahl zeigt nur gemerkte Rezepte und öffnet Erstellen und Import',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const KochmasterApp());
      await tester.tap(find.text('Rezepte'));
      await tester.pumpAndSettle();
      // Ein einziger „+“-Button über der Navigation.
      final add = tester.getCenter(find.byTooltip('Rezept hinzufügen'));
      expect(
        add.dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('app-bottom-dock'))).dy,
        ),
      );
      expect(find.byTooltip('Rezeptauswahl ändern'), findsNothing);
      expect(find.text('Erstellen'), findsNothing);
      expect(find.text('Importieren'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Tomaten-Spinat');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Merken: Tomaten-Spinat-Pasta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Suche löschen'));
      await tester.pumpAndSettle();
      // Gemerkt oben rechts → Ordner „Alle gemerkten“.
      await tester.tap(find.byTooltip('Gemerkt'));
      await tester.pumpAndSettle();
      expect(find.text('Favoriten'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('recipe-folder-remembered')));
      await tester.pumpAndSettle();
      expect(find.text('Alle gemerkten'), findsOneWidget);
      expect(find.text('Tomaten-Spinat-Pasta'), findsOneWidget);
      await tester.tap(find.text('Alle Ordner'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rezepte entdecken'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rezept hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eigenes Rezept schreiben'));
      await tester.pumpAndSettle();
      expect(find.text('Dein eigenes Rezept.'), findsOneWidget);
      await tester.tap(find.text('Rezepte'));
      await tester.pumpAndSettle();
      // Return from the editor through its collection back action.
      await tester.tap(find.text('Meine Sammlung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rezepte entdecken'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rezept hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Von einer Webseite importieren'));
      await tester.pumpAndSettle();
      expect(find.text('Lieblingsrezept gefunden?'), findsOneWidget);
      await tester.tap(find.text('Rezepte entdecken'));
      await tester.pumpAndSettle();
      expect(find.text('Lieblingsrezept gefunden?'), findsNothing);
      expect(find.text('Rezepte entdecken'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Rezeptsuche, Löschen und verständliche leere Favoriten', (
    tester,
  ) async {
    await tester.pumpWidget(const KochmasterApp());
    await tester.tap(find.text('Rezepte'));
    await tester.pumpAndSettle();
    expect(find.text('Rezepte entdecken'), findsOneWidget);
    expect(find.text('Zutio.'), findsNothing);
    expect(find.textContaining('Personen'), findsNothing);
    await tester.enterText(find.byType(TextField), '  Spinat  ');
    await tester.pumpAndSettle();
    expect(find.text('Suchergebnisse'), findsOneWidget);
    await tester.tap(find.byTooltip('Suche löschen'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await tester.tap(find.byTooltip('Gemerkt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recipe-folder-favorites')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Noch keine Favoriten'), findsOneWidget);
    await tester.tap(find.text('Alle Ordner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rezepte entdecken'));
    await tester.pumpAndSettle();
    expect(find.text('Rezept des Tages'), findsOneWidget);
    expect(find.byTooltip('Kategorien durchsuchen'), findsOneWidget);
    expect(
      tester.getCenter(find.byTooltip('Kategorien durchsuchen')).dx,
      lessThan(tester.getCenter(find.text('Alle')).dx),
    );
    expect(find.byTooltip('Rezept hinzufügen'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Rezeptliste lädt beim Scrollen weiter und stellt die Position nach Details wieder her',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final recipes = List.generate(
        40,
        (index) => Recipe(
          id: 'dish-$index',
          name: 'Gericht $index',
          minutes: 20,
          servings: 2,
          ingredients: [
            IngredientAmount('ingredient-$index', 'Zutat $index', 100, 'g'),
          ],
          steps: ['Zutat $index zubereiten.'],
          categories: const {'main'},
        ),
      );
      await tester.pumpWidget(
        MaterialApp(home: PlanningPage(recipes: recipes, isDemo: true)),
      );
      await tester.tap(find.text('Rezepte'));
      await tester.pumpAndSettle();
      expect(find.text('Weitere Rezepte laden'), findsNothing);

      final lastRecipeCard = find.byKey(
        const ValueKey('compact-recipe-card-dish-39'),
      );
      for (
        var attempt = 0;
        attempt < 12 && lastRecipeCard.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -700));
        await tester.pumpAndSettle();
      }
      expect(lastRecipeCard, findsOneWidget);

      final selectedRecipe = find.text('Gericht 24');
      await reveal(tester, selectedRecipe, delta: -350);
      await tester.pumpAndSettle();
      final list = tester.widget<ListView>(find.byType(ListView).first);
      final beforeDetails = list.controller!.offset;
      await tester.tap(selectedRecipe);
      await tester.pumpAndSettle();
      expect(find.text('Zubereitung ansehen'), findsNothing);
      expect(find.text('Zubereitung'), findsOneWidget);

      final backButton = find.widgetWithText(TextButton, 'Rezepte');
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      expect(backButton.hitTestable(), findsOneWidget);
      await tester.tap(backButton);
      await tester.pumpAndSettle();
      final returnedList = tester.widget<ListView>(find.byType(ListView).first);
      expect(returnedList.controller!.offset, closeTo(beforeDetails, 1));
      expect(tester.takeException(), isNull);
    },
  );
}
