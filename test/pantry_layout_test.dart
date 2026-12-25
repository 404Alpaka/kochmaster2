import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

import 'scroll_helpers.dart';

void main() {
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('Leerer und gefüllter Vorrat bei $width', (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const capture = bool.fromEnvironment('CAPTURE_DESIGN');
      if (capture) {
        await tester.runAsync(() async {
          await ui.loadFontFromList(
            await File('C:/Windows/Fonts/segoeui.ttf').readAsBytes(),
            fontFamily: 'Roboto',
          );
          await ui.loadFontFromList(
            await File(
              'C:/Users/klaeh/develop/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            ).readAsBytes(),
            fontFamily: 'MaterialIcons',
          );
        });
      }
      const preview = ValueKey('pantry-preview');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: RepaintBoundary(
            key: preview,
            child: PlanningPage(
              isDemo: true,
              recipes: DemoRecipeRepository().getAll(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vorrat'));
      await tester.pumpAndSettle();
      expect(find.text('Was hast du zu Hause?'), findsOneWidget);
      expect(find.byKey(const ValueKey('pantry-add-item')), findsNothing);
      expect(find.text('Kassenbon scannen'), findsOneWidget);
      expect(find.byTooltip('Weitere Vorratsoptionen'), findsOneWidget);
      Future<void> snapshot(String state) async {
        if (!capture || width != 390) return;
        await tester.runAsync(() async {
          final image = await tester
              .renderObject<RenderRepaintBoundary>(find.byKey(preview))
              .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory('build/design').create(recursive: true);
          await File('build/design/pantry-$state.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await snapshot('empty');
      await tester.tap(find.byTooltip('Weitere Vorratsoptionen'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Beispiel-Bon ausprobieren'));
      await tester.tap(find.text('Beispiel-Bon ausprobieren'));
      await tester.pumpAndSettle();
      expect(find.text('Einkauf überprüfen'), findsOneWidget);
      expect(find.text('Zu prüfen 1'), findsOneWidget);
      await tester.tap(find.text('7 Artikel übernehmen'));
      await tester.pumpAndSettle();
      expect(find.text('Was hast du zu Hause?'), findsNothing);
      expect(find.text('Bald verbrauchen'), findsOneWidget);
      final urgent = find.byKey(const ValueKey('pantry-urgent'));
      expect(
        find.descendant(of: urgent, matching: find.text('Babyspinat')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: urgent, matching: find.text('Morgen')),
        findsOneWidget,
      );
      expect(find.byTooltip('Vorrat hinzufügen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await snapshot('filled');
      final dryFilter = find.widgetWithText(ChoiceChip, 'Trocken');
      await reveal(tester, dryFilter);
      await tester.tap(dryFilter);
      await tester.pumpAndSettle();
      expect(find.text('Basmatireis'), findsOneWidget);
      expect(find.text('Babyspinat'), findsNothing);
      expect(find.text('Bald verbrauchen'), findsNothing);
      final cookedFilter = find.widgetWithText(ChoiceChip, 'Gekocht');
      await reveal(tester, cookedFilter);
      await tester.tap(cookedFilter);
      await tester.pumpAndSettle();
      expect(
        find.text('Hier ist noch Platz. Füge neue Vorräte hinzu.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Vorrat hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manuell hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Lebensmittel erfassen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
