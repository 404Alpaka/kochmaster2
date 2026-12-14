import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/presentation/account_page.dart';
import 'package:kochmaster/features/cooking_assistant/presentation/cooking_assistant_page.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

import 'account_household_test.dart' as account;

void main() {
  const capture = bool.fromEnvironment('CAPTURE_DESIGN');
  const boundary = ValueKey('profile-assistant-preview');
  Future<void> open(
    WidgetTester tester,
    double width,
    double scale,
    bool dark,
  ) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    if (capture) {
      await tester.runAsync(() async {
        await ui.loadFontFromList(
          await File('assets/fonts/HankenGrotesk-Regular.ttf').readAsBytes(),
          fontFamily: 'Roboto',
        );
        for (final weight in ['Regular', 'Bold']) {
          await ui.loadFontFromList(
            await File('assets/fonts/HankenGrotesk-$weight.ttf').readAsBytes(),
            fontFamily: 'HankenGrotesk',
          );
        }
        await ui.loadFontFromList(
          await File('assets/fonts/HankenGrotesk-Regular.ttf').readAsBytes(),
          fontFamily: 'Ahem',
        );
        await ui.loadFontFromList(
          await File(
            '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes(),
          fontFamily: 'MaterialIcons',
        );
      });
    }
    final backend = account.AccountBackend();
    final client = (await tester.runAsync(
      () async => backend.client(account.accountA),
    ))!;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: boundary, child: child!),
        ),
        home: PlanningPage(
          recipes: DemoRecipeRepository().getAll(),
          isDemo: false,
          client: client,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> snapshot(WidgetTester tester, String name) async {
    if (!capture) return;
    if (name == '07-profile-sign-in') {
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/images/profile-tomatoes.png'),
          tester.element(find.byKey(boundary)),
        ),
      );
    }
    await tester.pumpAndSettle();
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

  for (final (width, scale, dark) in [
    (320.0, 1.0, false),
    (320.0, 1.6, true),
    (390.0, 1.0, false),
    (1280.0, 1.6, true),
  ]) {
    testWidgets(
      'Guest sign-in stays above the navigation at $width, scale=$scale, dark=$dark',
      (tester) async {
        await open(tester, width, scale, dark);
        await tester.tap(find.byTooltip('Zum Profil'));
        await tester.pumpAndSettle();
        final signIn = find.byKey(const ValueKey('profile-sign-in'));
        expect(signIn, findsOneWidget);
        expect(
          tester.getRect(signIn).bottom,
          lessThan(
            tester.getRect(find.byKey(const ValueKey('app-bottom-dock'))).top,
          ),
        );
        expect(signIn.hitTestable(), findsOneWidget);
        expect(find.text('Anmelden oder registrieren'), findsOneWidget);
        if (width == 390) await snapshot(tester, '07-profile-sign-in');
        await tester.tap(signIn);
        await tester.pumpAndSettle();
        expect(find.byType(AccountPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final (width, scale, dark) in [
    (320.0, 1.6, true),
    (390.0, 1.0, false),
    (1280.0, 1.6, true),
  ]) {
    testWidgets(
      'Assistant starters and keyboard composer remain usable at $width, scale=$scale',
      (tester) async {
        await open(tester, width, scale, dark);
        await tester.tap(find.byKey(const ValueKey('home-cooking-assistant')));
        await tester.pumpAndSettle();
        expect(find.byType(CookingAssistantPage), findsOneWidget);
        expect(find.byKey(const ValueKey('assistant-welcome')), findsOneWidget);
        final send = find.byKey(const ValueKey('cooking-assistant-send'));
        expect(tester.widget<IconButton>(send).onPressed, isNull);
        if (width == 390) await snapshot(tester, '08-assistant-start');
        final starter = find.byKey(const ValueKey('assistant-starter-0'));
        await tester.ensureVisible(starter);
        await tester.pumpAndSettle();
        await tester.tap(starter);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('assistant-welcome')), findsNothing);
        await tester.enterText(
          find.byKey(const ValueKey('cooking-assistant-input')),
          'Ohne Milch',
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        expect(tester.widget<IconButton>(send).onPressed, isNotNull);
        expect(tester.getRect(send).bottom, lessThanOrEqualTo(600));
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(find.widgetWithText(InputChip, 'Ohne Milch'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
