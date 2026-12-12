import 'package:supabase/supabase.dart';

import '../../recipes/domain/recipe.dart';
import '../domain/week_plan.dart';
export '../domain/week_plan.dart';

abstract interface class WeeklyPlanRepository {
  Future<WeeklyPlan> load(DateTime week, List<Recipe> recipes);
  Future<void> save(DateTime week, WeeklyPlan plan);
}

class SupabaseWeeklyPlanRepository implements WeeklyPlanRepository {
  SupabaseWeeklyPlanRepository(this.client, this.userId);
  final SupabaseClient client;
  final String userId;
  final _revisions = <String, int>{};
  @override
  Future<WeeklyPlan> load(DateTime week, List<Recipe> recipes) async {
    final row = await client
        .from('user_week_plans')
        .select('meals,checked,revision')
        .eq('user_id', userId)
        .eq('week_start', dateKey(week))
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    final plan = row == null ? WeeklyPlan() : WeeklyPlan.fromJson(row, recipes);
    _revisions[dateKey(week)] = (row?['revision'] as num?)?.toInt() ?? 0;
    return plan;
  }

  @override
  Future<void> save(DateTime week, WeeklyPlan plan) async {
    if (client.auth.currentUser?.id != userId) {
      throw StateError('Bitte erneut anmelden.');
    }
    final key = dateKey(week);
    if (!_revisions.containsKey(key)) {
      throw StateError('Wochenplan zuerst laden.');
    }
    final data = plan.toJson();
    final revision = await client
        .rpc(
          'save_user_week_plan',
          params: {
            'p_user': userId,
            'p_week': key,
            'p_meals': data['meals'],
            'p_checked': data['checked'],
            'p_revision': _revisions[key],
          },
        )
        .timeout(const Duration(seconds: 15));
    _revisions[key] = (revision as num).toInt();
  }
}
