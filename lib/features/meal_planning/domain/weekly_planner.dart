import '../../recipes/domain/recipe.dart';
import '../../recipes/domain/recipe_quality.dart';
import 'planning_resources.dart';
import 'planning_offers.dart';
import 'planning_diner.dart';
import 'household_meal_options.dart';

/// Dates are compared as calendar days, independent of DST and time of day.
int calendarDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

class PlanningOccurrence {
  const PlanningOccurrence(this.recipeId, this.date, {this.skipped = false});
  final String recipeId;
  final DateTime date;
  final bool skipped;
}

class PlannerProfile {
  const PlannerProfile({
    this.diet = 'Ohne Einschränkung',
    this.exclusions = const {},
    this.hidden = const {},
    this.ratings = const {},
    this.favorites = const {},
    this.cooked = const {},
    this.tasteAdjustments = const {},
    this.effortPenalties = const {},
    this.resources = const PlanningResources(),
    this.offers,
    this.diners = const [],
    this.householdMode = HouseholdMealMode.adapt,
  });
  final PlanningResources resources;
  final PlanningOffers? offers;
  final List<PlanningDiner> diners;
  final HouseholdMealMode householdMode;
  final String diet;
  final Set<String> exclusions, hidden, favorites, cooked;
  final Map<String, int> ratings;
  final Map<String, double> tasteAdjustments, effortPenalties;
}

class PlannerDay {
  const PlannerDay(
    this.date, {
    this.maxMinutes = 0,
    this.maxActiveMinutes = 0,
    this.servings = 2,
    this.dinerIds,
  }) : assert(servings > 0),
       assert(maxMinutes >= 0),
       assert(maxActiveMinutes >= 0);
  final DateTime date;
  final int maxMinutes;
  final int maxActiveMinutes;
  final int servings;
  final Set<String>? dinerIds;
}

class PlannerResult {
  const PlannerResult(
    this.recipes,
    this.reasons,
    this.warnings,
    this.seed, {
    this.offerCart,
    this.repeatBlockedRecipes = 0,
  });
  final Map<int, Recipe> recipes;
  final Map<int, List<String>> reasons;
  final List<String> warnings;
  final int seed;
  final PlanningOfferCart? offerCart;
  final int repeatBlockedRecipes;
}

// Count a staple once per meal, even when it is both the main and the side.
Set<String> _varietyGroups(Recipe r) {
  final name = r.name.toLowerCase();
  final type = r.dishType?.trim().toLowerCase() ?? '';
  final main = r.mainIngredient?.split(',').first.trim().toLowerCase() ?? '';
  final groups = <String>{};
  if (r.categories.contains('soup') ||
      type == 'soup' ||
      RegExp(r'suppen?\b').hasMatch('$type $name')) {
    groups.add('soup');
  }
  if (r.categories.contains('casserole') ||
      type == 'casserole' ||
      RegExp(r'(auflauf|aufläufe|gratin)s?\b').hasMatch('$type $name')) {
    groups.add('casserole');
  }
  String? staple(String value) {
    if (RegExp(r'kartoffel|\bpotatoes?\b|\bpotato\b').hasMatch(value) &&
        !value.contains('süßkartoffel')) {
      return 'potato';
    }
    if (RegExp(
      r'\b(pasta|nudeln?|spaghetti|penne|fusilli|tagliatelle)\b|nudel(auflauf|pfanne|gericht)',
    ).hasMatch(value)) {
      return 'pasta';
    }
    if (RegExp(
      r'\b(rice|risotto|(?:basmati|jasmin|vollkorn|natur)?reis(?:pfanne|topf|gericht)?)\b',
    ).hasMatch(value)) {
      return 'rice';
    }
    return null;
  }

  final primary = staple(main);
  if (primary != null) {
    groups.add(primary);
  } else if (main.isNotEmpty && main != 'none') {
    groups.add('main:$main');
  }
  final side = r.primarySide?.trim().toLowerCase() ?? '';
  final sideGroup = staple(side);
  if (sideGroup != null) groups.add(sideGroup);
  if (side.isEmpty || side == 'none') {
    groups.addAll(r.categories.intersection(const {'potato', 'rice', 'pasta'}));
    final inferred = staple('$type $name');
    if (inferred != null) groups.add(inferred);
  }
  return groups;
}

