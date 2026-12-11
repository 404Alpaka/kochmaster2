import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/presentation/food_preferences_page.dart';
import 'package:kochmaster/features/offers/presentation/market_offers_controller.dart';
import 'package:kochmaster/features/offers/presentation/rewe_market_picker.dart';

import 'market_offers_test.dart' show MemoryOffersRepository, testMarket;
import 'scroll_helpers.dart';

void main() {
  for (final unavailable in [false, true]) {
    testWidgets('REWE branch search with unavailable=$unavailable', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryOffersRepository()..unavailable = unavailable;
      final controller = MarketOffersController(
        repository: repository,
        storageKey: 'branch-search-test',
      );
      addTearDown(controller.dispose);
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
                      builder: (_) => FoodPreferencesPage(
                        creatingPlan: true,
                        offersController: controller,
                        initial: const FoodPreferences(
                          diet: 'Ohne Einschränkung',
                          exclusions: {},
                          servings: 2,
                          days: 3,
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
      await tester.tap(find.text('Starten'));
      await tester.pumpAndSettle();
      expect(find.byType(ReweMarketPicker), findsNothing);
      expect(
        tester
            .widget<InkWell>(
              find.byKey(const ValueKey('onboarding-market-Lidl')),
            )
            .onTap,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('onboarding-market-REWE')));
      await tester.pumpAndSettle();
      expect(find.byType(ReweMarketPicker), findsOneWidget);
      expect(find.text('Angebote für die Planung'), findsNothing);
      final search = find.byKey(const ValueKey('rewe-market-search'));
      await tester.ensureVisible(search);
      await tester.enterText(search, '21079');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      if (unavailable) {
        expect(
          find.textContaining('Marktsuche ist gerade nicht erreichbar'),
          findsOneWidget,
        );
        expect(controller.markets, isEmpty);
      } else {
        final branch = find.byKey(ValueKey('rewe-branch-${testMarket.key}'));
        await tester.ensureVisible(branch);
        await tester.tap(branch);
        await tester.pumpAndSettle();
        expect(controller.markets.single.key, testMarket.key);
        // Adding a bookmark must not commit the planning preferences early.
        expect(controller.planningOptions.enabled, isFalse);
      }
      await finishOnboarding(tester);
      expect(result!.supermarkets, {'REWE'});
      expect(result!.offerPlanning.enabled, !unavailable);
      expect(
        result!.offerPlanning.marketKey,
        unavailable ? isNull : testMarket.key,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
