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
        await reveal(tester, find.byKey(const ValueKey('home-create-plan')));
        await tester.tap(find.byKey(const ValueKey('home-create-plan')));
        await tester.pumpAndSettle();
        final options = find.byKey(const ValueKey('first-plan-options'));
        await reveal(tester, options);
        await tester.tap(options);
        await tester.pumpAndSettle();
        final toggle = find.byKey(const ValueKey('planning-use-rewe-offers'));
        await reveal(tester, toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('planning-offer-purchase-date')),
          findsOneWidget,
        );
        await tester.tap(find.text('Vorschlag ansehen'));
        await tester.pumpAndSettle();
        await reveal(
          tester,
          find.text('Mit REWE-Angeboten geplant'),
          delta: 180,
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
      await reveal(tester, find.byKey(const ValueKey('home-create-plan')));
      await tester.tap(find.byKey(const ValueKey('home-create-plan')));
      await tester.pumpAndSettle();
      final options = find.byKey(const ValueKey('first-plan-options'));
      await reveal(tester, options);
      await tester.tap(options);
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('planning-use-rewe-offers'));
      await reveal(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vorschlag ansehen'));
      await tester.pumpAndSettle();
      final fallback = find.text('REWE-Angebote noch nicht berücksichtigt');
      await reveal(tester, fallback);
      expect(fallback, findsOneWidget);
      expect(find.text('Wochenplan übernehmen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
