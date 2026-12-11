import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kochmaster/core/theme/app_theme.dart';
import 'package:kochmaster/features/meal_planning/data/offline_cache.dart';
import 'package:kochmaster/features/meal_planning/data/weekly_plan_repository.dart';
import 'package:kochmaster/features/meal_planning/domain/meal_plan.dart';
import 'package:kochmaster/features/meal_planning/domain/planning_diner.dart';
import 'package:kochmaster/features/meal_planning/presentation/planning_page.dart';
import 'package:kochmaster/features/recipes/data/demo_recipe_repository.dart';
import 'package:kochmaster/features/households/domain/household_merge.dart';

import 'account_household_test.dart' as account;
import 'household_live_stub.dart';
import 'planning_page_test.dart' show MemoryWeekStore;
import 'scroll_helpers.dart';

void main() {
  final recipes = DemoRecipeRepository().getAll();
  final week = mondayOf(DateTime.now());
  test('Offline plan changes merge independent days and preserve explicit conflicts', () async {
    final cache = OfflineCache(project: 'p', user: 'a');
    final base = WeeklyPlan(meals: {0: PlannedMeal(recipes.first, 2)});
    await cache.saveWeek(week, 'private', base);
    await cache.saveWeek(
      week,
      'private',
      WeeklyPlan(meals: {0: PlannedMeal(recipes.first, 4)}),
      pending: true,
      planEdits: true,
    );
    final remote = WeeklyPlan(
      meals: {
        0: PlannedMeal(recipes.first, 2),
        1: PlannedMeal(recipes.last, 2),
      },
    );
    final cached = cache.readWeek(week, 'private')!;
    final merged = cached.reconcile(remote, const []).$1;
    expect(merged.meals[0]!.servings, 4);
    expect(merged.meals[1]!.recipe.id, recipes.last.id);
    final conflicting = WeeklyPlan(
      meals: {0: PlannedMeal(recipes.last, 2), 1: PlannedMeal(recipes.last, 2)},
    );
    expect(
      () => cached.reconcile(conflicting, const []),
      throwsA(isA<HouseholdWeekConflict>()),
    );
    final chosen = mergeHouseholdWeek(
      base,
      cached.plan,
      conflicting,
      localChoices: {0: true},
    );
    expect(chosen.meals[0]!.servings, 4);
    expect(chosen.meals[1]!.recipe.id, recipes.last.id);
  });
  for (final shared in [false, true]) {
    testWidgets(
      'Offline stock and portions persist and reconcile in ${shared ? 'household' : 'private'} scope',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final backend = account.AccountBackend();
        final stock = [
          {
            'ingredientId': 'rice',
            'name': 'Reis',
            'amount': '500 g',
            'location': 'Trocken',
          },
        ];
        backend.documents[account.accountA] = {
          'revision': 1,
          'data': {
            'pantry': shared ? [] : stock,
            if (shared) 'activeHouseholdId': account.householdId,
          },
        };
        backend.shared = {
          'pantry': stock,
          'householdDinerRules': {
            for (final id in [account.accountA, account.accountB])
              id: PlanningDiner(
                id: id,
                name: 'Mitglied',
                confirmed: true,
              ).toJson(),
          },
        };
        backend.sharedWeek = {
          ...WeeklyPlan(meals: {0: PlannedMeal(recipes.first, 2)}).toJson(),
          'revision': 1,
        };
        final client = (await tester.runAsync(
          () async => backend.client(account.accountA),
        ))!;
        await tester.runAsync(() => account.login(client));
        final store = MemoryWeekStore();
        store.rows[dateKey(week)] = WeeklyPlan(
          meals: {0: PlannedMeal(recipes.first, 2)},
        ).toJson();
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.runAsync(client.dispose);
        });
        Future<void> mount() async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: PlanningPage(
                isDemo: false,
                recipes: recipes,
                client: client,
                user: client.auth.currentUser,
                store: store,
                liveSource: PassiveHouseholdLiveSource(),
              ),
            ),
          );
          await account.settleAccount(tester);
        }

        await mount();
        await tester.pumpWidget(const SizedBox());
        backend.offline = true;
        await mount();
        await tester.tap(find.text('Plan').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('week-day-0')));
        await tester.pumpAndSettle();
        await adjustPlannedServings(tester, 0, 1);
        await tester.tap(find.text('Vorrat').last);
        await tester.pumpAndSettle();
        await reveal(tester, find.byTooltip('Menge ändern: Reis'));
        await tester.tap(find.byTooltip('Menge ändern: Reis'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('pantry-amount-input')),
          '200 g',
        );
        await tester.tap(find.text('Speichern'));
        await account.settleAccount(tester);
        await tester.pumpWidget(const SizedBox());
        await mount();
        await tester.tap(find.text('Vorrat').last);
        await tester.pumpAndSettle();
        await reveal(tester, find.text('200 g'));
        expect(find.text('200 g'), findsOneWidget);
        backend.offline = false;
        backend.shared = {
          ...backend.shared,
          'pantry': [
            ...stock,
            {
              'ingredientId': 'pea',
              'name': 'Erbsen',
              'amount': '100 g',
              'location': 'Gefrierfach',
            },
          ],
        };
        backend.stateRevision++;
        if (!shared) {
          backend.documents[account.accountA]!['data']['pantry'] = [
            ...stock,
            {
              'ingredientId': 'pea',
              'name': 'Erbsen',
              'amount': '100 g',
              'location': 'Gefrierfach',
            },
          ];
          backend.documents[account.accountA]!['revision'] = 2;
        }
        await tester.tap(find.text('Cloudstand aktualisieren'));
        await account.settleAccount(tester);
        final saved =
            (shared
                    ? backend.shared
                    : backend.documents[account.accountA]!['data'])['pantry']
                as List;
        expect(
          saved.singleWhere((row) => row['name'] == 'Reis')['amount'],
          '200 g',
        );
        expect(saved.any((row) => row['name'] == 'Erbsen'), isTrue);
        final weekData = shared
            ? backend.sharedWeek
            : store.rows[dateKey(week)]!;
        expect(WeeklyPlan.fromJson(weekData, recipes).meals[0]!.servings, 3);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
