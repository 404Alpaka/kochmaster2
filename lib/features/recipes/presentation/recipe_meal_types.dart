import 'package:material_ui/material_ui.dart';

import '../domain/recipe.dart';

class RecipeMealTypes extends StatelessWidget {
  const RecipeMealTypes({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final Set<String> value;
  final ValueChanged<Set<String>> onChanged;
  @override
  Widget build(BuildContext context) => FormField<Set<String>>(
    initialValue: value,
    validator: (_) => value.isEmpty
        ? 'Bitte mindestens eine passende Mahlzeit auswählen.'
        : null,
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Passende Mahlzeiten',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        const Text(
          'Der Wochenplan schlägt nur Rezepte für Abendessen / Abendbrot vor.',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final e in recipeMealTypeLabels.entries)
              FilterChip(
                label: Text(e.value),
                selected: value.contains(e.key),
                onSelected: (selected) {
                  final next = {...value};
                  if (selected) {
                    next.add(e.key);
                  } else {
                    next.remove(e.key);
                  }
                  onChanged(next);
                  field.didChange(next);
                },
              ),
          ],
        ),
        if (field.hasError)
          Text(
            field.errorText!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );
}
