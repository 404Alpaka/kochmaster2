part of 'planning_page.dart';

extension _HouseholdWishViews on _PlanningPageState {
  Future<void> openHouseholdWishes() async {
    final id = activeHouseholdId;
    if (id == null || widget.client == null || cloudOffline) return;
    final weekKey = dateKey(week);
    final recipe = await Navigator.of(context).push<Recipe>(
      MaterialPageRoute(
        builder: (_) => HouseholdWishesPage(
          repository: SupabaseHouseholdWishesRepository(
            widget.client!,
            id,
            weekKey,
          ),
          recipes: dinnerRecipes
              .where(
                (r) => !personalRecipes.any(
                  (p) => (p['recipe'] as Map?)?['id'] == r.id,
                ),
              )
              .toList(),
          week: weekKey,
          canPlan: !readOnlyShared,
          isAdmin: activeHousehold?.isAdmin == true,
        ),
      ),
    );
    if (recipe != null &&
        mounted &&
        activeHouseholdId == id &&
        dateKey(week) == weekKey &&
        !readOnlyPlanning) {
      await addRecipe(recipe);
    }
  }

  Widget householdWishesButton() => OutlinedButton.icon(
    onPressed: cloudOffline ? null : openHouseholdWishes,
    icon: const Icon(Icons.how_to_vote_outlined),
    label: const Text('Rezeptwünsche im Haushalt'),
  );
}
