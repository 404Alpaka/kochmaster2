import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../meal_planning/domain/meal_alternatives.dart';
import '../../../core/quantities.dart';
import '../domain/ingredient_amounts.dart';
import '../domain/ingredient_substitutions.dart';
import '../domain/recipe.dart';

class IngredientReplacementPage extends StatefulWidget {
  const IngredientReplacementPage({
    super.key,
    required this.recipe,
    required this.portions,
    required this.stock,
    this.updatesShopping = false,
    required this.allows,
  });
  final Recipe recipe;
  final int portions;
  final MealStock stock;
  final bool updatesShopping;
  final bool Function(Recipe) allows;

  @override
  State<IngredientReplacementPage> createState() =>
      _IngredientReplacementPageState();
}

class _IngredientReplacementPageState extends State<IngredientReplacementPage> {
  int ingredientIndex = 0;
  IngredientSubstitution? selected;

  @override
  Widget build(BuildContext context) {
    final ingredients = mergeIngredientAmounts(widget.recipe.ingredients);
    final ingredient = ingredients[ingredientIndex];
    const service = IngredientSubstitutions();
    final options = service
        .suggestions(
          recipe: widget.recipe,
          ingredient: ingredient,
          knownIngredients: widget.stock.ingredients,
        )
        .where((option) => widget.allows(service.apply(widget.recipe, option)))
        .toList();
    double requiredAmount(IngredientSubstitution option) =>
        option.replacement.quantity * widget.portions / widget.recipe.servings;
    IngredientAmount totalDemand(IngredientSubstitution option) {
      final adjusted = service.apply(widget.recipe, option);
      final total = mergeIngredientAmounts(adjusted.ingredients).firstWhere(
        (i) =>
            i.ingredientId == option.replacement.ingredientId &&
            i.unit == option.replacement.unit,
      );
      return IngredientAmount(
        total.ingredientId,
        total.name,
        total.quantity * widget.portions / widget.recipe.servings,
        total.unit,
      );
    }

    options.sort((a, b) {
      final availableA = widget.stock.covers(totalDemand(a));
      final availableB = widget.stock.covers(totalDemand(b));
      if (availableA != availableB) return availableA ? -1 : 1;
      return a.replacement.name.compareTo(b.replacement.name);
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Zutat sinnvoll ersetzen')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            widget.recipe.name,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Passende Alternativen für ${widget.portions} Portionen mit Hinweisen zur Zubereitung.',
          ),
          const SizedBox(height: 12),
          Text(
            widget.updatesShopping
                ? 'Der Tausch gilt für dieses geplante Gericht. Die Einkaufsliste wird dafür angepasst.'
                : 'Der Tausch gilt für diese Rezeptansicht. Du kannst das angepasste Rezept anschließend einplanen.',
          ),
          const SizedBox(height: 24),
          DropdownButtonFormField<int>(
            borderRadius: BorderRadius.circular(18),
            initialValue: ingredientIndex,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Welche Zutat möchtest du ersetzen?',
            ),
            items: [
              for (var index = 0; index < ingredients.length; index++)
                DropdownMenuItem(
                  value: index,
                  child: Text(ingredients[index].name),
                ),
            ],
            onChanged: (value) => setState(() {
              ingredientIndex = value!;
              selected = null;
            }),
          ),
          const SizedBox(height: 20),
          if (options.isEmpty)
            const Text(
              'Für diese Zutat gibt es unter deinen Ernährungsvorgaben noch keinen passenden Tauschvorschlag. Wähle eine andere Zutat.',
            ),
          for (final option in options)
            Card(
              child: ListTile(
                key: ValueKey(
                  'ingredient-alternative-${option.replacement.ingredientId}',
                ),
                isThreeLine: true,
                title: Text(
                  '${quantityLabel(requiredAmount(option), option.replacement.unit)} ${option.replacement.name}',
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${quantityLabel(widget.stock.available(totalDemand(option)), totalDemand(option).unit)} frei verfügbar · ${widget.stock.covers(totalDemand(option)) ? 'reicht für das Gericht' : 'Menge reicht noch nicht'}\n${option.hint}',
                  ),
                ),
                trailing: Icon(
                  selected?.replacement.ingredientId ==
                          option.replacement.ingredientId
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: AppColors.sage,
                ),
                onTap: () => setState(() => selected = option),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton.icon(
          key: const ValueKey('confirm-ingredient-replacement'),
          onPressed: selected == null
              ? null
              : () => Navigator.pop(
                  context,
                  service.apply(widget.recipe, selected!),
                ),
          icon: const Icon(Icons.check),
          label: const Text('Zutat ersetzen'),
        ),
      ),
    );
  }
}
