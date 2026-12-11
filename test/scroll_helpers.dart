import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> advanceOnboarding(WidgetTester tester, int count) async {
  for (var step = 0; step < count; step++) {
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}

Future<void> finishOnboarding(WidgetTester tester) async {
  for (var step = 0; step < 7; step++) {
    if (find.byKey(const ValueKey('onboarding-next')).evaluate().isEmpty) {
      return;
    }
    await advanceOnboarding(tester, 1);
  }
  expect(find.byKey(const ValueKey('onboarding-next')), findsNothing);
}

Future<void> openMealAdjustments(WidgetTester tester, int day) async {
  final button = find.byKey(ValueKey('meal-adjustments-$day'));
  await reveal(tester, button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> adjustPlannedServings(
  WidgetTester tester,
  int day,
  int delta,
) async {
  await openMealAdjustments(tester, day);
  await tester.tap(
    find.byKey(ValueKey('${delta > 0 ? 'increase' : 'decrease'}-$day')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Fertig'));
  await tester.pumpAndSettle();
}

Future<void> reveal(
  WidgetTester tester,
  Finder finder, {
  double delta = 150,
}) async {
  Future<bool> locate(Finder target) async {
    if (target.evaluate().isNotEmpty) {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      return true;
    }
    final scrollable = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final step in [delta, -delta]) {
      try {
        await tester.scrollUntilVisible(
          target,
          step,
          scrollable: scrollable,
          maxScrolls: 50,
        );
        await tester.pumpAndSettle();
        return true;
      } on StateError {
        // A lazy list may need to be traversed in the other direction.
      }
    }
    return false;
  }

  final description = finder.describeMatch(Plurality.zero);
  final proposal = RegExp(r'proposal-free-(\d)').firstMatch(description);
  Finder? disclosure;
  if (proposal != null) {
    disclosure = find.byKey(ValueKey('proposal-options-${proposal.group(1)}'));
  } else if (description.contains('Händlervergleich') ||
      description.contains('Nächste Woche') ||
      description.contains('Vorherige Woche')) {
    disclosure = find.text('Woche & weitere Möglichkeiten');
  } else if (description.contains('So kommt es auf den Tisch')) {
    disclosure = find.text('Zubereitung ansehen');
  } else if (description.contains('Kosten pro Portion') ||
      description.contains('Private Notiz') ||
      description.contains('Ausblenden')) {
    disclosure = find.text('Notizen & weitere Aktionen');
  } else if (description.contains('FilterChip') &&
      find
          .byKey(const ValueKey('food-preferences-allergens'))
          .evaluate()
          .isNotEmpty) {
    disclosure = find.byKey(const ValueKey('food-preferences-allergens'));
  }
  if (finder.evaluate().isEmpty &&
      disclosure != null &&
      await locate(disclosure)) {
    await tester.tap(disclosure);
    await tester.pumpAndSettle();
  }
  if (await locate(finder)) return;
  if (description.contains('CheckboxListTile')) {
    final completed = find.byKey(const ValueKey('shopping-completed'));
    if (await locate(completed)) {
      await tester.tap(completed);
      await tester.pumpAndSettle();
      if (await locate(finder)) return;
    }
  }
  throw TestFailure('Das Bedienelement wurde nicht gefunden: $description');
}
