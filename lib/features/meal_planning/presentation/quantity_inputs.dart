import 'package:material_ui/material_ui.dart';

import '../../shopping/domain/grocery_catalog.dart';

/// Einheiten als antippbare Pillen statt Freitext.
class UnitChips extends StatelessWidget {
  const UnitChips({
    super.key,
    required this.value,
    required this.onChanged,
    this.units = commonQuantityUnits,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final List<String> units;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final options = [
      ...units,
      if (value.isNotEmpty && !units.contains(value)) value,
    ];
    return Semantics(
      label: 'Einheit',
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final unit in options)
            ChoiceChip(
              label: Text(unit),
              selected: unit == value,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              selectedColor: colors.onSurface,
              labelStyle: TextStyle(
                fontWeight: unit == value ? FontWeight.w600 : FontWeight.w500,
                color: unit == value ? colors.surface : colors.onSurface,
              ),
              onSelected: (_) => onChanged(unit),
            ),
        ],
      ),
    );
  }
}

/// Vorschläge unter dem Produktfeld. Rezeptzutaten tragen ein kleines
/// Besteck-Symbol: Sie werden mit Wochenplan und Einkaufsliste verknüpft.
class ProductSuggestionChips extends StatelessWidget {
  const ProductSuggestionChips({
    super.key,
    required this.suggestions,
    required this.onSelected,
  });

  final List<ProductSuggestion> suggestions;
  final ValueChanged<ProductSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final suggestion in suggestions)
            ActionChip(
              key: ValueKey('product-suggestion-${suggestion.name}'),
              avatar: Icon(
                suggestion.ingredientId != null
                    ? Icons.restaurant_menu
                    : Icons.add,
                size: 16,
                color: suggestion.ingredientId != null
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
              tooltip: suggestion.ingredientId != null
                  ? 'Rezeptzutat: wird mit Plan und Einkauf abgeglichen'
                  : null,
              label: Text(suggestion.name),
              visualDensity: VisualDensity.compact,
              onPressed: () => onSelected(suggestion),
            ),
        ],
      ),
    );
  }
}
