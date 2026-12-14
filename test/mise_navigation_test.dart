import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/app/kochmaster_app.dart';

import 'scroll_helpers.dart';

void main() {
  testWidgets('Zutio. Navigation, Spruchwechsel, Vorrat und Haushalt', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const KochmasterApp());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Rezepte'));
    await tester.pumpAndSettle();
    expect(find.text('Rezepte entdecken'), findsOneWidget);
    expect(find.text('Zutio.'), findsNothing);
    await tester.tap(find.text('Vorrat'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('pantry-add-item')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextFormField).at(0), 'Tomaten');
    await tester.enterText(find.byType(TextFormField).at(1), '300 g');
    await tester.tap(find.text('Hinzufügen'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tomaten'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zum Profil'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Profil'), findsNWidgets(2));
    await reveal(tester, find.text('Essenspräferenzen'));
    await tester.tap(find.text('Essenspräferenzen'));
    await tester.pumpAndSettle();
    final enableBudget = find.widgetWithText(
      SwitchListTile,
      'Budget festlegen',
    );
    await reveal(tester, enableBudget);
    await tester.tap(enableBudget);
    await tester.pumpAndSettle();
    final budget = find.byKey(const ValueKey('food-preferences-budget'));
    await reveal(tester, budget);
    await tester.enterText(budget, '90');
    await tester.tap(find.text('Präferenzen übernehmen'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Essenspräferenzen'));
    await tester.tap(find.text('Essenspräferenzen'));
    await tester.pumpAndSettle();
    await reveal(tester, budget);
    expect(tester.widget<TextFormField>(budget).controller!.text, '90,00');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einkauf'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Dein Einkauf'), findsOneWidget);
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Deine Woche'), findsOneWidget);
    await reveal(tester, find.text('Deine Woche'), delta: -150);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
