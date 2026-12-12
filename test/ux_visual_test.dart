import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  testWidgets('Capture and inspect the implemented first-use screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await ui.loadFontFromList(
        await File('C:/Windows/Fonts/segoeui.ttf').readAsBytes(),
        fontFamily: 'Ahem',
      );
      for (final font in ['segoeui.ttf', 'seguisb.ttf', 'segoeuib.ttf']) {
        await ui.loadFontFromList(
          await File('C:/Windows/Fonts/$font').readAsBytes(),
          fontFamily: 'Roboto',
        );
      }
      await ui.loadFontFromList(
        await File('C:/Windows/Fonts/seguiemj.ttf').readAsBytes(),
        fontFamily: 'Segoe UI Emoji',
      );
      await ui.loadFontFromList(
        await File(
          'C:/Users/klaeh/develop/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes(),
        fontFamily: 'MaterialIcons',
      );
    });
    const boundary = ValueKey('ux-preview');
    final recipes = DemoRecipeRepository().getAll();
    Widget app({MemoryWeekStore? store, String id = 'guest'}) => MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) =>
          RepaintBoundary(key: boundary, child: child!),
      home: PlanningPage(
        key: ValueKey(id),
        recipes: recipes,
        isDemo: true,
        store: store,
      ),
    );
    Future<void> capture(String name) async {
      await tester.runAsync(() async {
        final context = tester.element(find.byType(Scaffold).first);
        await precacheImage(
          const AssetImage('assets/images/rewe_logo.png'),
          context,
        );
        for (final recipe in recipes) {
          final source = recipe.imageUrl;
          if (source != null &&
              source.startsWith('assets/') &&
              context.mounted) {
            await precacheImage(AssetImage(source), context);
          }
        }
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final bitmap = await tester
            .renderObject<RenderRepaintBoundary>(find.byKey(boundary))
            .toImage(pixelRatio: 2);
        final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
        await Directory('build/ux-review').create(recursive: true);
        await File('build/ux-review/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        bitmap.dispose();
      });
    }

    await tester.pumpWidget(app());
    await capture('01-start');
    await tester.tap(find.text('Einkauf'));
    await tester.pumpAndSettle();
    await capture('06d-shopping-empty');
    await tester.tap(find.text('Vorrat'));
    await tester.pumpAndSettle();
    await capture('07a-pantry-empty');
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    await capture('01b-plan-empty');
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan').last);
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('week-primary-action')));
    await tester.tap(find.byKey(const ValueKey('week-primary-action')));
    await tester.pumpAndSettle();
    await capture('02-preferences');
    await tester.tap(find.byKey(const ValueKey('onboarding-market-REWE')));
    await tester.pumpAndSettle();
    await capture('02-rewe-market');
    await tester.tap(find.byKey(const ValueKey('onboarding-market-REWE')));
    await tester.pumpAndSettle();
    for (var step = 1; step <= 6; step++) {
      await advanceOnboarding(tester, 1);
      await capture('02-preferences-$step');
    }
    await finishOnboarding(tester);
    await capture('03-proposal');
    await tester.tap(find.text('Rezepte'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Tomaten-Spinat');
    await tester.pumpAndSettle();
    final menu = find.byTooltip('Rezeptaktionen für Tomaten-Spinat-Pasta');
    await reveal(tester, menu);
    await tester.longPress(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rezept ansehen').last);
    await tester.pumpAndSettle();
    await capture('04-recipe');
    final store = MemoryWeekStore();
    store.rows[dateKey(mondayOf(DateTime.now()))] = WeeklyPlan(
      meals: {
        DateTime.now().weekday - 1: PlannedMeal(recipes.first, 2),
        6: PlannedMeal(recipes.last, 2),
      },
    ).toJson();
    await tester.pumpWidget(const SizedBox());
    for (final key
        in LocalStore.instance.keys
            .where((key) => key.startsWith('mise-draft:'))
            .toList()) {
      await LocalStore.instance.write(key, null);
    }
    writeSession(
      'mise-preferences-guest',
      '{"pantry":[{"ingredientId":"rice","name":"Reis","amount":"200 g"}]}',
    );
    await tester.pumpWidget(app(store: store, id: 'filled'));
    await tester.pumpAndSettle();
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    await capture('01c-start-planned');
    await reveal(tester, find.byKey(const ValueKey('home-open-shopping')));
    await capture('01d-start-kitchen');
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    await capture('05-plan');
    await openMealAdjustments(tester, DateTime.now().weekday - 1);
    await capture('05b-plan-adjustments');
    await tester.tap(find.text('Fertig'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einkauf'));
    await tester.pumpAndSettle();
    final stockToggle = find.widgetWithText(
      SwitchListTile,
      'Vorrat berücksichtigen',
    );
    await reveal(tester, stockToggle);
    await tester.tap(stockToggle);
    await tester.pumpAndSettle();
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    await capture('06-shopping');
    final bought = find.widgetWithText(CheckboxListTile, 'Brokkoli');
    await reveal(tester, bought);
    await tester.tap(bought);
    await tester.pumpAndSettle();
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await capture('06b-shopping-checked');
    await tester.tap(find.byKey(const ValueKey('shopping-finish')));
    await tester.pumpAndSettle();
    await capture('06c-shopping-review');
    await tester.pumpWidget(const SizedBox());
    writeSession(
      'mise-preferences-guest',
      jsonEncode({
        'pantry': [
          {
            'ingredientId': 'spinach',
            'name': 'Babyspinat',
            'amount': '150 g',
            'location': 'Kühlschrank',
            'expires': DateTime.now()
                .add(const Duration(days: 1))
                .toIso8601String()
                .substring(0, 10),
          },
          {
            'ingredientId': 'tomato',
            'name': 'Tomaten',
            'amount': '200 g',
            'location': 'Kühlschrank',
            'expires': DateTime.now()
                .add(const Duration(days: 5))
                .toIso8601String()
                .substring(0, 10),
          },
          {
            'ingredientId': 'rice',
            'name': 'Reis',
            'amount': '600 g',
            'location': 'Trocken',
          },
          {
            'ingredientId': 'broccoli',
            'name': 'Brokkoli',
            'amount': '300 g',
            'location': 'Gefrierfach',
          },
        ],
      }),
    );
    await tester.pumpWidget(app(id: 'pantry-filled'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vorrat'));
    await tester.pumpAndSettle();
    await capture('07-pantry');
    await tester.tap(find.byTooltip('Menge ändern: Babyspinat'));
    await tester.pumpAndSettle();
    await capture('07c-pantry-amount');
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    final freezer = find.widgetWithText(ChoiceChip, 'Gefrierfach');
    await reveal(tester, freezer);
    await tester.tap(freezer);
    await tester.pumpAndSettle();
    await capture('07b-pantry-freezer');
    await reveal(tester, find.byKey(const ValueKey('pantry-cook')));
    await tester.tap(find.byKey(const ValueKey('pantry-cook')));
    await tester.pumpAndSettle();
    await capture('08-pantry-recipes');
    await reveal(tester, find.text('Das fehlt noch:'));
    await capture('08b-pantry-missing');
    await tester.pumpWidget(const SizedBox());
  }, skip: !const bool.fromEnvironment('CAPTURE_UX'));
}
