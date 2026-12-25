part of 'planning_page.dart';

// Keep one result per calculation and PlanningPage. A changed input replaces
// the previous result, so historical weeks and signed-out accounts don't pile up.
class _Latest<T> {
  Object? _key;
  late T _value;

  T read(Object key, T Function() calculate) {
    if (_key != key) {
      _value = calculate();
      _key = key;
    }
    return _value;
  }
}

class _TabCache {
  final regional = _RegionalFeed();
  List<Map<String, dynamic>> personalRecords = const [];
  final catalog = _Latest<List<Recipe>>();
  final ingredients = _Latest<Map<String, String>>();
  final stockKeys = _Latest<Map<String, String>>();
  final eligible = _Latest<List<Recipe>>();
  final inspiration = _Latest<List<Recipe>>();
  final matches = _Latest<List<PantryRecipeMatch>>();
  final suggestions = _Latest<List<HomeRecipeSuggestion>>();
  final prices = _Latest<List<ReceiptPrice>>();
  final forecast = _Latest<ShoppingForecast>();
  final refills = _Latest<List<RefillSuggestion>>();
  final personal = _Latest<Future<List<PersonalRecipeRecommendation>>>();
}

typedef _RankingInput = ({
  List<Recipe> recipes,
  List<Map<String, dynamic>> stock,
  int servings,
  DateTime today,
  Map<String, int> ratings,
  Set<String> favorites,
  Set<String> deferred,
  List<ReceiptPrice> purchases,
  List<Map<String, dynamic>> history,
  Map<String, int> rejections,
  KitchenHabits habits,
});

// Top-level callback keeps widget state, controllers and clients out of isolates.
List<PersonalRecipeRecommendation> _rankPersonal(_RankingInput data) =>
    personalRecipeRecommendations(
      eligibleRecipes: data.recipes,
      pantry: data.stock,
      portions: data.servings,
      today: data.today,
      ratings: data.ratings,
      favorites: data.favorites,
      deferred: data.deferred,
      purchases: data.purchases,
      cooked: data.history,
      rejections: data.rejections,
      habits: data.habits,
    );

extension _TabCalculations on _PlanningPageState {
  String get _rulesKey => jsonEncode([
    activeHouseholdId,
    diet,
    maxMinutes,
    exclusions.toList(),
    personalExclusions.toList(),
    hiddenRecipes.toList(),
    recipeRatings,
    planningDiners.map((d) => d.toJson()).toList(),
  ]);

  List<Recipe> get cachedEligibleRecipes {
    final catalog = recipes;
    return _tabs.eligible.read((catalog, _rulesKey), () {
      final diners = planningDiners;
      return catalog
          .where((r) => recipeMatchesPlanning(r, diners: diners))
          .toList();
    });
  }

  Future<List<PersonalRecipeRecommendation>> get personalRanking {
    final catalog = recipes;
    final today = pantryToday;
    final prices = priceHistory;
    final inputs = jsonEncode([
      pantry,
      personalDislikes.toList(),
      favoriteRecipes.toList(),
      deferredRecipes.toList(),
      cookingHistory,
      dislikeFeedback,
      weeklyReviews,
      weeklyExpenses,
      receiptExpenses,
      budget,
    ]);
    return _tabs.personal.read(
      (catalog, _rulesKey, today, servings, prices, inputs),
      () {
        final diners = planningDiners;
        final _RankingInput data = (
          recipes: catalog
              .where(
                (r) =>
                    recipeMatchesPlanning(
                      r,
                      includeLowRatingsForTraining: true,
                      diners: diners,
                    ) &&
                    dislikeScore(r) == 0,
              )
              .toList(),
          stock: pantry,
          servings: servings,
          today: today,
          ratings: recipeRatings,
          favorites: favoriteRecipes,
          deferred: deferredRecipes,
          purchases: prices,
          history: cookingHistory,
          rejections: dislikeFeedback,
          habits: KitchenHabits.fromRecords(
            today: today,
            ingredients: planningIngredientOptions,
            reviews: weeklyReviews,
            manual: weeklyExpenses,
            receipts: receiptExpenses.values,
            budget: budget,
          ),
        );
        if (data.recipes.length < 60 || kIsWeb) {
          return SynchronousFuture(_rankPersonal(data));
        }
        return compute(_rankPersonal, data, debugLabel: 'Zutio Rezeptideen');
      },
    );
  }
}