class WeeklyPlanner {
  bool _fixedBudget(PlannerProfile profile) {
    final budget = profile.resources.budget;
    return budget != null && budget.isFinite && budget > 0;
  }

  int _offerWeight(PlannerProfile profile) {
    if (profile.offers?.available != true) return 0;
    return _fixedBudget(profile) ? 25 : 5;
  }

  const WeeklyPlanner({this.beamWidth = 50}) : assert(beamWidth > 0);
  final int beamWidth;

  List<PlanningDiner> dinersForDay(PlannerDay day, PlannerProfile profile) =>
      profile.diners
          .where(
            (d) => day.dinerIds == null
                ? d.participates
                : day.dinerIds!.contains(d.id),
          )
          .toList();

  bool repeats(
    Recipe recipe,
    DateTime date,
    Iterable<PlanningOccurrence> history,
  ) => history.any(
    (h) =>
        !h.skipped &&
        recipe.originIds.contains(h.recipeId) &&
        (calendarDay(date) - calendarDay(h.date)).abs() < 30,
  );

  bool eligible(
    Recipe recipe,
    PlannerDay day,
    PlannerProfile profile,
    Iterable<PlanningOccurrence> history, {
    bool allowRepeats = false,
  }) =>
      isDinnerRecipe(recipe) &&
      !inspectRecipeQuality(recipe).hasBlockingIssues &&
      recipe.ingredients.isNotEmpty &&
      (day.dinerIds == null ||
          profile.diners.map((d) => d.id).toSet().containsAll(day.dinerIds!)) &&
      (profile.diners.isEmpty || dinersForDay(day, profile).isNotEmpty) &&
      (profile.diners.isEmpty ||
          householdRecipeAllows(recipe, dinersForDay(day, profile))) &&
      (day.maxActiveMinutes == 0 ||
          (recipe.activeMinutes != null &&
              recipe.activeMinutes! <= day.maxActiveMinutes)) &&
      !recipe.originIds.any(profile.hidden.contains) &&
      !recipe.originIds.any((id) => profile.ratings[id] == 1) &&
      (day.maxMinutes == 0 || recipe.minutes <= day.maxMinutes) &&
      matchesVerifiedRestrictions(recipe, profile.diet, profile.exclusions) &&
      (allowRepeats || !repeats(recipe, day.date, history));

  double learnedTaste(
    Recipe recipe,
    List<Recipe> catalog,
    PlannerProfile profile,
  ) {
    final features = <String>{
      ...recipe.flavors.map((f) => 'flavor:$f'),
      if (recipe.dishType != null) 'dish:${recipe.dishType}',
      if (recipe.mainIngredient != null) 'main:${recipe.mainIngredient}',
    };
    final observations = <double>[];
    for (final other in {for (final r in catalog) r.id: r}.values) {
      final rating = profile.ratings[other.id];
      if (rating == null || other.id == recipe.id) continue;
      final otherFeatures = <String>{
        ...other.flavors.map((f) => 'flavor:$f'),
        if (other.dishType != null) 'dish:${other.dishType}',
        if (other.mainIngredient != null) 'main:${other.mainIngredient}',
      };
      if (features.intersection(otherFeatures).isNotEmpty) {
        observations.add((rating - 3) * 5.0);
      }
    }
    return observations.length < 3
        ? 0
        : (observations.reduce((a, b) => a + b) / observations.length).clamp(
            -10,
            10,
          );
  }

