import 'dart:convert';

import 'package:supabase/supabase.dart';

import '../../account_data/data/account_data_repository.dart';
import '../../meal_planning/data/weekly_plan_repository.dart';
import '../../recipes/domain/recipe.dart';
import '../domain/household_merge.dart';

class ConnectedHousehold {
  ConnectedHousehold.fromJson(Map<String, dynamic> row)
    : id = row['id'] as String,
      name = row['name'] as String,
      role = row['role'] as String,
      members = (row['members'] as List)
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList(),
      invitations = (row['invitations'] as List)
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
  final String id;
  final String name;
  final String role;
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> invitations;
  bool get canEdit => role != 'viewer';
  bool get isAdmin => role == 'admin';
}

String householdRoleLabel(String role) => switch (role) {
  'admin' => 'Verwaltung',
  'editor' => 'Mitglied',
  _ => 'Nur ansehen',
};

class HouseholdRepository {
  HouseholdRepository(this.client);
  final SupabaseClient client;
  final _states = <String, AccountDocument>{};
  AccountDocument? savedState(String id) => _states[id];
  void adoptState(String id, AccountDocument value) {
    _states[id] = AccountDocument(
      jsonDecode(jsonEncode(value.data)) as Map<String, dynamic>,
      value.revision,
    );
  }

  Future<dynamic> call(String name, [Map<String, dynamic>? params]) =>
      client.rpc(name, params: params).timeout(const Duration(seconds: 20));
  Future<List<ConnectedHousehold>> list() async =>
      ((await call('household_dashboard')) as List)
          .map(
            (r) => ConnectedHousehold.fromJson(
              Map<String, dynamic>.from(r as Map),
            ),
          )
          .toList();
  Future<String> create(String name) async =>
      await call('create_household', {'p_name': name}) as String;
  Future<String> invite(String id, String email, String role) async =>
      await call('invite_household', {
        'p_household': id,
        'p_email': email,
        'p_role': role,
      }) as String;
  Future<String> accept(String token) async =>
      await call('accept_household_invitation', {'p_token': token}) as String;
  Future<void> revoke(String id) async {
    await call('revoke_household_invitation', {'p_id': id});
  }

  Future<void> changeRole(String id, String user, String role) async {
    await call('change_household_role', {
      'p_household': id,
      'p_user': user,
      'p_role': role,
    });
  }

  Future<void> leave(String id) async {
    await call('leave_household', {'p_household': id});
  }

  Future<AccountDocument> loadState(String id) async {
    final result = await readState(id);
    _states[id] = AccountDocument(
      jsonDecode(jsonEncode(result.data)) as Map<String, dynamic>,
      result.revision,
    );
    return result;
  }

  Future<AccountDocument> readState(String id) async {
    final row = await client
        .from('household_state')
        .select('data,revision')
        .eq('household_id', id)
        .single()
        .timeout(const Duration(seconds: 15));
    return AccountDocument(
      Map<String, dynamic>.from(row['data'] as Map),
      (row['revision'] as num).toInt(),
    );
  }

  Future<int> saveState(
    String id,
    Map<String, dynamic> data,
    int revision,
  ) async {
    var pending = data;
    var expected = revision;
    var base = _states[id];
    for (var attempt = 0; ; attempt++) {
      try {
        final next = (await call('save_household_state', {
          'p_household': id,
          'p_data': pending,
          'p_revision': expected,
        }) as num).toInt();
        _states[id] = AccountDocument(pending, next);
        return next;
      } on PostgrestException catch (error) {
        if (error.code != '40001' ||
            attempt >= 2 ||
            base == null ||
            base.revision != expected) {
          rethrow;
        }
        final remote = await readState(id);
        pending = mergeHouseholdData(base.data, pending, remote.data);
        expected = remote.revision;
        base = remote;
      }
    }
  }

  Future<int> saveMyDinerProfile(String household,Map<String,dynamic> profile,int revision) async =>
    (await call('save_my_household_diner_profile',{
      'p_household':household,'p_profile':profile,'p_revision':revision,
    }) as num).toInt();
}

class HouseholdWeeklyPlanRepository implements WeeklyPlanRepository {
  HouseholdWeeklyPlanRepository(this.client, this.householdId);
  final SupabaseClient client;
  final String householdId;
  final revisions = <String, int>{};
  final _bases = <String, WeeklyPlan>{};
  WeeklyPlan? savedPlan(DateTime week) => _bases[dateKey(week)];
  void adoptWeek(DateTime week, WeeklyPlan value, int revision) {
    _bases[dateKey(week)] = WeeklyPlan.fromJson(value.toJson(), const []);
    revisions[dateKey(week)] = revision;
  }

  @override
  Future<WeeklyPlan> load(DateTime week, List<Recipe> recipes) async {
    final result = await read(week, recipes);
    revisions[dateKey(week)] = result.$2;
    _bases[dateKey(week)] = result.$1;
    return result.$1;
  }

  Future<(WeeklyPlan, int)> read(DateTime week, List<Recipe> recipes) async {
    final key = dateKey(week);
    final row = await client
        .from('household_week_plans')
        .select('meals,checked,revision')
        .eq('household_id', householdId)
        .eq('week_start', key)
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    return (
      row == null ? WeeklyPlan() : WeeklyPlan.fromJson(row, recipes),
      (row?['revision'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<void> save(DateTime week, WeeklyPlan plan) async {
    final key = dateKey(week);
    if (!revisions.containsKey(key)) {
      throw StateError('Wochenplan zuerst laden.');
    }
    var pending = plan;
    var expected = revisions[key]!;
    var base = _bases[key]!;
    for (var attempt = 0; ; attempt++) {
      try {
        final value = pending.toJson();
        final revision = await client
            .rpc(
              'save_household_week',
              params: {
                'p_household': householdId,
                'p_week': key,
                'p_meals': value['meals'],
                'p_checked': value['checked'],
                'p_revision': expected,
              },
            )
            .timeout(const Duration(seconds: 20));
        revisions[key] = (revision as num).toInt();
        _bases[key] = WeeklyPlan.fromJson(pending.toJson(), const []);
        return;
      } on PostgrestException catch (error) {
        if (error.code != '40001' || attempt >= 2) rethrow;
        final remote = await read(week, const []);
        pending = mergeHouseholdWeek(base, pending, remote.$1);
        base = remote.$1;
        expected = remote.$2;
      }
    }
  }
}
