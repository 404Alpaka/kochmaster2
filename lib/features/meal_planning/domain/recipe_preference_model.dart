import 'dart:math' as math;

import '../../recipes/domain/recipe.dart';

/// A small, local logistic model over ingredient and category features.
/// Refit from explicit feedback so removing a rating also removes its effect.
/// No training data or derived weights are written to shared household data.
class RecipePreferenceModel {
  RecipePreferenceModel.fit(
    Iterable<Recipe> recipes,
    Map<String, int> ratings,
    Set<String> favorites,
  ) {
    final examples = <(Set<String>, double)>[];
    for (final recipe in recipes) {
      final rating = ratings[recipe.id];
      final target = switch (rating) {
        1 => 0.0,
        2 => 0.15,
        5 => 1.0,
        _ when favorites.contains(recipe.id) => 0.95,
        4 => 0.85,
        _ => null,
      };
      if (target == null) continue;
      final features = _features(recipe);
      if (features.isNotEmpty) examples.add((features, target));
    }
    // Batch gradients keep the result independent of recipe display order.
    // Normalize by recipe length and feature frequency to limit common staples.
    final frequencies = <String, int>{};
    for (final (features, _) in examples) {
      for (final key in features) {
        frequencies[key] = (frequencies[key] ?? 0) + 1;
      }
    }
    for (var epoch = 0; epoch < 10 && examples.isNotEmpty; epoch++) {
      final gradients = <String, double>{};
      for (final (features, target) in examples) {
        final error =
            (target - _probability(features)) / math.sqrt(features.length);
        for (final key in features) {
          gradients[key] = (gradients[key] ?? 0) + error;
        }
      }
      for (final entry in gradients.entries) {
        _weights[entry.key] =
            0.95 * (_weights[entry.key] ?? 0) +
            entry.value / frequencies[entry.key]!;
      }
    }
  }

  final _weights = <String, double>{};
  static Set<String> _features(Recipe recipe) => {
    for (final i in recipe.ingredients) 'ingredient:${i.ingredientId}',
    for (final c in recipe.categories) 'category:$c',
  };

  double _probability(Set<String> features) {
    if (features.isEmpty) return 0.5;
    final sum = features.fold<double>(
      0,
      (value, key) => value + (_weights[key] ?? 0),
    );
    return 1 / (1 + math.exp(-sum / math.sqrt(features.length)));
  }

  /// Center at zero: no matching evidence has no influence on ranking.
  int adjustment(Recipe recipe) => _weights.isEmpty
      ? 0
      : ((_probability(_features(recipe)) - 0.5) * 40).round();
}