  double score(
    Recipe recipe,
    PlannerDay day,
    PlannerProfile profile, {
    double? pantryScore,
    int plannedServings = 0,
  }) {
    final ids = recipe.originIds;
    final ratings = ids
        .map((id) => profile.ratings[id])
        .whereType<int>()
        .toList();
    final rating = ratings.isEmpty
        ? null
        : (ratings.reduce((a, b) => a + b) / ratings.length).round();
    final diners = dinersForDay(day, profile);
    final liked = diners.fold<int>(
      0,
      (n, d) =>
          n +
          d.likes
              .where(
                (p) => recipe.ingredients.any(
                  (i) => ingredientMatchesPreference(i, p),
                ),
              )
              .length,
    );
    final taste =
        ((rating == null
                    ? 50.0
                    : const {2: 15.0, 3: 50.0, 4: 80.0, 5: 100.0}[rating] ??
                          0) +
                (ids.any(profile.favorites.contains) ? 5 : 0) +
                ids.fold<double>(
                      0,
                      (n, id) => n + (profile.tasteAdjustments[id] ?? 0),
                    ) /
                    ids.length +
                (liked * 3).clamp(0, 12) -
                (recipe.householdVariants.any((v) => v.note.isNotEmpty)
                    ? 2
                    : 0))
            .clamp(0, 100);
    final time = day.maxMinutes == 0
        ? 70.0
        : (100 - 30 * recipe.minutes / day.maxMinutes).clamp(0, 100);
    final stockWeight = profile.resources.hasStock ? 15 : 0;
    final budgetWeight =
        profile.resources.hasBudget && profile.offers?.usesCatalog != true
        ? 10
        : 0;
    final offerWeight = _offerWeight(profile);
    final stockFit =
        pantryScore ??
        profile.resources.pantryScores(
          {0: recipe},
          {0: (day.date, day.servings)},
        )[0] ??
        50;
    return (50 * taste +
            20 *
                (time - (profile.effortPenalties[recipe.id] ?? 0)).clamp(
                  0,
                  100,
                ) +
            stockWeight * stockFit +
            budgetWeight *
                profile.resources.budgetScore(
                  recipe,
                  day.servings,
                  plannedServings == 0 ? day.servings : plannedServings,
                ) +
            offerWeight *
                (profile.offers?.recipeScore(
                      recipe,
                      day.date,
                      day.servings,
                      plannedServings: plannedServings,
                    ) ??
                    50) +
            5 * (profile.cooked.contains(recipe.id) ? 50 : 70)) /
        (75 + stockWeight + budgetWeight + offerWeight);
  }

