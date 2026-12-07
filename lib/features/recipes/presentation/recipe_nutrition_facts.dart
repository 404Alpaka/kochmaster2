import 'package:material_ui/material_ui.dart';

import '../domain/recipe.dart';

class RecipeNutritionFacts extends StatelessWidget {
  const RecipeNutritionFacts({super.key, required this.recipe});
  final Recipe recipe;

  @override
  Widget build(BuildContext context) {
    final values = <(String, double?, String)>[
      ('Energie', recipe.caloriesPerServing, 'kcal'),
      ('Eiweiß', recipe.proteinPerServing, 'g'),
      ('Kohlenhydrate', recipe.carbsPerServing, 'g'),
      ('Fett', recipe.fatPerServing, 'g'),
    ];
    if (values.every((value) => value.$2 == null)) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              recipe.nutritionIsEstimated
                  ? 'Nährwerte pro Portion · geschätzt'
                  : 'Nährwerte pro Portion',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 20,
              runSpacing: 10,
              children: [
                for (final (label, amount, unit) in values)
                  if (amount != null && amount.isFinite && amount >= 0)
                    Text(
                      '$label: ${amount.toStringAsFixed(unit == 'kcal' ? 0 : 1).replaceAll('.', ',')} $unit',
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
