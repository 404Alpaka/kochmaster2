import 'dart:convert';

import 'household_live_stub.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/account_data/data/account_data_repository.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_event.dart';
import 'package:kochmaster/features/guest_menus/presentation/menu_events_page.dart';
import 'package:kochmaster/features/meal_planning/data/offline_cache.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/build_shopping_list.dart';
import 'package:kochmaster/features/shopping/domain/shopping_pantry.dart';

import 'planning_page_test.dart' show MemoryWeekStore;
import 'account_household_test.dart'
    show AccountBackend, accountA, householdId, login, settleAccount;
import 'scroll_helpers.dart';

const starter = Recipe(
  id: 'soup',
  name: 'Tomatensuppe',
  minutes: 25,
  servings: 2,
  categories: {'starter', 'soup', 'vegan'},
  verifiedAllergens: {},
  verifiedDiets: {'Vegetarisch', 'Vegan'},
  ingredients: [
    IngredientAmount('tomato', 'Tomaten', 200, 'g'),
    IngredientAmount('oil', 'Öl', 10, 'ml'),
  ],
  steps: ['{{ingredient:tomato%7Cg}} garen und pürieren.'],
);
const mainDish = Recipe(
  id: 'rice',
  name: 'Tomatenreis',
  minutes: 30,
  servings: 2,
  categories: {'main', 'vegan'},
  verifiedAllergens: {},
  verifiedDiets: {'Vegetarisch', 'Vegan'},
  ingredients: [
    IngredientAmount('tomato', 'Tomaten', .3, 'kg'),
    IngredientAmount('rice', 'Reis', 150, 'g'),
  ],
  steps: ['Reis kochen.'],
);
const dessert = Recipe(
  id: 'berries',
  name: 'Beerenquark',
  minutes: 10,
  servings: 2,
  categories: {'dessert', 'vegetarian'},
  verifiedAllergens: {'Milch'},
  verifiedDiets: {'Vegetarisch'},
  ingredients: [
    IngredientAmount('berries', 'Beeren', 100, 'g'),
    IngredientAmount('milk', 'Milch', 100, 'ml'),
  ],
  steps: ['Verrühren.'],
);
const catalog = [starter, mainDish, dessert];
final saturday = DateTime(2026, 12, 5);
List<MenuGuest> guests(int count) => [
  for (var index = 0; index < count; index++)
    MenuGuest(id: 'guest-$index', name: 'Gast $index', confirmed: true),
];
MenuEvent menu({
  bool confirmed = true,
  DateTime? date,
  double portions = 6,
  String id = 'saturday',
}) => MenuEvent(
  id: id,
  title: 'Samstag mit Freunden',
  date: date ?? saturday,
  confirmed: confirmed,
  guests: guests(6),
  courses: [
    MenuCourse(
      type: MenuCourseType.starter,
      recipe: starter,
      portions: portions,
    ),
    MenuCourse(type: MenuCourseType.main, recipe: mainDish, portions: portions),
    MenuCourse(
      type: MenuCourseType.dessert,
      recipe: dessert,
      portions: portions,
    ),
  ],
);
Map<String, double> amounts(List<IngredientAmount> items) => {
  for (final item in items) '${item.ingredientId}|${item.unit}': item.quantity,
};
Widget editor(
  MenuEvent initial, {
  SaveMenu? save,
  String key = 'menu-test:new',
  bool readOnly = false,
}) => MaterialApp(
  theme: AppTheme.light,
  home: MenuEditorPage(
    initial: initial,
    catalog: catalog,
    storageKey: key,
    isNew: true,
    allowRecipe: (_) => true,
    pantry: const [],
    readOnly: readOnly,
    onSave: save ?? (_) async => null,
  ),
);
Widget app({MemoryWeekStore? store}) => MaterialApp(
  theme: AppTheme.light,
  home: PlanningPage(recipes: catalog, isDemo: true, store: store),
);
Future<void> tapVisible(WidgetTester tester, Finder target) async {
  await reveal(tester, target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> openMenus(WidgetTester tester) async {
  await tapVisible(tester, find.byKey(const ValueKey('guest-menus-entry')));
  await tapVisible(tester, find.byKey(const ValueKey('new-menu')));
}

void main() {
  test('Six guests and three courses combine base units exactly once with the regular dinner', () {
    final event = menu();
    final combined = buildShoppingList([
      PlannedMeal(mainDish, 2),
    ], additionalItems: menuShoppingIngredients([event, event], saturday));
    expect(amounts(combined), {
      'tomato|g': 1800,
      'oil|ml': 30,
      'rice|g': 600,
      'berries|g': 300,
      'milk|ml': 300,
    });
    expect(
      menuShoppingIngredients([menu(confirmed: false)], saturday),
      isEmpty,
    );
    expect(
      menuShoppingIngredients([event], saturday.add(const Duration(days: 7))),
      isEmpty,
    );
  });
  test('Different portions and half portions scale ingredients and annotated instructions', () {
    final course = MenuCourse(
      type: MenuCourseType.starter,
      recipe: starter,
      portions: 4.5,
    );
    expect(amounts(course.ingredients), {'tomato|g': 450, 'oil|ml': 22.5});
    expect(course.steps.single, '450 g Tomaten garen und pürieren.');
    expect(starter.ingredients.first.quantity, 200);
  });
  test('The weekly stock comparison subtracts pantry only once and keeps explicit additions', () {
    final demand = buildShoppingList([
      PlannedMeal(mainDish, 2),
    ], additionalItems: menuShoppingIngredients([menu()], saturday));
    final basket = mergeIngredientAmounts([
      ...demand,
      const IngredientAmount('tomato', 'Tomaten', 100, 'g'),
    ]);
    final purchases = shoppingPurchases(
      items: basket,
      recipeDemand: demand,
      pantry: [
        {
          'ingredientId': 'tomato',
          'name': 'Tomaten',
          'amount': '500 g',
          'expires': null,
        },
      ],
      today: saturday,
      useStock: true,
    );
    final tomato = purchases.singleWhere(
      (p) => p.item.ingredientId == 'tomato',
    );
    expect(tomato.item.quantity, 1900);
    expect(tomato.stockQuantity, 500);
    expect(tomato.quantity, 1400);
    final expired = shoppingPurchases(
      items: basket,
      recipeDemand: demand,
      pantry: [
        {
          'ingredientId': 'tomato',
          'name': 'Tomaten',
          'amount': '500 g',
          'expires': '2026-12-04',
        },
      ],
      today: saturday,
      useStock: true,
    );
    expect(
      expired.singleWhere((p) => p.item.ingredientId == 'tomato').quantity,
      1900,
    );
  });
  test('Recipe snapshots preserve all courses, time, guests and portions across restart', () {
    final original = menu();
    final restored = MenuEvent.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
    );
    expect(restored.toJson(), original.toJson());
    expect(restored.timeLabel, '19:00');
    expect(restored.date.weekday, DateTime.saturday);
    expect(restored.guests.length, 6);
  });
  test('Unknown guest rules, exclusions, incompatible diets and host rules prevent confirmation', () {
    MenuEvent withGuests(List<MenuGuest> people) => MenuEvent(
      id: 'rules',
      title: 'Besuch',
      date: saturday,
      guests: people,
      courses: menu().courses,
    );
    expect(
      withGuests([const MenuGuest(id: 'x', name: 'Gast')])
          .validation(forConfirmation: true),
      contains('bestätige'),
    );
    expect(
      withGuests([
        const MenuGuest(
          id: 'x',
          name: 'Gast',
          confirmed: true,
          exclusions: {'Milch'},
        ),
      ]).validation(forConfirmation: true),
      contains('Nachspeise'),
    );
    expect(
      withGuests([
        const MenuGuest(id: 'x', name: 'Gast', confirmed: true, diet: 'Vegan'),
      ]).validation(forConfirmation: true),
      contains('Nachspeise'),
    );
    expect(
      withGuests([
        const MenuGuest(
          id: 'x',
          name: 'Gast',
          confirmed: true,
          exclusions: {'Sellerie'},
        ),
      ]).validation(forConfirmation: true),
      isNotNull,
    );
    expect(
      menu().validation(
        forConfirmation: true,
        allowed: (r) => r.id != mainDish.id,
      ),
      contains('Hauptspeise'),
    );
    expect(
      withGuests([const MenuGuest(id: 'x', name: 'Gast')]).validation(),
      isNull,
    );
  });
  test('A menu can contain one optional course but rejects invalid portions and duplicate courses', () {
    MenuEvent event(List<MenuCourse> courses) => MenuEvent(
      id: 'x',
      title: 'Besuch',
      date: saturday,
      guests: guests(2),
      courses: courses,
    );
    expect(
      event([
        const MenuCourse(
          type: MenuCourseType.main,
          recipe: mainDish,
          portions: 2,
        ),
      ]).validation(forConfirmation: true),
      isNull,
    );
    expect(event([]).validation(forConfirmation: true), isNotNull);
    expect(
      event([
        const MenuCourse(
          type: MenuCourseType.main,
          recipe: mainDish,
          portions: double.nan,
        ),
      ]).validation(),
      isNotNull,
    );
    expect(
      event([menu().courses.first, menu().courses.first]).validation(),
      isNotNull,
    );
    final invalid = menu().toJson()..['date'] = '2026-02-31';
    expect(() => MenuEvent.fromJson(invalid), throwsFormatException);
  });
  test('Menu changes invalidate only changed ingredient quantities, including removal and a different week', () {
    expect(
      changedMenuIngredients([menu()], [menu(portions: 8)], saturday),
      contains(('rice', 'g')),
    );
    expect(changedMenuIngredients([menu()], [menu()], saturday), isEmpty);
    expect(
      changedMenuIngredients([menu()], [], saturday),
      contains(('tomato', 'g')),
    );
    final future = saturday.add(const Duration(days: 7));
    expect(
      changedMenuIngredients([menu()], [menu(date: future)], saturday),
      isNotEmpty,
    );
    expect(
      changedMenuIngredients([menu()], [menu(date: future)], future),
      isNotEmpty,
    );
  });
  test('Persisted shopping checks retain the associated menu requirement and reject stale checks', () {
    final original = WeeklyPlan(
      checked: {('rice', 'g'), ('soap', 'Stück')},
      checkedMenuAmounts: {('rice', 'g'): 450},
    );
    final loaded = WeeklyPlan.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
      [],
    );
    expect(loaded.checksForMenuAmounts({('rice', 'g'): 450}), original.checked);
    expect(loaded.checksForMenuAmounts({('rice', 'g'): 900}), {
      ('soap', 'Stück'),
    });
    expect(loaded.checksForMenuAmounts({}), {('soap', 'Stück')});
    final legacy = WeeklyPlan(checked: {('rice', 'g'), ('soap', 'Stück')});
    expect(legacy.checksForMenuAmounts({('rice', 'g'): 450}), {
      ('soap', 'Stück'),
    });
  });
  test('Offline shopping reconciliation retains the menu quantities with safe checked changes', () async {
    final cache = OfflineCache(project: 'demo', user: 'guest');
    final base = WeeklyPlan();
    final extras = menuShoppingIngredients([menu()], saturday);
    await cache.saveWeek(mondayOf(saturday), 'private', base, extras: extras);
    await cache.saveWeek(
      mondayOf(saturday),
      'private',
      WeeklyPlan(
        checked: {('rice', 'g')},
        checkedMenuAmounts: {('rice', 'g'): 450},
      ),
      pending: true,
      extras: extras,
    );
    final (merged, ignored) = cache
        .readWeek(mondayOf(saturday), 'private')!
        .reconcile(base, extras, currentMenuAmounts: {('rice', 'g'): 450});
    expect(ignored, 0);
    expect(merged.checked, {('rice', 'g')});
    expect(merged.checkedMenuAmounts[('rice', 'g')], 450);
    final (changed, _) = cache
        .readWeek(mondayOf(saturday), 'private')!
        .reconcile(
          base,
          menuShoppingIngredients([menu(portions: 8)], saturday),
          currentMenuAmounts: {('rice', 'g'): 600},
        );
    expect(changed.checked, isEmpty);
  });
  test('Menus remain private when household data is selected or saved', () {
    final personal = {
      'menuEvents': [menu().toJson()],
      'pantry': [],
    };
    expect(sharedAccountData(personal), isNot(contains('menuEvents')));
    expect(
      privateAccountData(
        personal,
        personal,
        householdActive: true,
      )['menuEvents'],
      personal['menuEvents'],
    );
  });

  testWidgets(
    'A new user creates a six-person three-course menu, confirms it and opens the combined shopping list',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await openMenus(tester);
      await tester.enterText(
        find.byKey(const ValueKey('menu-title')),
        'Samstag mit Freunden',
      );
      for (var index = 0; index < 4; index++) {
        await tapVisible(
          tester,
          find.byKey(const ValueKey('menu-adults-more')),
        );
      }
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-confirm-guests')),
      );
      for (final (type, recipe) in [
        (MenuCourseType.starter, starter),
        (MenuCourseType.main, mainDish),
        (MenuCourseType.dessert, dessert),
      ]) {
        await tapVisible(
          tester,
          find.byKey(ValueKey('menu-choose-${type.name}')),
        );
        await tester.tap(find.text(recipe.name));
        await tester.pumpAndSettle();
      }
      await tapVisible(tester, find.byKey(const ValueKey('menu-confirm')));
      expect(find.text('Bestätigt · Zutaten im Wocheneinkauf'), findsOneWidget);
      final stored = jsonDecode(
        readSession('mise-preferences-guest')!,
      ) as Map<String, dynamic>;
      final saved = MenuEvent.fromJson(
        Map<String, dynamic>.from((stored['menuEvents'] as List).single as Map),
      );
      expect(saved.guests.length, 6);
      expect(saved.confirmed, isTrue);
      expect(saved.courses.map((c) => c.portions), [6, 6, 6]);
      expect(
        LocalStore.instance.read('mise-menu-draft:demo:guest:new'),
        isNull,
      );
      await tapVisible(tester, find.text('Zum Wocheneinkauf'));
      expect(find.text('Dein Einkauf'), findsOneWidget);
      expect(find.textContaining('Tomaten'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Unconfirmed guests block menu confirmation while a draft can be stored',
    (tester) async {
      MenuEvent? saved;
      final initial = MenuEvent(
        id: 'test',
        title: 'Besuch',
        date: saturday,
        guests: [const MenuGuest(id: 'host', name: 'Du')],
        courses: [menu().courses.first],
      );
      await tester.pumpWidget(
        editor(
          initial,
          save: (e) async {
            saved = e;
            return 'Test bleibt im Editor';
          },
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('menu-confirm')));
      expect(
        find.text('Bitte bestätige die Ernährungswünsche für alle Gäste.'),
        findsOneWidget,
      );
      expect(saved, isNull);
      await tapVisible(tester, find.byKey(const ValueKey('menu-save-draft')));
      expect(saved!.confirmed, isFalse);
      expect(find.text('Test bleibt im Editor'), findsOneWidget);
    },
  );
  testWidgets(
    'Closing the editor preserves a local draft without changing a saved menu',
    (tester) async {
      final stored = menu(confirmed: false);
      await tester.pumpWidget(editor(stored));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('menu-title')),
        'Mein geänderter Anlass',
      );
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      expect(stored.title, 'Samstag mit Freunden');
      await tester.pumpWidget(editor(stored));
      await tester.pumpAndSettle();
      expect(
        find.text('Dein lokaler Entwurf wurde wiederhergestellt.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('menu-title')))
            .controller!
            .text,
        'Mein geänderter Anlass',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(editor(stored, key: 'menu-test:other-user'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('menu-title')))
            .controller!
            .text,
        stored.title,
      );
    },
  );
  testWidgets(
    'Menu portions can be changed independently for a child and failed saving keeps the editor',
    (tester) async {
      await tester.pumpWidget(
        editor(
          menu(confirmed: false),
          save: (_) async => 'Verbindung unterbrochen',
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-children-more')),
      );
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-portions-dessert')),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Portionen'),
        '4,5',
      );
      await tester.tap(find.text('Übernehmen'));
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-confirm-guests')),
      );
      await tapVisible(tester, find.byKey(const ValueKey('menu-confirm')));
      expect(find.text('Verbindung unterbrochen'), findsOneWidget);
      final raw = jsonDecode(
        LocalStore.instance.read('menu-test:new')!,
      ) as Map<String, dynamic>;
      final draft = MenuEvent.fromJson(
        Map<String, dynamic>.from(raw['event'] as Map),
      );
      expect(draft.children, 1);
      expect(
        draft.courses
            .singleWhere((c) => c.type == MenuCourseType.dessert)
            .portions,
        4.5,
      );
      expect(
        draft.courses
            .singleWhere((c) => c.type == MenuCourseType.main)
            .portions,
        7,
      );
    },
  );
  testWidgets(
    'Recipe category fallback never bypasses fixed dietary eligibility',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MenuRecipePickerPage(
            type: MenuCourseType.dessert,
            catalog: catalog,
            allowed: (r) => r.verifiedDiets?.contains('Vegan') ?? false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(dessert.name), findsNothing);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(find.text(mainDish.name), findsOneWidget);
      expect(find.text(dessert.name), findsNothing);
    },
  );
  testWidgets(
    'Confirmed menus survive application restart and appear in the week without duplicating a dinner',
    (tester) async {
      final current = menu(date: DateTime.now());
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'menuEvents': [current.toJson()],
        }),
      );
      await LocalStore.instance.flush();
      final store = MemoryWeekStore();
      await tester.pumpWidget(app(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text(current.title));
      expect(find.text(current.title), findsOneWidget);
      expect(store.rows, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tomaten'), findsWidgets);
      expect(store.rows, isEmpty);
    },
  );
  testWidgets(
    'A household viewer switches to private menus and saves only personal cloud data',
    (tester) async {
      final backend = AccountBackend()..role = 'viewer';
      backend.documents[accountA] = {
        'revision': 1,
        'data': {'activeHouseholdId': householdId},
      };
      final client = (await tester.runAsync(
        () async => backend.client(accountA),
      ))!;
      await tester.runAsync(() => login(client));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningPage(
            recipes: catalog,
            isDemo: false,
            client: client,
            user: client.auth.currentUser,
            liveSource: PassiveHouseholdLiveSource(),
            store: SupabaseWeeklyPlanRepository(client, accountA),
          ),
        ),
      );
      await settleAccount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('guest-menus-entry')));
      await tester.tap(find.text('Zum privaten Bereich'));
      await settleAccount(tester);
      await tapVisible(tester, find.byKey(const ValueKey('new-menu')));
      await tester.enterText(
        find.byKey(const ValueKey('menu-title')),
        'Privates Cloudmenü',
      );
      await tapVisible(tester, find.byKey(const ValueKey('menu-save-draft')));
      await settleAccount(tester);
      final data = backend.documents[accountA]!['data'] as Map;
      expect(data['activeHouseholdId'], isNull);
      expect(
        (data['menuEvents'] as List).single['title'],
        'Privates Cloudmenü',
      );
      expect(
        backend.writes.where(
          (w) => w['kind'] == 'shared' || w['kind'] == 'week',
        ),
        isEmpty,
      );
      expect(backend.shared, isNot(contains('menuEvents')));
    },
  );
  testWidgets(
    'A cloud revision conflict preserves the editor and never replaces the saved menus',
    (tester) async {
      final backend = AccountBackend();
      backend.documents[accountA] = {
        'revision': 1,
        'data': {
          'menuEvents': [menu(confirmed: false).toJson()],
        },
      };
      final client = (await tester.runAsync(
        () async => backend.client(accountA),
      ))!;
      await tester.runAsync(() => login(client));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlanningPage(
            recipes: catalog,
            isDemo: false,
            client: client,
            user: client.auth.currentUser,
            liveSource: PassiveHouseholdLiveSource(),
            store: SupabaseWeeklyPlanRepository(client, accountA),
          ),
        ),
      );
      await settleAccount(tester);
      await openMenus(tester);
      await tester.enterText(
        find.byKey(const ValueKey('menu-title')),
        'Nicht überschreiben',
      );
      backend.documents[accountA]!['revision'] = 2;
      await tapVisible(tester, find.byKey(const ValueKey('menu-save-draft')));
      await settleAccount(tester);
      expect(find.byType(MenuEditorPage), findsOneWidget);
      expect(find.textContaining('anderen Gerät geändert'), findsOneWidget);
      expect(
        (backend.documents[accountA]!['data']['menuEvents'] as List)
            .single['title'],
        menu().title,
      );
      expect(backend.writes, isEmpty);
      expect(
        LocalStore.instance.keys.where((k) => k.startsWith('mise-menu-draft:')),
        isNotEmpty,
      );
    },
  );
  testWidgets(
    'Removing a confirmed menu keeps the dinner and clears stale checks after restart',
    (tester) async {
      final current = menu(date: DateTime.now());
      writeSession(
        'mise-preferences-guest',
        jsonEncode({
          'menuEvents': [current.toJson()],
        }),
      );
      await LocalStore.instance.flush();
      final store = MemoryWeekStore();
      store.rows[dateKey(mondayOf(current.date))] = WeeklyPlan(
        meals: {0: PlannedMeal(mainDish, 2)},
        checked: {('rice', 'g')},
        checkedMenuAmounts: {('rice', 'g'): 450},
      ).toJson();
      await tester.pumpWidget(app(store: store));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('guest-menus-entry')));
      await tapVisible(
        tester,
        find.byTooltip('Menü ${current.title} entfernen'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Menü entfernen'));
      await tester.pumpAndSettle();
      expect(
        (jsonDecode(readSession('mise-preferences-guest')!)
            as Map)['menuEvents'],
        isEmpty,
      );
      expect(
        (store.rows.values.single['meals'] as List).single['recipe_id'],
        mainDish.id,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einkauf'));
      await tester.pumpAndSettle();
      final row = find.ancestor(
        of: find.text('Reis'),
        matching: find.byType(CheckboxListTile),
      );
      await reveal(tester, row);
      expect(tester.widget<CheckboxListTile>(row).value, isFalse);
      expect(find.textContaining('Beeren'), findsNothing);
    },
  );
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets(
      'Menu editor remains usable at $width pixels, including readonly viewing',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(editor(menu(), readOnly: true));
        await tester.pumpAndSettle();
        await reveal(tester, find.text('4. Einkauf prüfen'));
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('menu-confirm')), findsNothing);
      },
    );
  }
}
