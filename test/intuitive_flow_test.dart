import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase/supabase.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/auth/presentation/account_page.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/shopping_categories.dart';
import 'package:kochmaster/features/shopping/domain/shopping_pantry.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';
import 'account_household_test.dart' as account;

void main() {
  test(
    'Shopping stock is deducted once and explicit additions stay intact',
    () {
      final purchases = shoppingPurchases(
        items: const [
          IngredientAmount('rice', 'Reis', 700, 'g'),
          IngredientAmount('milk', 'Milch', 1000, 'ml'),
        ],
        recipeDemand: const [IngredientAmount('rice', 'Reis', 500, 'g')],
        pantry: [
          {'ingredientId': 'rice', 'amount': '200 g'},
          {'ingredientId': 'rice', 'amount': '1 kg', 'expires': '2026-12-01'},
          {'ingredientId': 'milk', 'amount': '2 l'},
        ],
        today: DateTime(2026, 12, 2),
        useStock: true,
      );
      expect(purchases.first.stockQuantity, 200);
      expect(purchases.first.quantity, 500);
      expect(purchases.last.quantity, 1000);
      expect(suggestedShoppingCategory('Reis'), 'Vorratsschrank');
      expect(suggestedShoppingCategory('Eier'), 'Kühlregal');
      expect(suggestedShoppingCategory('Äpfel'), 'Gemüse & Obst');
    },
  );

  testWidgets('Only selected nonconsecutive weekdays are proposed and saved', (
    tester,
  ) async {
    writeSession(
      'mise-preferences-guest',
      jsonEncode({
        'survey': {
          'completed': true,
          'days': 2,
          'selectedDays': [2, 4],
          'startDay': 2,
        },
      }),
    );
    final store = MemoryWeekStore();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PlanningPage(
          recipes: DemoRecipeRepository().getAll(),
          isDemo: true,
          store: store,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('week-primary-action')));
    await tester.tap(find.byKey(const ValueKey('week-primary-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wochenplan übernehmen'));
    await tester.pumpAndSettle();
    final saved = WeeklyPlan.fromJson(
      store.rows[dateKey(mondayOf(DateTime.now()))]!,
      const [],
    );
    expect(saved.meals.keys.toSet(), {2, 4});
    expect(store.saveCalls, 1);
  });

  testWidgets(
    'Live-configured guest keeps a draft across restart and confirms locally',
    (tester) async {
      var networkCalls = 0;
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.supabase.co',
          'public-key',
          httpClient: MockClient((request) async {
            networkCalls++;
            return http.Response(
              '[]',
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      });
      Widget app() => MaterialApp(
        theme: AppTheme.light,
        home: PlanningPage(
          recipes: DemoRecipeRepository().getAll(),
          isDemo: false,
          client: client,
        ),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Kochen starten'), findsOneWidget);
      await tester.tap(find.text('Plan').last);
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('week-primary-action')));
      await tester.tap(find.byKey(const ValueKey('week-primary-action')));
      await tester.pumpAndSettle();
      await finishOnboarding(tester);
      expect(find.text('Dein Wochenvorschlag'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      LocalStore.instance = LocalStore(
        preferences: LocalStore.instance.preferences,
      );
      await LocalStore.instance.initialize();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Dein Wochenvorschlag'), findsOneWidget);
      await tester.tap(find.text('Wochenplan übernehmen'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountPage), findsNothing);
      expect(find.text('Deine Woche'), findsOneWidget);
      expect(networkCalls, 0);
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byTooltip('Wochenplan bearbeiten'));
      expect(find.byTooltip('Wochenplan bearbeiten'), findsOneWidget);
      expect(find.text('Dein Wochenvorschlag'), findsNothing);
    },
  );

  testWidgets(
    'Shopping list and copied text use the same confirmed purchase quantity',
    (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      const recipe = Recipe(
        id: 'rice-dinner',
        name: 'Reisgericht',
        minutes: 20,
        servings: 2,
        ingredients: [IngredientAmount('rice', 'Reis', 500, 'g')],
        steps: ['Kochen'],
      );
      final store = MemoryWeekStore();
      store.rows[dateKey(mondayOf(DateTime.now()))] = WeeklyPlan(
        meals: {2: PlannedMeal(recipe, 2)},
      ).toJson();
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'pantry': [
            {'ingredientId': 'rice', 'name': 'Reis', 'amount': '200 g'},
          ],
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningPage(
            recipes: const [recipe],
            isDemo: true,
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      final rice = find.widgetWithText(CheckboxListTile, 'Reis');
      await reveal(tester, rice);
      expect(
        find.descendant(of: rice, matching: find.text('300 g')),
        findsOneWidget,
      );
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Vorrat berücksichtigen',
      );
      await reveal(tester, toggle, delta: -150);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await reveal(tester, rice);
      expect(
        find.descendant(of: rice, matching: find.text('500 g')),
        findsOneWidget,
      );
      await reveal(tester, toggle, delta: -150);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await reveal(tester, rice);
      expect(find.text('500 g benötigt · 200 g vorhanden'), findsOneWidget);
      expect(store.saveCalls, 0);
      await reveal(
        tester,
        find.byTooltip('Einkaufsliste kopieren'),
        delta: -150,
      );
      await tester.tap(find.byTooltip('Einkaufsliste kopieren'));
      await tester.pumpAndSettle();
      expect(copied, contains('[ ] Reis · 300 g'));
      expect(copied, contains('500 g benötigt · 200 g vorhanden'));
    },
  );

  testWidgets(
    'Signing in offers the guest plan without replacing existing account data',
    (tester) async {
      final backend = account.AccountBackend();
      final original = {
        'servings': 1,
        'survey': {'completed': true, 'diet': 'Vegan'},
      };
      backend.documents[account.accountA] = {'revision': 1, 'data': original};
      final client = (await tester.runAsync(
        () async => backend.client(account.accountA),
      ))!;
      await tester.runAsync(() => account.login(client));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      });
      final recipe = DemoRecipeRepository().getAll().first;
      final handoffKey =
          'mise-guest-plan:${Uri.encodeComponent(client.rest.url)}';
      writeSession(
        handoffKey,
        jsonEncode({
          'week': dateKey(mondayOf(DateTime.now())),
          'plan': WeeklyPlan(meals: {2: PlannedMeal(recipe, 4)}).toJson(),
          'preferences': {
            'servings': 4,
            'survey': {'completed': true, 'diet': 'Vegetarisch'},
          },
        }),
      );
      await tester.pumpWidget(account.planning(client));
      await account.settleAccount(tester);
      expect(find.text('Dein lokaler Plan ist noch da'), findsOneWidget);
      expect(jsonDecode(readSession(handoffKey)!)['owner'], account.accountA);
      expect(backend.writes, isEmpty);
      await tester.tap(find.text('Lokalen Plan ansehen'));
      await tester.pumpAndSettle();
      expect(find.text('Deinen Plan bearbeiten'), findsOneWidget);
      expect(backend.documents[account.accountA]!['data'], original);
      expect(backend.writes, isEmpty);
      expect(readSession(handoffKey), isNull);
      expect(
        LocalStore.instance.keys.any(
          (key) =>
              key.startsWith('mise-draft:') && key.contains(account.accountA),
        ),
        isTrue,
      );
    },
  );
}
