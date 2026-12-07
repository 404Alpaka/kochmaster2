import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/pantry_reminders.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/households/data/household_wishes_repository.dart';
import 'package:kochmaster/features/households/presentation/household_wishes_page.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/recipe_link_importer.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/everyday_shopping.dart';
import 'package:kochmaster/features/shopping/domain/shopping_pantry.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

const riceRecipe = Recipe(
  id: 'rice-dinner',
  name: 'Reisgericht',
  minutes: 20,
  servings: 2,
  ingredients: [IngredientAmount('rice', 'Reis', 300, 'g')],
  steps: ['Reis kochen.'],
);

class TestImporter implements RecipeLinkImporter {
  @override
  Future<String> load(String url) async =>
      'Zitronenreis\nPortionen: 2\nZeit: 20\nZutaten:\n150 g Reis\nZubereitung:\nReis kochen.';
}

class TestWishes implements HouseholdWishesRepository {
  bool selected = false;
  @override
  String get userId => 'viewer';
  @override
  Future<List<HouseholdRecipeWish>> load() async => [
    HouseholdRecipeWish(riceRecipe.id, 'author', selected ? 2 : 1, selected),
  ];
  @override
  Future<void> vote(String id, bool value) async {
    selected = value;
  }

  @override
  Future<void> suggest(String id) async {}
  @override
  Future<void> remove(String id) async {}
}

Widget planning({MemoryWeekStore? store, RecipeLinkImporter? importer}) =>
    MaterialApp(
      theme: AppTheme.light,
      home: PlanningPage(
        recipes: const [riceRecipe],
        isDemo: true,
        store: store,
        recipeLinkImporter: importer,
      ),
    );

