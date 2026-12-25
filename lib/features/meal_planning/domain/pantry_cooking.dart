import '../../recipes/domain/recipe.dart';
import 'pantry_recipe_matcher.dart';
import 'planning_offers.dart';

enum PantryCookingFilter {
  all('Alle Vorschläge'),
  ready('Sofort kochbar'),
  one('Eine Zutat fehlt'),
  alternatives('Mit Ersatz'),
  urgent('Bald verbrauchen'),
  nearly('Maximal 2 Zutaten fehlen');

  const PantryCookingFilter(this.label);
  final String label;
  bool accepts(PantryRecipeMatch m) => switch (this) {
    all => true,
    ready => m.immediatelyCookable,
    one => m.missingCount == 1 && m.availableCount > 0 && !m.needsPackSize,
    alternatives => m.withAlternatives,
    urgent => m.dueSoon.isNotEmpty,
    nearly => m.missingCount <= 2,
  };
}

class PantryCookingIdea {
  const PantryCookingIdea(this.match, this.extraCents);
  final PantryRecipeMatch match;
  final int? extraCents;

  // Quote only the deficit, once, in whole packs for today's selected store.
  factory PantryCookingIdea.price(
    PantryRecipeMatch match,
    PlanningOffers? prices,
  ) {
    if (match.immediatelyCookable) return PantryCookingIdea(match, 0);
    if (match.needsPackSize || prices == null || !prices.available) {
      return PantryCookingIdea(match, null);
    }
    final missing = [
      for (final i in match.matches)
        if (i.missingQuantity > 0)
          IngredientAmount(
            i.ingredient.ingredientId,
            i.ingredient.name,
            i.missingQuantity,
            i.unit,
          ),
    ];
    final cart = prices.quote(
      {0: match.recipe},
      {0: (prices.purchaseDate, match.portions)},
      amounts: {0: missing},
      useStock: false,
    );
    return PantryCookingIdea(
      match,
      cart.completePricing && cart.neededItems > 0 ? cart.checkoutCents : null,
    );
  }
}

List<PantryCookingIdea> pantryCookingIdeas(
  List<PantryRecipeMatch> matches, {
  PlanningOffers? prices,
  int maxMinutes = 0,
  int? maxExtraCents,
  bool useLeftovers = false,
  Set<String> preferred = const {},
}) {
  final results = <PantryCookingIdea>[];
  for (final m in matches) {
    if (useLeftovers && m.availableCount == 0) continue;
    if (maxMinutes > 0 && m.recipe.minutes > maxMinutes) continue;
    if (preferred.isNotEmpty && !m.stockNames.any(preferred.contains)) continue;
    final idea = PantryCookingIdea.price(m, prices);
    if (maxExtraCents != null &&
        (idea.extraCents == null || idea.extraCents! > maxExtraCents)) {
      continue;
    }
    results.add(idea);
  }
  int priority(PantryRecipeMatch m) => m.immediatelyCookable
      ? 0
      : m.withAlternatives
      ? 1
      : m.availableCount == 0
      ? 4
      : m.missingCount == 1
      ? 2
      : 3;
  results.sort((left, right) {
    final a = left.match, b = right.match;
    for (final comparison in [
      if (useLeftovers) ...[
        a.firstDue.compareTo(b.firstDue),
        a.missingCount.compareTo(b.missingCount),
        b.dueSoon.length.compareTo(a.dueSoon.length),
        b.availableCount.compareTo(a.availableCount),
        (left.extraCents ?? double.infinity).compareTo(
          right.extraCents ?? double.infinity,
        ),
        _emptied(b).compareTo(_emptied(a)),
      ],
      priority(a).compareTo(priority(b)),
      b.stockNames
          .where(preferred.contains)
          .length
          .compareTo(a.stockNames.where(preferred.contains).length),
      a.firstDue.compareTo(b.firstDue),
      b.percentage.compareTo(a.percentage),
      a.recipe.minutes.compareTo(b.recipe.minutes),
    ]) {
      if (comparison != 0) return comparison;
    }
    return a.recipe.name.compareTo(b.recipe.name);
  });
  return results;
}

// Compare different units by counting fully used stock, never by adding grams to ml.
int _emptied(PantryRecipeMatch m) => m.matches
    .where(
      (item) =>
          item.availableQuantity > 0 &&
          item.availableQuantity <= item.requiredQuantity,
    )
    .length;
