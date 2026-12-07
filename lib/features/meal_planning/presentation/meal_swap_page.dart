import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/quantities.dart';
import '../domain/meal_alternatives.dart';

class MealSwapPage extends StatefulWidget {
  const MealSwapPage({
    super.key,
    required this.currentName,
    required this.portions,
    required this.alternatives,
  });
  final String currentName;
  final int portions;
  final List<MealAlternative> alternatives;

  @override
  State<MealSwapPage> createState() => _MealSwapPageState();
}

class _MealSwapPageState extends State<MealSwapPage> {
  MealAlternative? selected;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Heute doch etwas anderes')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Was passt zu deinem Einkauf?',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 10),
        Text(
          'Ersetze ${widget.currentName} für ${widget.portions} Portionen. Deine Einkaufsliste und alle Häkchen bleiben erhalten.',
        ),
        const SizedBox(height: 12),
        const Text(
          'Zutaten für die übrigen ungekochten Wochengerichte und Menüs bleiben reserviert.',
        ),
        const SizedBox(height: 20),
        if (widget.alternatives.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.kitchen_outlined, color: AppColors.sage, size: 32),
                  SizedBox(height: 12),
                  Text(
                    'Gerade passt kein anderes Rezept',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Hake bereits eingekaufte Zutaten in der Einkaufsliste ab oder ergänze deinen Vorrat mit Mengen. Für diese Portionen reicht der verfügbare Bestand aktuell für keine passende Alternative.',
                  ),
                ],
              ),
            ),
          ),
        for (final option in widget.alternatives)
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: selected == option ? AppColors.sage : Colors.transparent,
                width: 2,
              ),
            ),
            child: InkWell(
              key: ValueKey('meal-alternative-${option.recipe.id}'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() => selected = option),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            option.recipe.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Icon(
                          selected == option
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: AppColors.sage,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${option.recipe.minutes} Min. · ${widget.portions} Portionen',
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Kein zusätzlicher Einkauf',
                      style: TextStyle(
                        color: AppColors.sage,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (option.substitutions.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        option.substitutions
                            .map(
                              (s) =>
                                  '${s.replacement.name} statt ${s.original.name}',
                            )
                            .join(' · '),
                      ),
                    ],
                    if (selected == option) ...[
                      const Divider(height: 24),
                      const Text(
                        'Das verwendest du',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      for (final ingredient in option.recipe.ingredients)
                        Text(
                          '${quantityLabel(ingredient.quantity * widget.portions / option.recipe.servings, ingredient.unit)} ${ingredient.name}',
                        ),
                      for (final change in option.substitutions) ...[
                        const SizedBox(height: 8),
                        Text(change.hint),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(16),
      child: FilledButton.icon(
        key: const ValueKey('confirm-meal-swap'),
        onPressed: selected == null
            ? null
            : () => Navigator.pop(context, selected),
        icon: const Icon(Icons.swap_horiz),
        label: const Text('Gericht tauschen · Einkauf behalten'),
      ),
    ),
  );
}
