import '../../recipes/domain/recipe.dart';

/// Explicit references take priority. For older recipes, only complete ingredient
/// names are matched; a partial word such as "Reis" in "Reisessig" is not enough.
List<IngredientAmount> ingredientsForCookingStep(
  Recipe recipe,
  String step, {
  required int portions,
}) {
  final references = RegExp(r'\{\{ingredient:([^}]+)\}\}')
      .allMatches(step)
      .map((match) => match[1])
      .toSet();
  final plainText = step.replaceAll(RegExp(r'\{\{ingredient:[^}]+\}\}'), ' ');
  final factor = portions / recipe.servings;
  return [
    for (final item in recipe.instructionIngredients)
      if (references.contains(item.referenceKey) ||
          ((references.isEmpty || recipe.householdVariants.isEmpty) &&
              item.name.trim().isNotEmpty &&
              RegExp(
                '(^|[^a-zäöüß])${RegExp.escape(item.name.trim())}(?=\$|[^a-zäöüß])',
                caseSensitive: false,
              ).hasMatch(plainText)))
        IngredientAmount(
          item.ingredientId,
          item.name,
          item.quantity * factor,
          item.unit,
          stepKey: item.stepKey,
        ),
  ];
}

/// Suggest a duration only when the step contains one unambiguous time span.
/// With several separate times, the cook chooses a timer explicitly.
int? suggestedCookingSeconds(String step) {
  final matches = RegExp(
    r'(\d+(?:[,.]\d+)?)(?:\s*(?:[-–—]|bis)\s*(\d+(?:[,.]\d+)?))?\s*(Stunden?|Std\.?|Minuten?|Min\.?|Sekunden?|Sek\.?)\b',
    caseSensitive: false,
  ).allMatches(step).toList();
  if (matches.length != 1) return null;
  final match = matches.single;
  final amount = double.tryParse((match[2] ?? match[1]!).replaceAll(',', '.'));
  if (amount == null || amount <= 0) return null;
  final unit = match[3]!.toLowerCase();
  final seconds =
      (amount *
              (unit.startsWith('st')
                  ? 3600
                  : unit.startsWith('m')
                  ? 60
                  : 1))
          .round();
  return seconds > 0 && seconds <= 24 * 3600 ? seconds : null;
}
