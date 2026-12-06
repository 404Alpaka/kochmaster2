import 'dart:convert';

import 'household_live_stub.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase/supabase.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/auth/data/session_storage.dart';
import 'package:kochmaster/features/guest_menus/data/household_menu_repository.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_event.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_leftovers.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_preparation_task.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_reuse.dart';
import 'package:kochmaster/features/guest_menus/domain/menu_schedule.dart';
import 'package:kochmaster/features/guest_menus/presentation/menu_cost_page.dart';
import 'package:kochmaster/features/guest_menus/presentation/menu_events_page.dart';
import 'package:kochmaster/features/guest_menus/presentation/menu_leftovers_page.dart';
import 'package:kochmaster/features/guest_menus/presentation/menu_tasks_page.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/domain/recipe.dart';
import 'package:kochmaster/features/shopping/domain/build_shopping_list.dart';

import 'guest_menus_test.dart'
    show menu, guests, mainDish, catalog, amounts, tapVisible, app;
import 'menu_schedule_test.dart' show scheduled;
import 'account_household_test.dart'
    show AccountBackend, accountA, householdId, login, settleAccount;
import 'scroll_helpers.dart';

const beef = Recipe(
  id: 'beef',
  name: 'Rinderragout',
  minutes: 45,
  servings: 2,
  categories: {'main', 'meat'},
  verifiedAllergens: {},
  verifiedDiets: {},
  ingredients: [IngredientAmount('beef', 'Rindfleisch', 500, 'g')],
  steps: ['Garen.'],
);
MenuEvent currentMenu() => menu(date: DateTime.now());
MenuEvent variantMenu() => MenuEvent(
  id: 'variants',
  title: 'Mit Alternative',
  date: DateTime.now(),
  guests: guests(6),
  confirmed: true,
  courses: [
    MenuCourse(
      type: MenuCourseType.main,
      recipe: beef,
      portions: 5,
      guestIds: {'guest-0', 'guest-1', 'guest-2', 'guest-3', 'guest-4'},
    ),
    MenuCourse(
      type: MenuCourseType.main,
      variantId: 'veg',
      recipe: mainDish,
      portions: 1,
      guestIds: {'guest-5'},
    ),
  ],
);

class MemoryMenus implements HouseholdMenuRepository {
  final rows = <String, List<MenuEvent>>{};
  final saved = <MenuEvent>[];
  bool conflict = false;
  @override
  Future<List<MenuEvent>> load(String household) async => [
    ...rows[household] ?? [],
  ];
  @override
  Future<void> save(String household, MenuEvent event) async {
    if (conflict) {
      throw const PostgrestException(message: 'changed', code: '40001');
    }
    rows.putIfAbsent(household, () => [])
      ..removeWhere((e) => e.id == event.id)
      ..add(event);
    saved.add(event);
  }

  @override
  Future<void> remove(String household, String id) async {
    rows[household]?.removeWhere((e) => e.id == id);
  }
}

Map<String, dynamic> prefs() =>
    jsonDecode(readSession('mise-preferences-guest')!) as Map<String, dynamic>;
Future<void> seed(MenuEvent event) async {
  writeSession(
    'mise-preferences-guest',
    jsonEncode({
      'menuEvents': [event.toJson()],
    }),
  );
  await LocalStore.instance.flush();
}

Future<void> overview(WidgetTester tester) async =>
    tapVisible(tester, find.byKey(const ValueKey('guest-menus-entry')));
Widget editor(MenuEvent event, Future<String?> Function(MenuEvent) save) =>
    MaterialApp(
      theme: AppTheme.light,
      home: MenuEditorPage(
        initial: event,
        catalog: const [beef, ...catalog],
        storageKey: 'extension-editor',
        allowRecipe: (_) => true,
        pantry: const [],
        onSave: save,
      ),
    );

