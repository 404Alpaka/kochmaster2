import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';

import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';

import 'scroll_helpers.dart';
import 'account_household_test.dart' as account;

void main() {
  testWidgets('Retail catalog links receipt and offers undo for pack size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backend = account.AccountBackend();
    backend.retailProducts.add({
      'retailer': 'LIDL',
      'label': 'MINI ROT',
      'ingredient_id': 'tomato',
      'approved': true,
      'pack_quantity': 250,
      'pack_unit': 'g',
    });
    backend.documents[account.accountA] = {
      'revision': 1,
      'data': {'pantry': <dynamic>[]},
    };
    final client = (await tester.runAsync(
      () async => backend.client(account.accountA),
    ))!;
    await tester.runAsync(() => account.login(client));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    });
    await tester.pumpWidget(account.planning(client));
    await account.settleAccount(tester);
    await tester.tap(find.text('Vorrat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Weitere Vorratsoptionen'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Bontext einfügen'));
    await tester.tap(find.text('Bontext einfügen'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('receipt-paste-text')),
      'LIDL\nMINI ROT 1,29 B\nSUMME 1,29',
    );
    await tester.tap(find.text('Artikel erkennen'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('MINI ROT'));
    await tester.pumpAndSettle();
    expect(find.text('Geprüfte Zutat · Tomaten'), findsOneWidget);
    expect(find.text('Bonpreis 1,29 € · 5,16 €/kg'), findsOneWidget);
    final undo = find.textContaining('Katalogmenge · zurück');
    await reveal(tester, undo);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(undo, findsNothing);
    expect(find.text('Bonpreis 1,29 €'), findsOneWidget);
    expect(find.text('Geprüfte Zutat · Tomaten'), findsOneWidget);
  });
  for (final shared in [false, true]) {
    final prior = mondayOf(DateTime.now().subtract(const Duration(days: 14)));
    final purchaseDate = dateKey(prior).split('-').reversed.join('.');
    testWidgets(
      'Confirmed receipt saves to ${shared ? 'household' : 'customer account'}',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final backend = account.AccountBackend();
        backend.documents[account.accountA] = {
          'revision': 1,
          'data': {
            'pantry': <dynamic>[],
            if (shared) 'activeHouseholdId': account.householdId,
          },
        };
        final client = (await tester.runAsync(
          () async => backend.client(account.accountA),
        ))!;
        await tester.runAsync(() => account.login(client));
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(client.dispose);
        });
        await tester.pumpWidget(account.planning(client));
        await account.settleAccount(tester);
        await tester.tap(find.text('Vorrat'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Weitere Vorratsoptionen'));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('Bontext einfügen'));
        await tester.tap(find.text('Bontext einfügen'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('receipt-paste-text')),
          'REWE\nDatum: $purchaseDate\nTOMATEN 250G 1,29 B\nSUMME 1,29',
        );
        await tester.tap(find.text('Artikel erkennen'));
        await tester.pumpAndSettle();
        expect(backend.documents[account.accountA]!['data']['pantry'], isEmpty);
        await tester.tap(find.text('1 Artikel übernehmen'));
        await account.settleAccount(tester);
        final data = backend.documents[account.accountA]!['data'] as Map;
        final stock = shared
            ? backend.shared['pantry'] as List
            : data['pantry'] as List;
        expect(stock, hasLength(1));
        expect(stock.single['name'], 'Tomaten');
        final ledger =
            (shared ? backend.shared : data)['shoppingPurchaseLedger'] as Map;
        expect(ledger['receipt-week:${dateKey(prior)}:tomato|g'], 250);
        expect(stock.single['sourceReceiptIds'], hasLength(1));
        expect(data['importedReceiptIds'], hasLength(1));
        final expenseLedger =
            (shared ? backend.shared : data)['receiptExpenses'] as Map;
        expect(expenseLedger, hasLength(1));
        expect(expenseLedger.values.single['week'], dateKey(prior));
        expect((expenseLedger.values.single as Map)['amountCents'], 129);
        expect(backend.documents[account.accountB], isNull);
        await tester.tap(find.byTooltip('Vorrat hinzufügen'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Meine Bonpreise'));
        await tester.pumpAndSettle();
        expect(find.textContaining('5,16 €/kg'), findsWidgets);
        expect(find.text('TOMATEN 250G'), findsWidgets);
        await tester.tap(find.text('Preisvergleich').last);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Für einen Vergleich brauchst du'),
          findsOneWidget,
        );
        await tester.tap(find.text('Verlauf').last);
        await tester.pumpAndSettle();
        expect(find.text('TOMATEN 250G'), findsWidgets);
        if (shared) {
          expect(data['pantry'], isEmpty);
          expect(backend.shared.containsKey('importedReceiptIds'), isFalse);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Real receipt review imports only selected food after confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const PlanningPage(recipes: [], isDemo: true),
        ),
      );
      await tester.tap(find.text('Vorrat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Weitere Vorratsoptionen'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Bontext einfügen'));
      await tester.tap(find.text('Bontext einfügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('receipt-paste-text')),
        'REWE\nJOGHURT 1,29 B\nMILCH 2,18 B\n2 Stk x 1,09\nMUELLBEUTEL 1,99 A\nSUMME 5,46',
      );
      await tester.tap(find.text('Artikel erkennen'));
      await tester.pumpAndSettle();
      expect(find.text('REWE · 3 Artikel · 2 ausgewählt'), findsOneWidget);
      final add = find.widgetWithText(FilledButton, '2 Artikel übernehmen');
      expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
      await tester.tap(find.text('Erkannt'));
      await tester.pumpAndSettle();
      expect(find.text('MUELLBEUTEL'), findsNothing);
      expect(find.text('2 Packungen'), findsOneWidget);
      await tester.tap(find.byTooltip('Joghurt abwählen'));
      await tester.pumpAndSettle();
      expect(find.text('1 Artikel übernehmen'), findsOneWidget);
      await tester.ensureVisible(find.text('Abgewählt'));
      await tester.tap(find.text('Abgewählt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Joghurt auswählen'));
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Joghurt'), findsOneWidget);
      expect(find.text('Milch'), findsOneWidget);
      expect(find.text('MUELLBEUTEL'), findsNothing);
      expect(find.text('2 Packungen'), findsOneWidget);
      await tester.tap(find.text('Joghurt'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Lebensmittel bearbeiten'));
      await tester.tap(find.text('Lebensmittel bearbeiten'));
      await tester.pumpAndSettle();
      expect(find.text('Lebensmittel bearbeiten'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Vorrat hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bontext einfügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('receipt-paste-text')),
        'REWE\nJOGHURT 1,29 B\nMILCH 2,18 B\n2 Stk x 1,09\nMUELLBEUTEL 1,99 A\nSUMME 5,46',
      );
      await tester.tap(find.text('Artikel erkennen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('bereits übernommen'), findsOneWidget);
      expect(find.text('Joghurt'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
