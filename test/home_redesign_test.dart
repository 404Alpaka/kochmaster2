import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase/supabase.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/auth/presentation/account_page.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/app_bottom_navigation.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  final recipes = DemoRecipeRepository().getAll();
  final today = DateTime.now();
  final week = mondayOf(today);
  const preview = ValueKey('home-overview-preview');
  Future<MemoryWeekStore> open(
    WidgetTester tester, {
    double width = 390,
    bool dark = false,
    double scale = 1,
    bool planned = false,
    bool stocked = true,
    bool liveGuest = false,
    bool shoppingOnly = false,
    bool signedIn = false,
    List<Recipe>? catalog,
    Map<String, Object?> preferences = const {},
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final user = signedIn
        ? User.fromJson({
            'id': 'home-member',
            'aud': 'authenticated',
            'app_metadata': <String, dynamic>{},
            'user_metadata': <String, dynamic>{},
            'created_at': '2026-12-01T12:00:00Z',
          })
        : null;
    await writeSessionDurable(
      'mise-preferences-${user?.id ?? 'guest'}',
      jsonEncode({
        if (stocked)
          'pantry': [
            {
              'ingredientId': 'spinach',
              'name': 'Spinat',
              'amount': '150 g',
              'expires': dateKey(today),
            },
            {'ingredientId': 'pasta', 'name': 'Nudeln', 'amount': '200 g'},
            {'ingredientId': 'tomato', 'name': 'Tomaten', 'amount': '300 g'},
            {
              'ingredientId': 'yogurt',
              'name': 'Joghurt',
              'amount': '200 g',
              'expires': dateKey(today.add(const Duration(days: 2))),
            },
            {
              'ingredientId': 'mushrooms',
              'name': 'Champignons',
              'amount': '200 g',
              'expires': dateKey(today.add(const Duration(days: 3))),
            },
          ],
        if (stocked)
          'preparedMeals': [
            {
              'id': 'lasagne',
              'name': 'Gemüse-Lasagne',
              'portions': 2,
              'location': 'Kühlschrank',
              'cookedOn': dateKey(today),
              'storedOn': dateKey(today),
            },
          ],
        if (stocked || shoppingOnly)
          'pantryShoppingItems': [
            {
              'ingredient_id': 'milk',
              'name': 'Milch',
              'quantity': 1,
              'unit': 'l',
            },
            {
              'ingredient_id': 'apple',
              'name': 'Äpfel',
              'quantity': 3,
              'unit': 'Stück',
            },
            {
              'ingredient_id': 'bread',
              'name': 'Brot',
              'quantity': 1,
              'unit': 'Stück',
            },
          ],
        ...preferences,
      }),
    );
    final store = MemoryWeekStore();
    if (planned) {
      store.rows[dateKey(week)] = WeeklyPlan(
        meals: {today.weekday - 1: PlannedMeal(recipes.first, 4)},
      ).toJson();
    }
    final client = liveGuest
        ? await tester.runAsync(
            () async => SupabaseClient(
              'https://example.supabase.co',
              'public-key',
              httpClient: MockClient(
                (_) async => http.Response(
                  '[]',
                  200,
                  headers: {'content-type': 'application/json'},
                ),
              ),
            ),
          )
        : null;
    if (client != null) {
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      });
    }
    if (const bool.fromEnvironment('CAPTURE_DESIGN')) {
      await tester.runAsync(() async {
        for (final (family, path) in [
          ('Ahem', 'assets/fonts/HankenGrotesk-Regular.ttf'),
          ('Roboto', 'assets/fonts/HankenGrotesk-Regular.ttf'),
          ('HankenGrotesk', 'assets/fonts/HankenGrotesk-Regular.ttf'),
          ('HankenGrotesk', 'assets/fonts/HankenGrotesk-Bold.ttf'),
          (
            'MaterialIcons',
            '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts/MaterialIcons-Regular.otf',
          ),
        ]) {
          await ui.loadFontFromList(
            await File(path).readAsBytes(),
            fontFamily: family,
          );
        }
      });
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RepaintBoundary(
          key: preview,
          child: PlanningPage(
            recipes: catalog ?? recipes,
            isDemo: true,
            store: store,
            client: client,
            user: user,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> capture(WidgetTester tester, String name) async {
    if (!const bool.fromEnvironment('CAPTURE_DESIGN')) return;
    await tester.runAsync(() async {
      final context = tester.element(find.byKey(preview));
      for (final source in [
        'assets/images/pantry-spinach.png',
        'assets/images/pantry-yogurt.png',
        'assets/images/pantry-mushrooms.png',
        ...recipes.map((recipe) => recipe.imageUrl).whereType<String>(),
      ]) {
        await precacheImage(AssetImage(source), context);
      }
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(find.byKey(preview))
          .toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory('build/design').create(recursive: true);
      await File('build/design/home-overview-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [320.0, 390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Kitchen overview fits $width, dark=$dark, with enlarged text',
        (tester) async {
          await open(tester, width: width, dark: dark, scale: 1.6);
          expect(find.byType(FloatingActionButton), findsNothing);
          expect(find.text('2 Portionen'), findsOneWidget);
          expect(find.text('3 Artikel'), findsOneWidget);
          expect(find.text('Zuerst verbrauchen'), findsOneWidget);
          expect(find.byKey(const ValueKey('home-create-plan')), findsNothing);
          expect(
            find.byKey(const ValueKey('home-browse-recipes')),
            findsNothing,
          );
          await reveal(
            tester,
            find.byKey(const ValueKey('home-start-cooking')),
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Vorrat').last);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<AppBottomNavigation>(find.byType(AppBottomNavigation))
                .selectedTab,
            2,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'Stock recommendation starts cooking without changing the saved plan',
    (tester) async {
      final store = await open(tester);
      expect(find.text('Heute für dich'), findsOneWidget);
      await capture(tester, 'light');
      await reveal(tester, find.byKey(const ValueKey('home-start-cooking')));
      await tester.tap(find.byKey(const ValueKey('home-start-cooking')));
      await tester.pumpAndSettle();
      expect(find.text('Zeit zu kochen.'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Planned meal retains its portions and is not duplicated as a recommendation',
    (tester) async {
      final store = await open(tester, planned: true);
      expect(find.byKey(const ValueKey('home-today-card')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-idea-${recipes.first.id}')),
        findsNothing,
      );
      await reveal(tester, find.byKey(const ValueKey('home-start-cooking')));
      await tester.tap(find.byKey(const ValueKey('home-start-cooking')));
      await tester.pumpAndSettle();
      expect(find.text('4 Portionen'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );
  for (final dark in [false, true]) {
    testWidgets('Member home leads with the planned meal, dark=$dark', (
      tester,
    ) async {
      final store = await open(
        tester,
        signedIn: true,
        planned: true,
        stocked: false,
        shoppingOnly: true,
        width: 487,
        dark: dark,
        preferences: {
          'pantry': [
            {'ingredientId': 'rice', 'name': 'Reis', 'amount': '1 kg'},
          ],
        },
      );
      final meal = find.byKey(const ValueKey('home-today-card'));
      final shopping = find.byKey(const ValueKey('home-open-shopping'));
      final pantry = find.byKey(const ValueKey('home-pantry-empty'));
      expect(
        tester.getTopLeft(meal).dy,
        lessThan(tester.getTopLeft(shopping).dy),
      );
      expect(
        tester.getTopLeft(shopping).dy,
        lessThan(tester.getTopLeft(pantry).dy),
      );
      expect(find.byKey(const ValueKey('home-account-invite')), findsNothing);
      expect(find.byKey(const ValueKey('home-next-inspiration')), findsNothing);
      expect(find.byKey(const ValueKey('home-prepared-summary')), findsNothing);
      expect(find.text('0 Portionen'), findsNothing);
      expect(
        find.text('Lebensmittel mit nahem Datum werden hier zuerst angezeigt.'),
        findsNothing,
      );
      await capture(tester, dark ? 'member-dark' : 'member-light');
      await tester.tap(find.byKey(const ValueKey('recipe-save-pasta')));
      await tester.pumpAndSettle();
      final saved =
          jsonDecode(readSession('mise-preferences-home-member')!) as Map;
      expect(saved['rememberedRecipes'], contains('pasta'));
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.byKey(const ValueKey('home-start-cooking')));
      await tester.pumpAndSettle();
      expect(find.text('4 Portionen'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [320.0, 390.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets('Member home fits $width, dark=$dark, with enlarged text', (
        tester,
      ) async {
        final store = await open(
          tester,
          signedIn: true,
          planned: true,
          width: width,
          dark: dark,
          scale: 1.6,
        );
        expect(find.byKey(const ValueKey('home-today-card')), findsOneWidget);
        expect(find.text('Zuerst verbrauchen'), findsOneWidget);
        expect(find.text('2 Portionen'), findsOneWidget);
        // Three planned ingredients and three manually added purchases.
        expect(find.text('6 Artikel'), findsOneWidget);
        expect(find.byKey(const ValueKey('home-account-invite')), findsNothing);
        await reveal(tester, find.byKey(const ValueKey('home-open-shopping')));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('home-open-shopping')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<AppBottomNavigation>(find.byType(AppBottomNavigation))
              .selectedTab,
          3,
        );
        await reveal(tester, find.text('Milch'));
        expect(find.text('Milch'), findsOneWidget);
        expect(store.saveCalls, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets(
    'Member without a planned meal keeps inspiration and stock status',
    (tester) async {
      final store = await open(
        tester,
        signedIn: true,
        stocked: false,
        preferences: {
          'pantry': [
            {'ingredientId': 'apple', 'name': 'Apfel', 'amount': '1 Stück'},
          ],
        },
      );
      expect(find.byKey(const ValueKey('home-account-invite')), findsNothing);
      expect(find.byKey(const ValueKey('home-today-card')), findsNothing);
      expect(find.byKey(const ValueKey('home-pantry-empty')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('home-next-inspiration')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('home-inspiration-rice')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('recipe-save-rice')), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Summary opens the real shopping list without changing the plan',
    (tester) async {
      final store = await open(tester);
      await reveal(tester, find.byKey(const ValueKey('home-open-shopping')));
      await tester.tap(find.byKey(const ValueKey('home-open-shopping')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppBottomNavigation>(find.byType(AppBottomNavigation))
            .selectedTab,
        3,
      );
      expect(find.text('Milch'), findsOneWidget);
      expect(store.saveCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Prepared summary opens stored meals and pantry tiles open the actual ingredient',
    (tester) async {
      await open(tester);
      await reveal(tester, find.byTooltip('Vorrat bearbeiten: Spinat'));
      await tester.tap(find.byTooltip('Vorrat bearbeiten: Spinat'));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsWidgets);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('home-prepared-summary')));
      await tester.tap(find.byKey(const ValueKey('home-prepared-summary')));
      await tester.pumpAndSettle();
      expect(find.text('Gemüse-Lasagne'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Empty home does not fabricate meals or ingredients', (
    tester,
  ) async {
    await open(tester, stocked: false, liveGuest: true);
    expect(find.text('0 Portionen'), findsNothing);
    expect(find.text('0 Artikel'), findsNothing);
    expect(find.byKey(const ValueKey('home-pantry-setup')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-account-invite')), findsOneWidget);
    expect(find.text('Heute für dich'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-start-cooking')), findsOneWidget);
    await capture(tester, 'empty');
    expect(tester.takeException(), isNull);
  });
  testWidgets('Personal recipe section uses saved feedback without pantry', (
    tester,
  ) async {
    await open(
      tester,
      stocked: false,
      preferences: {
        'favoriteRecipes': ['rice'],
        'recipeRatings': {'pasta': 2},
      },
    );
    final personal = find.byKey(const ValueKey('home-personal-recipes'));
    await reveal(tester, personal);
    await tester.tap(personal);
    await tester.pumpAndSettle();
    expect(find.textContaining('Dein Favorit'), findsOneWidget);
    expect(find.widgetWithText(ListTile, recipes.first.name), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Shopping assistant pre-fills, but does not add without confirmation',
    (tester) async {
      await open(
        tester,
        stocked: false,
        preferences: {
          'pantry': [
            {'ingredientId': 'rice', 'name': 'Reis', 'amount': '100 g'},
          ],
          'shoppingPurchaseLedger': {
            for (final ago in [0, 7, 14])
              '${dateKey(week.subtract(Duration(days: ago)))}:rice|g': 500,
          },
        },
      );
      await tester.tap(find.text('Einkauf').last);
      await tester.pumpAndSettle();
      final card = find.byKey(const PageStorageKey('shopping-assistant'));
      await reveal(tester, card);
      await tester.tap(card);
      await tester.pumpAndSettle();
      final add = find.byTooltip('Nachkauf übernehmen');
      await reveal(tester, add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Wie viel?'), findsOneWidget);
      expect(find.text('400'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shopping-rice-g')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Other inspiration cycles through distinct eligible recipes', (
    tester,
  ) async {
    final noPhoto = Recipe(
      id: 'soup',
      name: 'Tomatensuppe',
      minutes: 15,
      servings: 2,
      ingredients: recipes.first.ingredients,
      steps: const ['Zubereiten.'],
    );
    final store = await open(
      tester,
      stocked: false,
      catalog: [...recipes, recipes.first, noPhoto],
    );
    final next = find.byKey(const ValueKey('home-next-inspiration'));
    for (final id in ['pasta', 'rice', 'soup', 'pasta']) {
      expect(find.byKey(ValueKey('home-inspiration-$id')), findsOneWidget);
      await reveal(tester, next);
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    expect(store.saveCalls, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Other inspiration keeps dietary, hidden and time restrictions', (
    tester,
  ) async {
    Recipe idea(
      String id, {
      int minutes = 20,
      Set<String> diets = const {'Vegan'},
      Set<String> allergens = const {},
      Set<String>? mealTypes,
    }) => Recipe(
      id: id,
      name: id,
      minutes: minutes,
      servings: 2,
      ingredients: recipes.first.ingredients,
      steps: const ['Zubereiten.'],
      verifiedDiets: diets,
      verifiedAllergens: allergens,
      mealTypes: mealTypes,
    );
    await open(
      tester,
      stocked: false,
      catalog: [
        idea('allowed-a'),
        idea('hidden'),
        idea('meat', diets: {}),
        idea('milk', allergens: {'Milch'}),
        idea('breakfast', mealTypes: {'breakfast'}),
        idea('slow', minutes: 45),
        idea('allowed-b'),
      ],
      preferences: {
        'hiddenRecipes': ['hidden'],
        'survey': {
          'diet': 'Vegan',
          'exclusions': ['Milch'],
          'minutes': 30,
        },
      },
    );
    final next = find.byKey(const ValueKey('home-next-inspiration'));
    for (final id in ['allowed-a', 'allowed-b', 'allowed-a']) {
      expect(find.byKey(ValueKey('home-inspiration-$id')), findsOneWidget);
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
  testWidgets('A single eligible inspiration disables Other idea', (
    tester,
  ) async {
    await open(
      tester,
      stocked: false,
      preferences: {
        'hiddenRecipes': ['rice'],
      },
    );
    expect(
      find.byKey(const ValueKey('home-inspiration-pasta')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(
            find.byKey(const ValueKey('home-next-inspiration')),
          )
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('Guest can save an inspiration and keep it when returning home', (
    tester,
  ) async {
    final store = await open(tester, stocked: false);
    await tester.tap(find.byKey(const ValueKey('home-next-inspiration')));
    await tester.pumpAndSettle();
    final bookmark = find.byKey(const ValueKey('recipe-save-rice'));
    await reveal(tester, bookmark);
    await tester.tap(bookmark);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Gemerkt: Brokkoli-Reis-Pfanne'), findsOneWidget);
    final saved = jsonDecode(readSession('mise-preferences-guest')!) as Map;
    expect(saved['rememberedRecipes'], contains('rice'));
    await tester.pump(const Duration(seconds: 5));
    await reveal(tester, find.byKey(const ValueKey('home-open-inspiration')));
    await tester.tap(find.byKey(const ValueKey('home-open-inspiration')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Start'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-inspiration-rice')), findsOneWidget);
    expect(find.byTooltip('Gemerkt: Brokkoli-Reis-Pfanne'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(tester.takeException(), isNull);
  });
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'Empty live guest fits $width, dark=$dark, with enlarged text',
        (tester) async {
          final store = await open(
            tester,
            stocked: false,
            liveGuest: true,
            width: width,
            dark: dark,
            scale: 1.6,
          );
          expect(
            find.byKey(const ValueKey('home-prepared-summary')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('home-open-shopping')),
            findsNothing,
          );
          await reveal(
            tester,
            find.byKey(const ValueKey('home-add-first-ingredient')),
          );
          expect(tester.takeException(), isNull);
          await reveal(
            tester,
            find.byKey(const ValueKey('home-open-inspiration')),
          );
          await tester.tap(find.byKey(const ValueKey('home-open-inspiration')));
          await tester.pumpAndSettle();
          expect(find.widgetWithText(TextButton, 'Start'), findsOneWidget);
          expect(store.saveCalls, 0);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('Guest sign-in hint opens the existing account screen', (
    tester,
  ) async {
    final store = await open(tester, stocked: false, liveGuest: true);
    await reveal(tester, find.byKey(const ValueKey('home-sign-in')));
    await tester.tap(find.byKey(const ValueKey('home-sign-in')));
    await tester.pumpAndSettle();
    expect(find.byType(AccountPage), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Guest can add a first ingredient without signing in', (
    tester,
  ) async {
    final store = await open(tester, stocked: false);
    await reveal(
      tester,
      find.byKey(const ValueKey('home-add-first-ingredient')),
    );
    await tester.tap(find.byKey(const ValueKey('home-add-first-ingredient')));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsWidgets);
    expect(find.byType(AccountPage), findsNothing);
    expect(store.saveCalls, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'A single positive shopping count remains visible without a zero tile',
    (tester) async {
      await open(
        tester,
        stocked: false,
        shoppingOnly: true,
        width: 320,
        scale: 1.6,
      );
      expect(find.byKey(const ValueKey('home-prepared-summary')), findsNothing);
      expect(find.text('3 Artikel'), findsOneWidget);
      expect(find.text('0 Portionen'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Dark home keeps actual stock and recommendations readable', (
    tester,
  ) async {
    await open(tester, dark: true);
    await capture(tester, 'dark');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Recipe search opens with keyboard, closes and reopens', (tester) async {
    await open(tester, width: 390, liveGuest: true);
    addTearDown(tester.view.resetViewInsets);
    await tester.tap(find.text('Rezepte').last);
    await tester.pumpAndSettle();
    for (final submit in [false, true]) {
      await tester.tap(find.byKey(const ValueKey('open-recipe-search')));
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      expect(find.text('Rezepte entdecken'), findsOneWidget);
      expect(find.byType(AppBottomNavigation), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Brokkoli');
      await tester.pumpAndSettle();
      expect(find.text('Brokkoli-Reis-Pfanne'), findsWidgets);
      if (submit) {
        await tester.testTextInput.receiveAction(TextInputAction.search);
      } else {
        await tester.tap(find.byTooltip('Suche löschen'));
      }
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Rezepte entdecken'), findsOneWidget);
      expect(find.byType(AppBottomNavigation), findsOneWidget);
      expect(find.text(submit ? 'Suchergebnisse' : 'Rezept des Tages'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Home search focuses discovery and filters by ingredient', (
    tester,
  ) async {
    await open(tester);
    for (final label in [
      'Beliebt',
      'Saisonal',
      'Für Gäste',
      'Menüs',
      'Gesund',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('home-search')));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(TextField).first, 'Brokkoli');
    await tester.pumpAndSettle();
    expect(find.text('Brokkoli-Reis-Pfanne'), findsWidgets);
  });

  testWidgets('Home offers opens the market browser', (tester) async {
    await open(tester);
    final offers = find.byKey(const ValueKey('home-offers'));
    await reveal(tester, offers);
    await tester.tap(offers);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shopping-choose-markets')),
      findsOneWidget,
    );
  });

  testWidgets('Pantry results omit the featured meal and open recipe details', (
    tester,
  ) async {
    await open(tester);
    final all = find.text('Alle anzeigen ›');
    await reveal(tester, all);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, recipes.first.name), findsNothing);
    final other = find.widgetWithText(ListTile, recipes.last.name);
    await tester.tap(other);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Jetzt kochen'), findsOneWidget);
  });
}
