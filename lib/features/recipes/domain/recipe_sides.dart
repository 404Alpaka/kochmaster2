part of 'recipe.dart';

/// Ingredient quantities use the serving count of the main dish.
class RecipeSide {
  const RecipeSide({
    required this.id,
    required this.label,
    required this.ingredients,
    required this.steps,
    required this.afterStep,
    this.selectedByDefault = false,
    this.activeMinutes = 0,
    this.extraMinutes = 0,
    this.category,
  });

  final String id, label;
  final List<IngredientAmount> ingredients;
  final List<String> steps;
  final int afterStep, activeMinutes, extraMinutes;
  final bool selectedByDefault;
  final String? category;

  factory RecipeSide.fromJson(Map row) => RecipeSide(
    id: row['id'] as String,
    label: row['label'] as String,
    afterStep: row['after_step'] as int,
    steps: List<String>.from(row['steps'] as List),
    selectedByDefault: row['selected_by_default'] == true,
    activeMinutes: row['active_minutes'] as int? ?? 0,
    extraMinutes: row['extra_minutes'] as int? ?? 0,
    category: row['category'] as String?,
    ingredients: [
      for (final item in row['ingredients'] as List)
        IngredientAmount(
          item['ingredient_id'] as String,
          item['name'] as String,
          (item['quantity'] as num).toDouble(),
          item['unit'] as String,
        ),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'after_step': afterStep,
    'steps': steps,
    'selected_by_default': selectedByDefault,
    'active_minutes': activeMinutes,
    'extra_minutes': extraMinutes,
    'category': category,
    'ingredients': [
      for (final i in ingredients)
        {
          'ingredient_id': i.ingredientId,
          'name': i.name,
          'quantity': i.quantity,
          'unit': i.unit,
        },
    ],
  };
}

/// Always start from the unconfigured recipe. Repeated toggles must never
/// accumulate quantities or change the positions of other side dishes.
class RecipeSideOptions {
  const RecipeSideOptions(this.base, this.sides, {this.hint});

  final Recipe base;
  final List<RecipeSide> sides;
  final String? hint;

  factory RecipeSideOptions.fromJson(Map json) {
    final original = Map<String, dynamic>.from(json['base'] as Map);
    if (original.containsKey('side_options')) {
      throw const FormatException('Verschachtelte Beilagenauswahl');
    }
    return RecipeSideOptions(recipeFromSnapshot(original), [
      for (final row in json['sides'] as List) RecipeSide.fromJson(row as Map),
    ], hint: json['hint'] as String?);
  }

  Map<String, dynamic> toJson() => {
    'base': recipeSnapshot(base),
    'sides': sides.map((s) => s.toJson()).toList(),
    'hint': hint,
  };

  Recipe compose([Iterable<String>? ids]) {
    final chosen = sides
        .where((s) => ids?.contains(s.id) ?? s.selectedByDefault)
        .toList();
    final items = <(String, String), IngredientAmount>{};
    for (final item in [
      ...base.ingredients,
      for (final s in chosen) ...s.ingredients,
    ]) {
      final key = (item.ingredientId, item.unit);
      final previous = items[key];
      items[key] = previous == null
          ? item
          : IngredientAmount(
              previous.ingredientId,
              previous.name,
              previous.quantity + item.quantity,
              previous.unit,
              stepKey: previous.stepKey,
            );
    }
    final active = base.activeMinutes == null
        ? null
        : chosen.fold<int>(
            base.activeMinutes!,
            (total, s) => total + s.activeMinutes,
          );
    final minutes = chosen.fold<int>(
      base.minutes,
      (total, s) => total + s.extraMinutes,
    );
    return recipeFromSnapshot({
      ...recipeSnapshot(base),
      'side_options': toJson(),
      'side_dish_ids': [for (final side in chosen) side.id],
      'name': [base.name, ...chosen.map((s) => s.label)].join(' · '),
      'active_minutes': active,
      'minutes': active != null && active > minutes ? active : minutes,
      'categories': {
        ...base.categories,
        for (final s in chosen) ?s.category,
      }.toList(),
      'ingredients': [
        for (final i in items.values)
          {
            'ingredient_id': i.ingredientId,
            'name': i.name,
            'quantity': i.quantity,
            'unit': i.unit,
            'step_key': i.stepKey,
          },
      ],
      'steps': [
        for (int n = 0; n <= base.steps.length; n++) ...[
          if (n > 0) base.steps[n - 1],
          for (final s in chosen)
            if (s.afterStep.clamp(0, base.steps.length) == n) ...s.steps,
        ],
      ],
      // Base-only nutrition and dietary checks cannot certify a combined dish.
      if (chosen.isNotEmpty) ...{
        for (final field in recipeNutritionFields) field: null,
        'verified_allergens': null,
        'verified_diets': null,
      },
    });
  }
}
