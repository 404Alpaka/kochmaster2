import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';

import 'scroll_helpers.dart';

void main() {
  testWidgets(
    'Confirmed receipt totals include non-stock purchases and do not replace manual expenses',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final week = dateKey(mondayOf(DateTime.now()));
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'weeklyExpenses': {week: 25},
          'receiptExpenses': {
            'earlier': {
              'id': 'earlier',
              'week': week,
              'amountCents': 300,
              'source': 'Früherer Bon',
            },
            'other-week': {
              'id': 'other-week',
              'week': '2020-01-06',
              'amountCents': 999,
              'source': 'Andere Woche',
            },
          },
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const PlanningPage(recipes: [], isDemo: true),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vorrat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Weitere Vorratsoptionen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bontext einfügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('receipt-paste-text')),
        'REWE\nJOGHURT 1,29 B\nMUELLBEUTEL 1,99 A\nSUMME 3,28',
      );
      await tester.tap(find.text('Artikel erkennen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Importoptionen'));
      await tester.pumpAndSettle();
      final amount = find.widgetWithText(
        TextFormField,
        'Bestätigter Bonbetrag in €',
      );
      await reveal(tester, amount);
      expect(tester.widget<TextFormField>(amount).initialValue, '3,28');
      await tester.enterText(amount, '3,00');
      final confirm = find.text('Fertig');
      await reveal(tester, confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 Artikel übernehmen'));
      await tester.pumpAndSettle();
      final data = jsonDecode(readSession('mise-preferences-guest')!) as Map;
      expect(data['weeklyExpenses'][week], 25);
      final receipts = data['receiptExpenses'] as Map;
      expect(receipts, hasLength(3));
      expect(
        receipts.values
            .where((row) => row['week'] == week)
            .fold<int>(0, (sum, row) => sum + (row['amountCents'] as int)),
        600,
      );
      expect((data['pantry'] as List).single['name'], 'Joghurt');
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      expect(find.textContaining('44,00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