void main() {
  test('Pack rounding never invents contents or adds another exact pack', () {
    expect(packagedShoppingQuantity(300, 500), 500);
    expect(packagedShoppingQuantity(600, 500), 1000);
    expect(packagedShoppingQuantity(0.1 + 0.2, 0.3), closeTo(0.3, 1e-8));
    expect(packagedShoppingQuantity(300, null), 300);
    expect(packagedShoppingQuantity(0, 500), 0);
    expect(untransferredQuantity(1000, 500), 500);
    expect(untransferredQuantity(300, 500), 0);
    expect(
      pendingShoppingTransfer(
        requirement: 900,
        purchase: 500,
        recordedRequirement: 300,
        recordedPurchase: 500,
        useStock: true,
      ),
      500,
    );
    expect(
      pendingShoppingTransfer(
        requirement: 900,
        purchase: 1000,
        recordedRequirement: 300,
        recordedPurchase: 500,
        useStock: false,
      ),
      500,
    );
    expect(
      pendingShoppingTransfer(
        requirement: 300,
        purchase: 500,
        recordedRequirement: 300,
        recordedPurchase: 500,
        useStock: true,
      ),
      0,
    );
  });
  test('Recurring amounts normalize, merge and skip only the chosen week', () {
    final rows = [
      RecurringShoppingItem(
        id: 'rice',
        item: const IngredientAmount('rice', 'Reis', 0.5, 'kg'),
        skippedWeeks: {'2026-11-30'},
      ),
      const RecurringShoppingItem(
        id: 'paused',
        item: IngredientAmount('milk', 'Milch', 1, 'l'),
        enabled: false,
      ),
    ];
    expect(recurringAmounts(rows, '2026-11-30'), isEmpty);
    expect(recurringAmounts(rows, '2026-12-07').single.quantity, 500);
    expect(recurringAmounts(rows, '2026-12-07').single.unit, 'g');
  });
  test(
    'Purchase lots preserve expiry, location and unrelated existing stock',
    () {
      final stock = addPurchasedShoppingAmountsToPantry(
        [
          {
            'ingredientId': 'rice',
            'name': 'Reis',
            'amount': '200 g',
            'location': 'Trocken',
            'expires': '2027-01-01',
          },
        ],
        [
          const PurchasedShoppingAmount(
            item: IngredientAmount('rice', 'Reis', 500, 'g'),
            quantity: 500,
            location: 'Trocken',
            expires: '2027-03-01',
          ),
        ],
      );
      expect(stock.length, 2);
      expect(stock.first['amount'], '200 g');
      expect(stock.last['amount'], '500 g');
      expect(stock.last['expires'], '2027-03-01');
    },
  );
  test(
    'Expiry reminders group daily, exclude unknown dates and stop after expiry',
    () {
      final schedule = pantryReminderSchedule([
        {'name': 'Brokkoli', 'expires': '2026-12-04'},
        {'name': 'Milch', 'expires': '2026-12-04'},
        {'name': 'Unbekannt'},
        {'name': 'Schon vorbei', 'expires': '2026-12-01'},
      ], DateTime(2026, 12, 2, 8));
      expect(schedule.length, 3);
      expect(schedule.first.date, DateTime(2026, 12, 2, 9));
      expect(schedule.first.body, contains('Brokkoli, Milch'));
      expect(schedule.first.body, isNot(contains('Schon vorbei')));
      expect(schedule.map((n) => n.id).toSet().length, schedule.length);
    },
  );
  testWidgets(
    'Recurring groceries persist once, retain week-specific skips and appear next week',
    (tester) async {
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'recurringShoppingItems': [
            const RecurringShoppingItem(
              id: 'bananas',
              item: IngredientAmount('manual:bananen', 'Bananen', 6, 'Stück'),
            ).toJson(),
          ],
        }),
      );
      await tester.pumpWidget(planning());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      expect(find.text('6 Stück'), findsOneWidget);
      await reveal(tester, find.text('Wiederkehrende Einkäufe'));
      await tester.tap(find.text('Wiederkehrende Einkäufe'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckboxListTile, 'Diese Woche auslassen'),
      );
      await tester.tap(find.text('Änderungen übernehmen'));
      await tester.pumpAndSettle();
      expect(find.text('6 Stück'), findsNothing);
      await reveal(tester, find.byTooltip('Nächste Woche'));
      await tester.tap(find.byTooltip('Nächste Woche'));
      await tester.pumpAndSettle();
      expect(find.text('6 Stück'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      await tester.pumpWidget(planning());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      expect(find.text('6 Stück'), findsNothing);
    },
  );
  testWidgets(
    'Completing shopping transfers the confirmed whole pack only once across restart',
    (tester) async {
      final semantics = tester.ensureSemantics();
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'shoppingPackageSizes': {'rice|g': 500},
        }),
      );
      final store = MemoryWeekStore();
      store.rows[dateKey(mondayOf(DateTime.now()))] = WeeklyPlan(
        meals: {0: PlannedMeal(riceRecipe, 2)},
      ).toJson();
      await tester.pumpWidget(planning(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      expect(find.text('1 × 500 g'), findsOneWidget);
      try {
        expect(
          tester.getSemantics(find.byTooltip('Packungsgröße für Reis')).id,
          isNot(
            tester
                .getSemantics(find.widgetWithText(CheckboxListTile, 'Reis'))
                .id,
          ),
        );
      } finally {
        semantics.dispose();
      }
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Reis'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Einkauf abschließen'));
      await tester.tap(find.text('Einkauf abschließen'));
      await tester.pumpAndSettle();
      expect(find.text('Was hast du tatsächlich gekauft?'), findsOneWidget);
      expect(find.text('500'), findsOneWidget);
      await reveal(tester, find.text('In den Vorrat übernehmen'));
      await tester.tap(find.text('In den Vorrat übernehmen'));
      await tester.pumpAndSettle();
      var data = jsonDecode(readSession('mise-preferences-guest')!) as Map;
      expect((data['pantry'] as List).single['amount'], '500 g');
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      await tester.pumpWidget(planning(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      expect(find.text('Einkauf abschließen'), findsNothing);
      data = jsonDecode(readSession('mise-preferences-guest')!) as Map;
      expect((data['pantry'] as List).single['amount'], '500 g');
    },
  );
  testWidgets(
    'A household viewer can cast a personal vote but cannot plan or delete another wish',
    (tester) async {
      final repo = TestWishes();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: HouseholdWishesPage(
            repository: repo,
            recipes: const [riceRecipe],
            week: '2026-11-30',
            canPlan: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Einplanen'), findsNothing);
      expect(find.byTooltip('Wunsch entfernen'), findsNothing);
      await tester.tap(find.byTooltip('Dafür stimmen'));
      await tester.pumpAndSettle();
      expect(find.text('2 Stimmen'), findsOneWidget);
      await tester.tap(find.byTooltip('Stimme zurücknehmen'));
      await tester.pumpAndSettle();
      expect(find.text('1 Stimme'), findsOneWidget);
    },
  );
  testWidgets(
    'A recipe link loads into the editable import preview without saving automatically',
    (tester) async {
      await tester.pumpWidget(planning(importer: TestImporter()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rezepte'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rezept hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Von einer Webseite importieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rezept-Link'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Rezept-Link / Quelle (optional)'),
        'https://www.chefkoch.de/rezepte/test',
      );
      await reveal(tester, find.text('Rezept vom Link laden'));
      await tester.tap(find.text('Rezept vom Link laden'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Importvorschau öffnen'));
      await tester.tap(find.text('Importvorschau öffnen'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Importvorschau · noch nicht gespeichert. Prüfe alle Angaben.',
        ),
        findsOneWidget,
      );
      expect(find.text('Zitronenreis'), findsOneWidget);
      expect(readSession('mise-preferences-guest'), isNull);
    },
  );
}
