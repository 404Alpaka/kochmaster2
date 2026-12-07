import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/core/local_store.dart';
import 'package:kochmaster/features/households/data/household_live_source.dart';
import 'package:kochmaster/features/households/data/household_pending_write.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';

import 'account_household_test.dart' as account;
import 'scroll_helpers.dart';

class TestHouseholdLive implements HouseholdLiveSource {
  void Function()? change;
  bool disposed = false;
  @override
  void start(Set<String> households, String user, void Function() onChange) {
    disposed = false;
    change = onChange;
  }

  void emit() => change?.call();
  @override
  Future<void> dispose() async {
    disposed = true;
    change = null;
  }
}

void main() {
  final recipes = DemoRecipeRepository().getAll();
  final day = DateTime.now().weekday - 1;
  final week = mondayOf(DateTime.now());
  Future<({account.AccountBackend backend, TestHouseholdLive live})> mount(
    WidgetTester tester, {
    String role = 'editor',
    bool pending = false,
    bool undoPending = false,
  }) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backend = account.AccountBackend()..role = role;
    backend.documents[account.accountA] = {
      'revision': 1,
      'data': {'activeHouseholdId': account.householdId},
    };
    backend.shared = {'pantry': <dynamic>[], 'budget': 75};
    backend.sharedWeek = {
      ...WeeklyPlan(meals: {day: PlannedMeal(recipes.first, 2)}).toJson(),
      'revision': 1,
    };
    final client = (await tester.runAsync(
      () async => backend.client(account.accountA),
    ))!;
    await tester.runAsync(() => account.login(client));
    final live = TestHouseholdLive();
    if (pending) {
      final store = HouseholdPendingWriteStore(
        client.rest.url,
        account.accountA,
      );
      store.stage(
        account.householdId,
        {'pantry': [], 'budget': 75},
        {
          'pantry': [
            {'name': 'Pending Reis', 'amount': '500 g', 'location': 'Trocken'},
          ],
          'budget': 75,
        },
      );
      if (undoPending) {
        store.stage(
          account.householdId,
          Map<String, dynamic>.from(
            store.last(account.householdId)!['local'] as Map,
          ),
          {'pantry': [], 'budget': 75},
        );
      }
      await store.flush();
      backend.shared = {'pantry': <dynamic>[], 'budget': 90};
      backend.stateRevision = 1;
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: PlanningPage(
          recipes: recipes,
          isDemo: false,
          client: client,
          user: client.auth.currentUser,
          store: SupabaseWeeklyPlanRepository(client, account.accountA),
          liveSource: live,
        ),
      ),
    );
    await account.settleAccount(tester);
    await tester.pump(const Duration(milliseconds: 300));
    await account.settleAccount(tester);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(client.dispose);
    });
    return (backend: backend, live: live);
  }

  Future<void> update(WidgetTester tester, TestHouseholdLive live) async {
    live.emit();
    await tester.pump(const Duration(milliseconds: 300));
    await account.settleAccount(tester);
  }

  Map<String, dynamic> notice(String id, {String kind = 'plan_recipe'}) => {
    'id': id,
    'recipient_id': account.accountA,
    'household_id': account.householdId,
    'actor_id': account.accountB,
    'kind': kind,
    'recipe_id': recipes.first.id,
    'week_start': dateKey(week),
    'days': [day],
    'title': kind == 'plan_recipe'
        ? 'Wochenplan geändert'
        : 'Rezept bearbeitet',
    'body': 'Kim hat das gemeinsame Rezept geändert.',
    'created_at': DateTime.now().toUtc().toIso8601String(),
    'read_at': null,
  };

  testWidgets(
    'remote plan, stock and shopping checks appear without replacing private preferences',
    (tester) async {
      final app = await mount(tester);
      app.backend.sharedWeek = {
        ...WeeklyPlan(
          meals: {day: PlannedMeal(recipes.last, 2)},
          checked: {('rice', 'g')},
        ).toJson(),
        'revision': 2,
      };
      app.backend.shared = {
        'pantry': [
          {
            'name': 'Neuer Haushaltsreis',
            'amount': '800 g',
            'location': 'Trocken',
          },
        ],
        'budget': 75,
      };
      app.backend.stateRevision = 1;
      await update(tester, app.live);
      await tester.tap(find.text('Plan').last);
      await tester.pumpAndSettle();
      expect(find.text(recipes.last.name), findsWidgets);
      expect(
        find.byKey(const ValueKey('household-notifications')),
        findsOneWidget,
      );
      await tester.tap(find.text('Vorrat').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('household-notifications')),
        findsNothing,
      );
      expect(find.byTooltip('Haltbarkeit & Erinnerungen'), findsOneWidget);
      await reveal(tester, find.text('Neuer Haushaltsreis'));
      expect(find.text('Neuer Haushaltsreis'), findsOneWidget);
      await tester.tap(find.text('Einkauf').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('household-notifications')),
        findsNothing,
      );
      expect(find.byTooltip('Einkaufsliste kopieren'), findsOneWidget);
      await reveal(tester, find.byKey(const ValueKey('shopping-completed')));
      await tester.tap(find.byKey(const ValueKey('shopping-completed')));
      await tester.pumpAndSettle();
      final rice = find.widgetWithText(CheckboxListTile, 'Reis');
      await reveal(tester, rice);
      expect(tester.widget<CheckboxListTile>(rice).value, isTrue);
      expect(app.backend.writes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'all roles receive durable notices and marking them read clears the inbox',
    (tester) async {
      final app = await mount(tester, role: 'viewer');
      app.backend.notices.add(
        notice('11111111-aaaa-4111-8111-111111111111', kind: 'catalog_recipe'),
      );
      await update(tester, app.live);
      expect(
        find.text('Kim hat das gemeinsame Rezept geändert.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('household-notifications')),
        findsNothing,
      );
      await tester.tap(find.text('Plan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('household-notifications')));
      await account.settleAccount(tester);
      expect(find.text('Rezept bearbeitet'), findsOneWidget);
      await tester.tap(find.text('Alle als gelesen markieren'));
      await account.settleAccount(tester);
      expect(app.backend.notices.single['read_at'], isNotNull);
      expect(find.text('Alle als gelesen markieren'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a concurrent change to a default setting survives a local budget edit',
    (tester) async {
      final app = await mount(tester);
      app.backend.shared = {...app.backend.shared, 'servings': 4};
      app.backend.stateRevision++;
      final dynamic state = tester.state(find.byType(PlanningPage));
      state.budget = 90.0;
      state.savePreferences();
      await account.settleAccount(tester);
      expect(app.backend.shared['servings'], 4);
      expect(app.backend.shared['budget'], 90);
      expect(state.accountError, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a reconnect automatically uploads offline checks and preserves remote meals',
    (tester) async {
      final app = await mount(tester);
      app.backend.offline = true;
      await update(tester, app.live);
      expect(find.textContaining('gespeicherter Stand'), findsOneWidget);
      await tester.tap(find.text('Einkauf').last);
      await tester.pumpAndSettle();
      final pasta = find.widgetWithText(CheckboxListTile, 'Nudeln');
      await reveal(tester, pasta);
      await tester.tap(pasta);
      await account.settleAccount(tester);
      final pendingCopies = [
        for (final key in LocalStore.instance.keys.where(
          (k) => k.startsWith('offline:') && k.contains(':week:'),
        ))
          {
            'key': key,
            'pending':
                (jsonDecode(LocalStore.instance.read(key)!) as Map)['pending'],
            'checked':
                ((jsonDecode(LocalStore.instance.read(key)!) as Map)['plan']
                    as Map)['checked'],
          },
      ];
      expect(
        pendingCopies.any((row) => row['pending'] == true),
        isTrue,
        reason: jsonEncode(pendingCopies),
      );
      app.backend.sharedWeek = {
        ...WeeklyPlan(
          meals: {
            day: PlannedMeal(recipes.first, 2),
            (day + 1) % 7: PlannedMeal(recipes.last, 2),
          },
          checked: {('rice', 'g')},
        ).toJson(),
        'revision': 2,
      };
      app.backend.offline = false;
      await update(tester, app.live);
      final saved = WeeklyPlan.fromJson(app.backend.sharedWeek, recipes);
      expect(saved.meals, hasLength(2));
      expect(saved.checked, containsAll({('pasta', 'g'), ('rice', 'g')}));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('overlapping day changes offer a review instead of overwriting', (
    tester,
  ) async {
    final app = await mount(tester);
    app.backend.sharedWeek = {
      ...WeeklyPlan(meals: {day: PlannedMeal(recipes.first, 4)}).toJson(),
      'revision': 2,
    };
    await tester.tap(find.text('Plan').last);
    await tester.pumpAndSettle();
    final plus = find.byKey(ValueKey('increase-$day'));
    await openMealAdjustments(tester, day);
    await reveal(tester, plus);
    await tester.tap(plus);
    await account.settleAccount(tester);
    await tester.tap(find.text('Fertig'));
    await tester.pumpAndSettle();
    final resolve = find.byKey(
      const ValueKey('resolve-household-week-conflict'),
    );
    await reveal(tester, resolve);
    await tester.tap(resolve);
    await tester.pumpAndSettle();
    expect(find.textContaining('3 Portionen'), findsWidgets);
    expect(find.textContaining('4 Portionen'), findsWidgets);
    await tester.tap(find.text('Deine Änderung'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auswahl speichern'));
    await account.settleAccount(tester);
    final saved = WeeklyPlan.fromJson(app.backend.sharedWeek, recipes);
    expect(saved.meals[day]!.servings, 3);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'durable pending stock edits recover and retain independent cloud changes',
    (tester) async {
      final app = await mount(tester, pending: true);
      expect(
        (app.backend.shared['pantry'] as List).single['name'],
        'Pending Reis',
      );
      expect(app.backend.shared['budget'], 90);
      expect(
        LocalStore.instance.keys.where(
          (k) => k.startsWith('household-pending:'),
        ),
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
      expect(app.live.disposed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('queued stock edits replay an undo in order after restart', (
    tester,
  ) async {
    final app = await mount(tester, pending: true, undoPending: true);
    expect(app.backend.shared['pantry'], isEmpty);
    expect(app.backend.shared['budget'], 90);
    expect(
      app.backend.writes.where((w) => w['kind'] == 'shared'),
      hasLength(2),
    );
    expect(
      LocalStore.instance.keys.where((k) => k.startsWith('household-pending:')),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
  });
  test(
    'pending writes keep the newest snapshot and separate accounts',
    () async {
      final first = HouseholdPendingWriteStore('project', account.accountA),
          second = HouseholdPendingWriteStore('project', account.accountB);
      final token = first.stage(
        account.householdId,
        {'pantry': []},
        {
          'pantry': [
            {'name': 'A'},
          ],
        },
      );
      first.stage(
        account.householdId,
        {'pantry': []},
        {
          'pantry': [
            {'name': 'B'},
          ],
        },
      );
      await first.flush();
      await first.clearIf(account.householdId, token);
      expect(jsonEncode(first.read(account.householdId)), contains('B'));
      expect(second.read(account.householdId), isNull);
    },
  );
}
