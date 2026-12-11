import 'package:supabase/supabase.dart';

class HouseholdRecipeWish {
  const HouseholdRecipeWish(
    this.recipeId,
    this.author,
    this.votes,
    this.ownVote,
  );
  final String recipeId, author;
  final int votes;
  final bool ownVote;
}

abstract class HouseholdWishesRepository {
  Future<List<HouseholdRecipeWish>> load();
  Future<void> suggest(String recipeId);
  Future<void> vote(String recipeId, bool selected);
  Future<void> remove(String recipeId);
  String get userId;
}

class SupabaseHouseholdWishesRepository implements HouseholdWishesRepository {
  SupabaseHouseholdWishesRepository(this.client, this.householdId, this.week);
  final SupabaseClient client;
  final String householdId, week;
  @override
  String get userId => client.auth.currentUser!.id;
  @override
  Future<List<HouseholdRecipeWish>> load() async {
    final wishes = await client
        .from('household_recipe_wishes')
        .select('recipe_id,created_by')
        .eq('household_id', householdId)
        .eq('week_start', week)
        .timeout(const Duration(seconds: 15));
    final votes = await client
        .from('household_recipe_votes')
        .select('recipe_id,user_id')
        .eq('household_id', householdId)
        .eq('week_start', week)
        .timeout(const Duration(seconds: 15));
    final result = [
      for (final row in wishes)
        HouseholdRecipeWish(
          row['recipe_id'] as String,
          row['created_by'] as String,
          votes.where((v) => v['recipe_id'] == row['recipe_id']).length,
          votes.any(
            (v) => v['recipe_id'] == row['recipe_id'] && v['user_id'] == userId,
          ),
        ),
    ];
    result.sort((a, b) {
      final count = b.votes.compareTo(a.votes);
      return count == 0 ? a.recipeId.compareTo(b.recipeId) : count;
    });
    return result;
  }

  @override
  Future<void> suggest(String recipeId) async {
    await client
        .rpc(
          'suggest_household_recipe',
          params: {
            'p_household': householdId,
            'p_week': week,
            'p_recipe': recipeId,
          },
        )
        .timeout(const Duration(seconds: 15));
  }

  @override
  Future<void> vote(String recipeId, bool selected) async {
    if (selected) {
      await client
          .from('household_recipe_votes')
          .upsert({
            'household_id': householdId,
            'week_start': week,
            'recipe_id': recipeId,
            'user_id': userId,
          }, ignoreDuplicates: true)
          .timeout(const Duration(seconds: 15));
    } else {
      await client
          .from('household_recipe_votes')
          .delete()
          .eq('household_id', householdId)
          .eq('week_start', week)
          .eq('recipe_id', recipeId)
          .eq('user_id', userId)
          .timeout(const Duration(seconds: 15));
    }
  }

  @override
  Future<void> remove(String recipeId) async {
    await client
        .from('household_recipe_wishes')
        .delete()
        .eq('household_id', householdId)
        .eq('week_start', week)
        .eq('recipe_id', recipeId)
        .timeout(const Duration(seconds: 15));
  }
}