  PlannerResult generate({
    required List<Recipe> catalog,
    required Map<int, PlannerDay> days,
    required PlannerProfile profile,
    List<PlanningOccurrence> history = const [],
    Map<int, Recipe> fixed = const {},
    bool allowRepeats = false,
    int seed = 0,
  }) {
    final pool = {for (final r in catalog) r.id: r}.values.toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    bool usable(Recipe r, int key, bool repeatsAllowed) =>
        (!r.categories.contains('christmas') ||
            days[key]!.date.month == DateTime.december) &&
        eligible(
          r,
          days[key]!,
          profile,
          history,
          allowRepeats: repeatsAllowed,
        ) &&
        !fixed.entries.any(
          (f) =>
              f.value.originIds.intersection(r.originIds).isNotEmpty &&
              (calendarDay(days[f.key]!.date) - calendarDay(days[key]!.date))
                      .abs() <
                  30,
        );
    List<Recipe> candidatesFor(int key, bool repeatsAllowed) =>
        (profile.diners.isEmpty
                ? pool
                : householdMealOptions(
                    catalog: pool,
                    diners: dinersForDay(days[key]!, profile),
                    mode: profile.householdMode,
                    canUse: (r) => usable(r, key, repeatsAllowed),
                  ))
            .where((r) => usable(r, key, repeatsAllowed))
            .toList();
    final candidates = {
      for (final key in days.keys)
        if (!fixed.containsKey(key)) key: candidatesFor(key, allowRepeats),
    };
    final order = candidates.keys.toList()
      ..sort((a, b) {
        final c = candidates[a]!.length.compareTo(candidates[b]!.length);
        return c == 0 ? a.compareTo(b) : c;
      });
    var beam = [Map<int, Recipe>.from(fixed)];
    final plannedServings = days.values.fold<int>(
      0,
      (sum, d) => sum + d.servings,
    );
    final baseScores = {
      for (final d in days.entries)
        d.key: {
          for (final r in [...pool, ...fixed.values, ...?candidates[d.key]])
            r.id: score(
              r,
              d.value,
              profile,
              pantryScore: 50,
              plannedServings: plannedServings,
            ),
        },
    };
    final schedule = {
      for (final d in days.entries) d.key: (d.value.date, d.value.servings),
    };
    final budget = profile.resources.budget;
    final useBons =
        budget != null &&
        budget.isFinite &&
        budget > 0 &&
        profile.resources.bonRates.isNotEmpty &&
        profile.offers?.usesCatalog != true;
    // Prefer a complete week, then relax staple limits before repeating
    // soups or casseroles. Fixed meals count but are never replaced.
    final groups = Expando<Set<String>>();
    final varietyCache = Expando<({int dishes, int staples})>();
    ({int dishes, int staples}) variety(Map<int, Recipe> meals) {
      final cached = varietyCache[meals];
      if (cached != null) return cached;
      final counts = <String, int>{};
      var dishes = 0, staples = 0;
      for (final meal in meals.values) {
        final keys = groups[meal] ??= _varietyGroups(meal);
        for (final key in keys) {
          final n = counts[key] = (counts[key] ?? 0) + 1;
          if (key == 'soup' || key == 'casserole') {
            if (n > 1) dishes++;
          } else if (n > 2) {
            staples++;
          }
        }
      }
      return varietyCache[meals] = (dishes: dishes, staples: staples);
    }

    final economical =
        _fixedBudget(profile) &&
        PlanningResources.costRank(profile.resources.costClass) == 0;
    final scoreCache = Expando<double>();
    double evaluate(Map<int, Recipe> meals) {
      var total = 0.0;
      final sides = <String, int>{},
          types = <String, int>{},
          ingredients = <String, int>{};
      var discoveries = 0;
      for (final e in meals.entries) {
        total += baseScores[e.key]![e.value.id]!;
        if (!profile.cooked.contains(e.value.id)) discoveries++;
        final side = e.value.primarySide;
        if (side != null && side != 'none') {
          sides[side] = (sides[side] ?? 0) + 1;
        }
        final type = e.value.dishType;
        if (type != null) types[type] = (types[type] ?? 0) + 1;
        for (final i
            in e.value.ingredients.map((i) => i.ingredientId).toSet()) {
          ingredients[i] = (ingredients[i] ?? 0) + 1;
        }
        for (final other in meals.entries.where(
          (o) =>
              o.key < e.key &&
              (calendarDay(days[e.key]!.date) - calendarDay(days[o.key]!.date))
                      .abs() ==
                  1,
        )) {
          if (side != null &&
              side != 'none' &&
              side == other.value.primarySide) {
            total -= 12;
          }
          if (e.value.mainIngredient != null &&
              e.value.mainIngredient == other.value.mainIngredient) {
            total -= 10;
          }
        }
      }
      for (final n in [...sides.values, ...types.values]) {
        if (n > 2) total -= (n - 2) * 18;
      }
      total += ingredients.values.where((n) => n == 2).length.clamp(0, 4) * 2;
      final target = days.length < 2 ? days.length : 2;
      total -= (discoveries - target).abs() * 4;
      if (profile.resources.hasStock) {
        final stockScores = profile.resources.pantryScores(meals, {
          for (final d in days.entries) d.key: (d.value.date, d.value.servings),
        });
        final denominator =
            90 + (profile.resources.hasBudget ? 10 : 0) + _offerWeight(profile);
        total += stockScores.values.fold<double>(
          0,
          (sum, s) => sum + (s - 50) * 15 / denominator,
        );
      }
      if (useBons && meals.isNotEmpty) {
        final quote = profile.resources.bonQuote(meals, schedule);
        final fraction = quote.cents / (budget * 100);
        if (fraction > 1) {
          total -= meals.length * (18 + 20 * (fraction - 1).clamp(0, 2));
        } else if (quote.complete) {
          total += meals.length * (8 + 4 * (1 - fraction));
        }
      }
      if (profile.offers?.available == true) {
        final cart = profile.offers!.quote(meals, {
          for (final d in days.entries) d.key: (d.value.date, d.value.servings),
        });
        final priceFactor = _fixedBudget(profile) ? 1.0 : 0.2;
        total += cart.reuseScore * priceFactor;
        if (profile.offers!.usesCatalog) {
          total +=
              (cart.costScore(budget: profile.offers!.budget) - 50) *
              .2 *
              priceFactor *
              meals.length;
        }
      }
      return total;
    }

    double value(Map<int, Recipe> meals) =>
        scoreCache[meals] ??= evaluate(meals);

    String signature(Map<int, Recipe> m) =>
        (m.keys.toList()..sort()).map((k) => '$k:${m[k]!.id}').join('|');
    int tie(Map<int, Recipe> m) =>
        signature(m).codeUnits
            .fold(seed & 0x7fffffff, (a, b) => (a * 31 + b) & 0x7fffffff);
    for (final day in order) {
      final next = <Map<int, Recipe>>[];
      for (final partial in beam) {
        for (final r in candidates[day]!) {
          if (partial.values.any(
            (v) => v.originIds.intersection(r.originIds).isNotEmpty,
          )) {
            continue;
          }
          next.add({...partial, day: r});
        }
        next.add({
          ...partial,
        }); // Keep a valid partial plan if constraints exhaust the pool.
      }
      next.sort((a, b) {
        final count = b.length.compareTo(a.length);
        if (count != 0) return count;
        final va = variety(a), vb = variety(b);
        final dishes = va.dishes.compareTo(vb.dishes);
        if (dishes != 0) return dishes;
        if (!economical && va.staples != vb.staples) {
          return va.staples.compareTo(vb.staples);
        }
        final s = (value(b) - 25 * vb.staples).compareTo(
          value(a) - 25 * va.staples,
        );
        if (s != 0) return s;
        for (final day in days.keys.toList()..sort()) {
          if (a.containsKey(day) != b.containsKey(day)) {
            return a.containsKey(day) ? -1 : 1;
          }
        }
        return tie(a).compareTo(tie(b));
      });
      beam = next.take(beamWidth).toList();
    }
    final best = beam.first;
    final repeatBlockedRecipes = allowRepeats
        ? 0
        : <String>{
            for (final key in days.keys.where((key) => !best.containsKey(key)))
              for (final recipe in candidatesFor(key, true))
                if (repeats(recipe, days[key]!.date, history) &&
                    !best.values.any(
                      (used) => used.originIds
                          .intersection(recipe.originIds)
                          .isNotEmpty,
                    ))
                  recipe.id,
          }.length;
    final warnings = <String>[];
    if (variety(best).dishes > 0) {
      warnings.add(
        'Diese Woche gibt es mehr als eine Suppe oder mehr als einen Auflauf. Du kannst einzelne Gerichte tauschen.',
      );
    }
    final offerCart = profile.offers?.quote(best, {
      for (final day in days.entries)
        day.key: (day.value.date, day.value.servings),
    });
    if (profile.offers != null && !profile.offers!.available) {
      warnings.add(
        profile.offers!.usesCatalog
            ? 'Für deine Filiale und Einkaufsart fehlen frische Katalogpreise. Produktkatalog und Zutatenzuordnungen prüfen. Der Vorschlag nutzt die übrigen Vorgaben.'
            : 'Für deinen Einkaufstag liegen keine frischen, gültigen REWE-Angebote des gewählten Marktes vor. Der Vorschlag wurde ohne Angebotsbevorzugung erstellt.',
      );
    }
    if (profile.diners.isNotEmpty &&
        !profile.diners.any((d) => d.participates)) {
      warnings.add(
        'Keine mitessende Person ausgewählt. Bitte die Auswahl im Haushalt prüfen.',
      );
    }
    final unknownDiners = profile.diners
        .where(
          (d) =>
              days.values.any(
                (day) => dinersForDay(
                  day,
                  profile,
                ).any((active) => active.id == d.id),
              ) &&
              !d.rulesKnown,
        )
        .toList();
    if (unknownDiners.isNotEmpty) {
      warnings.add(
        'Für ${unknownDiners.map((d) => d.name).join(', ')} fehlen bestätigte Ernährungsregeln. Bitte die Angaben im Haushalt ergänzen.',
      );
    }
    final stockScores = profile.resources.pantryScores(best, {
      for (final d in days.entries) d.key: (d.value.date, d.value.servings),
    });
    final bonQuote = useBons && best.isNotEmpty
        ? profile.resources.bonQuote(best, schedule)
        : null;
    if (bonQuote != null) {
      final cost = (bonQuote.cents / 100)
          .toStringAsFixed(2)
          .replaceAll('.', ',');
      final limit = budget!.toStringAsFixed(2).replaceAll('.', ',');
      final over = bonQuote.cents > budget * 100;
      warnings.add(
        'Bonprognose für den Vorschlag · ${bonQuote.complete ? "geschätzt" : "bekannte Teilsumme"} $cost € bei $limit € Planbudget. ${over ? "Das Budget wird voraussichtlich überschritten." : ""}${bonQuote.complete ? "" : " Preise fehlen, daher ist die Gesamtsumme offen."}'
            .trim(),
      );
    }
    final knownCosts = {
      for (final e in best.entries)
        if (profile.resources.estimatedCost(e.value, days[e.key]!.servings) !=
            null)
          e.key: profile.resources.estimatedCost(
            e.value,
            days[e.key]!.servings,
          )!,
    };
    if (profile.resources.hasBudget && profile.offers?.usesCatalog != true) {
      if (knownCosts.isNotEmpty) {
        final total = knownCosts.values.fold<double>(0, (a, b) => a + b);
        warnings.add(
          'Eigene Kostenschätzungen: ${total.toStringAsFixed(2).replaceAll('.', ',')} € für ${knownCosts.length} von ${best.length} Gerichten. Keine Live-Preise oder Packungskosten.',
        );
        if (profile.resources.budget != null &&
            total > profile.resources.budget!) {
          warnings.add(
            'Schon die bekannten Kostenschätzungen überschreiten dein Planbudget.',
          );
        }
      }
      if (bonQuote == null &&
          knownCosts.length < best.length &&
          profile.resources.budget != null) {
        warnings.add(
          'Das Planbudget lässt sich wegen fehlender Kostenschätzungen nicht vollständig prüfen. Fehlende Kosten werden neutral bewertet.',
        );
      }
    }
    if (best.values.any((r) => r.primarySide == null || r.dishType == null)) {
      warnings.add(
        'Bei einigen Rezepten fehlen geprüfte Angaben zu Hauptbeilage oder Gerichtsart. Die Abwechslung lässt sich dort nur teilweise prüfen.',
      );
    }
    if (best.length < days.length) {
      warnings.add(
        'Für ${days.length - best.length} Tage fehlen passende Rezepte.${repeatBlockedRecipes > 0 ? ' Geeignete Gerichte liegen noch in der 30-Tage-Pause.' : ' Ausschlüsse, Kochzeit oder fehlende geeignete Rezepte begrenzen die Auswahl.'}',
      );
    }
    final sides = <String, int>{};
    for (final r in best.values) {
      if (r.primarySide != null && r.primarySide != 'none') {
        sides[r.primarySide!] = (sides[r.primarySide!] ?? 0) + 1;
      }
    }
    if (sides.values.any((n) => n > 2)) {
      warnings.add('Eine Hauptbeilage kommt häufiger als zweimal vor.');
    }
    final types = <String, int>{};
    for (final r in best.values) {
      if (r.dishType != null) {
        types[r.dishType!] = (types[r.dishType!] ?? 0) + 1;
      }
    }
    if (types.values.any((n) => n > 2)) {
      warnings.add('Eine Gerichtsart kommt häufiger als zweimal vor.');
    }
    var adjacentSide = false, adjacentMain = false;
    for (final e in best.entries) {
      for (final other in best.entries.where(
        (o) =>
            o.key < e.key &&
            (calendarDay(days[e.key]!.date) - calendarDay(days[o.key]!.date))
                    .abs() ==
                1,
      )) {
        if (e.value.primarySide != null &&
            e.value.primarySide != 'none' &&
            e.value.primarySide == other.value.primarySide) {
          adjacentSide = true;
        }
        if (e.value.mainIngredient != null &&
            e.value.mainIngredient == other.value.mainIngredient) {
          adjacentMain = true;
        }
      }
      if (fixed.containsKey(e.key) &&
          !eligible(
            e.value,
            days[e.key]!,
            profile,
            history,
            allowRepeats: true,
          )) {
        warnings.add(
          'Das fixierte Gericht „${e.value.name}“ steht im Konflikt mit aktuellen Vorgaben oder ist nicht verlässlich geprüft. Bitte selbst prüfen oder austauschen.',
        );
      }
    }
    if (adjacentSide) {
      warnings.add('An Folgetagen wiederholt sich eine Hauptbeilage.');
    }
    if (adjacentMain) {
      warnings.add('An Folgetagen wiederholt sich eine dominante Hauptzutat.');
    }
    final newCount = best.values
        .where((r) => !profile.cooked.contains(r.id))
        .length;
    final targetNew = days.length < 2 ? days.length : 2;
    if (newCount != targetNew) {
      warnings.add(
        '$newCount statt $targetNew bisher nicht als gekocht erfasste Gerichte im Vorschlag.',
      );
    }
    return PlannerResult(
      best,
      {
        for (final e in best.entries)
          e.key: [
            if (profile.ratings[e.value.id] != null)
              'Deine Bewertung: ${profile.ratings[e.value.id]} Sterne',
            if (profile.favorites.contains(e.value.id)) 'Dein Favorit',
            if (profile.offers?.recipeOfferNames(
                  e.value,
                  days[e.key]!.date,
                  days[e.key]!.servings,
                )
                case final names?)
              if (names.isNotEmpty)
                'REWE-Angebot passt: ${names.take(2).join(', ')}',
            if (!profile.cooked.contains(e.value.id))
              'Bisher nicht als gekocht erfasst',
            if ((stockScores[e.key] ?? 50) > 50)
              'Nutzt mengenmäßig verfügbare Vorräte am Kochtag',
            if (knownCosts.containsKey(e.key))
              'Eigene Kostenschätzung: ${knownCosts[e.key]!.toStringAsFixed(2).replaceAll('.', ',')} €',
            if (profile.resources.costClass != null &&
                PlanningResources.costRank(e.value.costClass) != null)
              'Kostenklasse bei der Auswahl berücksichtigt',
            if (eligible(
              e.value,
              days[e.key]!,
              profile,
              history,
              allowRepeats: true,
            ))
              'Passt zur Kochzeit und zu deinen festen Regeln'
            else
              'Fixiertes Gericht: aktuelle Vorgaben bitte prüfen',
          ],
      },
      warnings,
      seed,
      offerCart: offerCart,
      repeatBlockedRecipes: repeatBlockedRecipes,
    );
  }
}
