import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'market_offers_test.dart' show MemoryOffersRepository, testMarket;
import 'scroll_helpers.dart';

void main() {
  final recipes = [
    for (var index = 0; index < 3; index++)
      Recipe(
        id: 'offer-meal-$index',
        name: 'Tomatengericht $index',
        minutes: 20,
        servings: 2,
        ingredients: const [IngredientAmount('tomato', 'Tomaten', 200, 'g')],
        steps: const ['Garen.'],
        verifiedAllergens: const {},
        verifiedDiets: const {'Vegan', 'Vegetarisch'},
      ),
  ];
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets(
      'Offer-aware plan uses shopping date and explains REWE products at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await LocalStore.instance.write(
          'mise-market-offers:demo:guest',
          jsonEncode({
            'markets': [testMarket.toJson()],
          }),
        );
        final repository = MemoryOffersRepository();
        await tester.pumpWidget(
          MaterialApp(
            theme: width == 390 ? AppTheme.dark : AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.6 : 1)),
              child: child!,
            ),
            home: PlanningPage(
              recipes: recipes,
              isDemo: true,
              offersRepository: repository,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Plan').last);
        await tester.pumpAndSettle();
        await reveal(tester, find.byKey(const ValueKey('week-primary-action')));
        await tester.tap(find.byKey(const ValueKey('week-primary-action')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('onboarding-market-REWE')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('onboarding-market-REWE')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(ValueKey('rewe-branch-${testMarket.key}')),
          findsOneWidget,
        );
        await finishOnboarding(tester);
        await reveal(
          tester,
          find.text('Mit REWE-Angeboten geplant'),
          delta: -180,
        );
        expect(find.text('Mit REWE-Angeboten geplant'), findsOneWidget);
        expect(
          find.textContaining('Weitere Preise und Pfand sind offen'),
          findsOneWidget,
        );
        await reveal(tester, find.text('Passende Produkte & Packungen'));
        await tester.tap(find.text('Passende Produkte & Packungen'));
        await tester.pumpAndSettle();
        expect(find.text('Rispentomaten'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'Unavailable live source keeps ordinary planning and labels the fallback',
    (tester) async {
      await LocalStore.instance.write(
        'mise-market-offers:demo:guest',
        jsonEncode({
          'markets': [testMarket.toJson()],
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningPage(
            recipes: recipes,
            isDemo: true,
            offersRepository: MemoryOffersRepository()..unavailable = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan').last);
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('week-primary-action')));
      await tester.tap(find.byKey(const ValueKey('week-primary-action')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('onboarding-market-REWE')));
      await tester.pumpAndSettle();
      await finishOnboarding(tester);
      final fallback = find.text('REWE-Angebote noch nicht berücksichtigt');
      await reveal(tester, fallback);
      expect(fallback, findsOneWidget);
      expect(find.text('Wochenplan übernehmen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