void main() {
  test('Copies and templates get independent IDs, unconfirmed guests, no names or assignments', () {
    final original = currentMenu().withSchedule(
      tasks: [
        const MenuPreparationTask(
          id: 'task',
          label: 'Tisch decken',
          assigneeId: 'someone',
          done: true,
        ),
      ],
    );
    final template = MenuTemplate.fromMenu(
      original,
      'template',
      'Lieblingsmenü',
    );
    expect(template.prototype.confirmed, isFalse);
    expect(
      template.prototype.guests.every(
        (g) => !g.confirmed && g.exclusions.isEmpty,
      ),
      isTrue,
    );
    expect(template.prototype.tasks.single.assigneeId, isNull);
    expect(template.prototype.tasks.single.done, isFalse);
    final copy = copyMenu(
      template.prototype,
      id: 'new',
      date: DateTime(2026, 12, 12),
      title: 'Noch einmal',
    );
    expect(copy.id, isNot(original.id));
    expect(copy.guests.first.id, 'host');
    expect(menuShoppingIngredients([copy], copy.date), isEmpty);
    expect(original.confirmed, isTrue);
    expect(
      MenuTemplate.fromJson(
        jsonDecode(jsonEncode(template.toJson())) as Map<String, dynamic>,
      ).toJson(),
      template.toJson(),
    );
  });
  test('Five standard portions and one alternative sum once and survive serialization', () {
    final event = variantMenu();
    expect(event.validation(forConfirmation: true), isNull);
    expect(amounts(event.ingredients), {
      'beef|g': 1250,
      'tomato|g': 150,
      'rice|g': 75,
    });
    final copy = MenuEvent.fromJson(
      jsonDecode(jsonEncode(event.toJson())) as Map<String, dynamic>,
    );
    expect(amounts(copy.ingredients), amounts(event.ingredients));
    expect(copy.courses.last.guestIds, {'guest-5'});
    expect(
      copyMenu(
        event,
        id: 'copy',
        date: event.date,
        title: 'Kopie',
      ).validation(),
      isNull,
    );
  });
  test('A guest belongs to one variant per chosen course and rules apply only to their own dish', () {
    final base = variantMenu();
    final vegan = MenuEvent(
      id: base.id,
      title: base.title,
      date: base.date,
      confirmed: true,
      guests: [
        ...base.guests.take(5),
        const MenuGuest(
          id: 'guest-5',
          name: 'Vera',
          diet: 'Vegan',
          confirmed: true,
        ),
      ],
      courses: base.courses,
    );
    expect(vegan.validation(forConfirmation: true), isNull);
    final overlap = base.withSchedule(
      courses: [
        base.courses.first,
        base.courses.last.copyWith(guestIds: {'guest-0'}),
      ],
    );
    expect(overlap.validation(forConfirmation: true), isNotNull);
    final missing = base.withSchedule(courses: [base.courses.first]);
    expect(missing.validation(forConfirmation: true), contains('fehlt'));
    expect(
      base
          .withSchedule(
            courses: [
              base.courses.first.copyWith(guestIds: {'unknown'}),
            ],
          )
          .validation(),
      isNotNull,
    );
    expect(
      vegan
          .withSchedule(
            courses: [
              base.courses.first,
              base.courses.last.copyWith(recipe: beef),
            ],
          )
          .validation(forConfirmation: true),
      isNotNull,
    );
  });
  test('Alternative timers have distinct keys; changing prices or tasks keeps the cooking signature', () {
    final source = scheduled();
    final priced = source.withSchedule(
      courses: [source.courses.first.copyWith(costPerPortion: 2)],
      tasks: [const MenuPreparationTask(id: 'x', label: 'Tisch')],
    );
    expect(MenuSchedule(priced).signature, MenuSchedule(source).signature);
    final course = source.courses.first;
    final alternatives = source.withSchedule(
      courses: [
        course.copyWith(guestIds: {'guest-0', 'guest-1', 'guest-2'}),
        MenuCourse(
          type: course.type,
          variantId: 'alt',
          recipe: course.recipe,
          portions: course.portions,
          guestIds: {'guest-3', 'guest-4', 'guest-5'},
          timing: course.timing,
        ),
      ],
    );
    final tasks = MenuSchedule(alternatives).tasks;
    expect(tasks.map((t) => t.key).toSet().length, tasks.length);
  });
  test('Costs keep unknown prices distinct from zero and average all guests including children', () {
    final event = menu().withSchedule(
      courses: [
        menu().courses[0].copyWith(costPerPortion: 2),
        menu().courses[1].copyWith(costPerPortion: 3),
        menu().courses[2],
      ],
    );
    expect(event.knownCost, 30);
    expect(event.totalCost, isNull);
    expect(event.costPerGuest, isNull);
    final complete = event.withSchedule(
      courses: [
        ...event.courses.take(2),
        event.courses.last.copyWith(costPerPortion: 0),
      ],
    );
    expect(complete.totalCost, 30);
    expect(complete.costPerGuest, 5);
    expect(
      complete
          .withSchedule(
            courses: [
              complete.courses.first.copyWith(costPerPortion: double.nan),
            ],
          )
          .validation(),
      isNotNull,
    );
  });
  test('Fractional menu leftovers split into later portions with exact ingredient quantities', () {
    final event = currentMenu();
    final batch = MenuLeftoverBatch(
      id: 'batch',
      courseKey: 'main',
      originalPortions: 1.5,
      storagePortions: 2,
      cookedOn: DateTime.now(),
      location: 'Gefrierfach',
    );
    expect(batch.validation(event, {}, DateTime.now()), isNull);
    final stored = batch.preparedMeal(event);
    final recipe = recipeFromSnapshot(
      Map<String, dynamic>.from(stored['recipe'] as Map),
    );
    expect(stored['portions'], 2);
    expect(recipe.servings, 2);
    expect(
      amounts(buildShoppingList([], additionalItems: recipe.ingredients)),
      {'tomato|g': closeTo(225, 1e-8), 'rice|g': 112.5},
    );
    expect(stored['sourceMenuId'], event.id);
    expect(
      batch.validation(event, {batch.ledgerKey(event): 1.5}, DateTime.now()),
      isNull,
    );
  });
  test('Leftover ledger rejects repeated excess and prepared IDs differ between variants', () {
    final event = variantMenu();
    final a = MenuLeftoverBatch(
      id: 'same',
      courseKey: 'main',
      originalPortions: 4,
      storagePortions: 4,
      cookedOn: DateTime.now(),
      location: 'Kühlschrank',
    );
    final b = MenuLeftoverBatch(
      id: 'second',
      courseKey: 'main',
      originalPortions: 2,
      storagePortions: 2,
      cookedOn: DateTime.now(),
      location: 'Kühlschrank',
    );
    expect(
      b.validation(event, {a.ledgerKey(event): 4}, DateTime.now()),
      contains('übersteigen'),
    );
    final alt = MenuLeftoverBatch(
      id: 'same',
      courseKey: 'veg',
      originalPortions: 1,
      storagePortions: 1,
      cookedOn: DateTime.now(),
      location: 'Kühlschrank',
    );
    expect(a.preparedMeal(event)['id'], isNot(alt.preparedMeal(event)['id']));
    expect(
      MenuLeftoverBatch(
        id: 'future',
        courseKey: 'main',
        originalPortions: 1,
        storagePortions: 1,
        cookedOn: DateTime.now().add(const Duration(days: 2)),
        location: 'Kühlschrank',
      ).validation(event, {}, DateTime.now()),
      isNotNull,
    );
  });
  testWidgets(
    'A saved menu template survives restart and creates a separate draft without duplicate demand',
    (tester) async {
      final original = currentMenu();
      await seed(original);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await overview(tester);
      await tapVisible(tester, find.text('Als Vorlage speichern'));
      await tester.tap(find.widgetWithText(FilledButton, 'Vorlage speichern'));
      await tester.pumpAndSettle();
      expect((prefs()['menuTemplates'] as List).length, 1);
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await overview(tester);
      await tapVisible(tester, find.widgetWithText(ListTile, original.title));
      await tapVisible(tester, find.byKey(const ValueKey('menu-save-draft')));
      final events = (prefs()['menuEvents'] as List)
          .map((e) => MenuEvent.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      expect(events.length, 2);
      expect(events.where((e) => e.confirmed).length, 1);
      expect(
        amounts(menuShoppingIngredients(events, original.date)),
        amounts(original.ingredients),
      );
    },
  );
  testWidgets(
    'Guest alternative UI makes five normal portions and one vegan portion',
    (tester) async {
      final people = [
        ...guests(5),
        const MenuGuest(
          id: 'guest-5',
          name: 'Vera',
          diet: 'Vegan',
          confirmed: true,
        ),
      ];
      final initial = MenuEvent(
        id: 'alt',
        title: 'Besuch',
        date: DateTime.now(),
        guests: people,
        courses: [
          const MenuCourse(
            type: MenuCourseType.main,
            recipe: beef,
            portions: 6,
          ),
        ],
      );
      MenuEvent? saved;
      await tester.pumpWidget(
        editor(initial, (event) async {
          saved = event;
          return 'Im Test offen';
        }),
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.byKey(const ValueKey('menu-alternative-main')),
      );
      await tapVisible(tester, find.widgetWithText(CheckboxListTile, 'Vera'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Rezept für diese Gäste wählen'),
      );
      await tester.pumpAndSettle();
      expect(find.text(beef.name), findsNothing);
      await tester.tap(find.text(mainDish.name));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Alternative übernehmen'),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('menu-confirm')));
      expect(saved!.confirmed, isTrue);
      expect(saved!.courses.map((c) => c.portions), [5, 1]);
      expect(amounts(saved!.ingredients), {
        'beef|g': 1250,
        'tomato|g': 150,
        'rice|g': 75,
      });
    },
  );
  testWidgets(
    'Cost editor shows partial costs, average and budget from entered values',
    (tester) async {
      final event = menu().withSchedule(
        courses: [
          menu().courses[0].copyWith(costPerPortion: 2),
          menu().courses[1].copyWith(costPerPortion: 3),
          menu().courses[2],
        ],
      );
      MenuEvent? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MenuCostPage(
            initial: event,
            onSave: (e) async {
              saved = e;
              return 'Im Test offen';
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Bekannte Teilsumme: 30,00 €'));
      expect(find.textContaining('Durchschnitt pro Person'), findsNothing);
      await reveal(tester, find.byKey(const ValueKey('menu-price-dessert')));
      await tester.enterText(
        find.byKey(const ValueKey('menu-price-dessert')),
        '1,50',
      );
      await tester.enterText(find.byKey(const ValueKey('menu-budget')), '40');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Kostenschätzung speichern'));
      expect(saved!.totalCost, 39);
      expect(saved!.costPerGuest, 6.5);
      expect(saved!.budget, 40);
    },
  );
  for (final hostGetsVegan in [true, false]) {
    testWidgets(
      'Private host profile applies only to the hosts assigned variant: $hostGetsVegan',
      (tester) async {
        final source = variantMenu().toJson();
        source['confirmed'] = false;
        (source['guests'] as List)[5]['id'] = 'host';
        final courses = source['courses'] as List;
        if (hostGetsVegan) {
          courses[1]['guest_ids'] = ['host'];
        } else {
          courses[0]['guest_ids'] = [
            'guest-0',
            'guest-1',
            'guest-2',
            'guest-3',
            'host',
          ];
          courses[1]['guest_ids'] = ['guest-4'];
        }
        writeSession(
          'mise-preferences-guest',
          jsonEncode({
            'menuEvents': [source],
            'survey': {'diet': 'Vegan'},
          }),
        );
        await LocalStore.instance.flush();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const PlanningPage(recipes: [beef, ...catalog], isDemo: true),
          ),
        );
        await tester.pumpAndSettle();
        await overview(tester);
        await tapVisible(tester, find.text('Menü bearbeiten'));
        await tapVisible(tester, find.byKey(const ValueKey('menu-confirm')));
        expect(
          (prefs()['menuEvents'] as List).single['confirmed'],
          hostGetsVegan,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Menu leftovers enter prepared storage once without consuming raw pantry items',
    (tester) async {
      final event = currentMenu();
      await seed(event);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await overview(tester);
      await tapVisible(tester, find.text('Menüreste'));
      await tester.enterText(
        find.byKey(const ValueKey('menu-leftover-amount')),
        '1,5',
      );
      await tester.enterText(
        find.byKey(const ValueKey('menu-leftover-units')),
        '2',
      );
      await tapVisible(
        tester,
        find.widgetWithText(
          CheckboxListTile,
          'Bereits gekocht und diese Menge ist tatsächlich übrig',
        ),
      );
      await tapVisible(tester, find.text('In fertige Mahlzeiten übernehmen'));
      final data = prefs();
      final stored = (data['preparedMeals'] as List).single as Map;
      expect(stored['portions'], 2);
      expect(stored['sourceMenuId'], event.id);
      expect(data['pantry'], isEmpty);
      expect((data['shoppingPurchaseLedger'] as Map).values.single, 1.5);
      expect(
        LocalStore.instance.keys.where(
          (k) => k.startsWith('mise-menu-leftover:'),
        ),
        isEmpty,
      );
    },
  );
  testWidgets(
    'A failed leftover transfer keeps the same operation ID when the page reopens',
    (tester) async {
      MenuLeftoverBatch? first, second;
      Widget view(bool retry) => MaterialApp(
        theme: AppTheme.light,
        home: MenuLeftoversPage(
          event: currentMenu(),
          ledger: const {},
          storageKey: 'leftover-test',
          onTransfer: (batch) async {
            retry ? second = batch : first = batch;
            return 'Verbindung unterbrochen';
          },
        ),
      );
      await tester.pumpWidget(view(false));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('menu-leftover-amount')),
        '1',
      );
      await tapVisible(tester, find.byType(CheckboxListTile));
      await tapVisible(tester, find.text('In fertige Mahlzeiten übernehmen'));
      await tester.pumpWidget(const SizedBox());
      await LocalStore.instance.flush();
      await tester.pumpWidget(view(true));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byType(CheckboxListTile));
      await tapVisible(tester, find.text('In fertige Mahlzeiten übernehmen'));
      expect(second!.id, first!.id);
      expect(find.text('Verbindung unterbrochen'), findsOneWidget);
    },
  );
  testWidgets(
    'Preparation tasks assign members and persist explicit completion; viewers cannot change them',
    (tester) async {
      MenuEvent? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MenuTasksPage(
            initial: menu(),
            members: const {'anna': 'Anna', 'ben': 'Ben'},
            onSave: (e) async {
              saved = e;
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Aufgabe hinzufügen'),
      );
      await tester.enterText(find.byType(TextFormField), 'Tisch decken');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ben').last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Aufgabe hinzufügen').last,
      );
      await tester.pumpAndSettle();
      expect(saved!.tasks.single.assigneeId, 'ben');
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      expect(saved!.tasks.single.done, isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MenuTasksPage(
            initial: saved!,
            members: const {'ben': 'Ben'},
            readOnly: true,
            onSave: (_) async => throw StateError('viewer write'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile))
            .onChanged,
        isNull,
      );
    },
  );
  for (final role in ['editor', 'viewer']) {
    testWidgets(
      'Household $role sees only shared menus and their shopping demand',
      (tester) async {
        final backend = AccountBackend()..role = role;
        backend.documents[accountA] = {
          'revision': 1,
          'data': {
            'activeHouseholdId': householdId,
            'menuEvents': [currentMenu().toJson()],
          },
        };
        final menus = MemoryMenus();
        menus.rows[householdId] = [variantMenu()];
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
              recipes: const [beef, ...catalog],
              isDemo: false,
              client: client,
              user: client.auth.currentUser,
              liveSource: PassiveHouseholdLiveSource(),
              store: SupabaseWeeklyPlanRepository(client, accountA),
              menuRepository: menus,
            ),
          ),
        );
        await settleAccount(tester);
        await overview(tester);
        expect(find.text('Mit Alternative'), findsOneWidget);
        expect(find.text(currentMenu().title), findsNothing);
        if (role == 'viewer') {
          expect(find.byKey(const ValueKey('new-menu')), findsNothing);
          expect(find.text('Menüreste'), findsNothing);
        }
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Einkauf'));
        await tester.pumpAndSettle();
        await reveal(
          tester,
          role == 'viewer'
              ? find.textContaining('Rindfleisch')
              : find.text('Rindfleisch'),
        );
        expect(find.textContaining('Rindfleisch'), findsWidgets);
        expect(find.textContaining('Beeren'), findsNothing);
        expect(menus.saved, isEmpty);
      },
    );
  }
  testWidgets(
    'Sharing requires explicit disclosure approval and retries create one household draft',
    (tester) async {
      final backend = AccountBackend();
      backend.documents[accountA] = {
        'revision': 1,
        'data': {
          'menuEvents': [currentMenu().toJson()],
        },
      };
      final menus = MemoryMenus();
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
            menuRepository: menus,
          ),
        ),
      );
      await settleAccount(tester);
      await overview(tester);
      for (var i = 0; i < 2; i++) {
        await tapVisible(tester, find.text('Im Haushalt teilen'));
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(
                  FilledButton,
                  'Als Haushaltsentwurf teilen',
                ),
              )
              .onPressed,
          isNull,
        );
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, 'Als Haushaltsentwurf teilen'),
        );
        await settleAccount(tester);
      }
      expect(menus.saved.length, 1);
      expect(menus.saved.single.confirmed, isFalse);
      expect(menus.saved.single.guests.every((g) => !g.confirmed), isTrue);
      expect(
        (backend.documents[accountA]!['data']['menuEvents'] as List)
            .single['confirmed'],
        isTrue,
      );
      expect(
        menuShoppingIngredients(menus.rows[householdId]!, DateTime.now()),
        isEmpty,
      );
    },
  );
}
