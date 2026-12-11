import 'package:material_ui/material_ui.dart';

import '../domain/recipe.dart';

/// Shared by the catalog editor and personal recipe review. Empty values stay
/// unknown; categories never confer reviewed dietary or allergen declarations.
class RecipePlanningFields extends StatelessWidget {
  const RecipePlanningFields({
    super.key,
    required this.values,
    required this.totalMinutes,
    this.activeMinutesText,
    this.onActiveMinutesChanged,
  });

  final Map<String, dynamic> values;
  final int? Function() totalMinutes;
  final String? activeMinutesText;
  final ValueChanged<String>? onActiveMinutesChanged;

  Widget choice(String field, String label, Map<String, String> options) =>
      DropdownButtonFormField<String>(
        borderRadius: BorderRadius.circular(18),
        key: ValueKey('planning-$field'),
        initialValue: values[field] as String?,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem<String>(value: null, child: Text('Unbekannt')),
          for (final entry in options.entries)
            DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          if (values[field] != null && !options.containsKey(values[field]))
            DropdownMenuItem(
              value: values[field] as String,
              child: Text(values[field] as String),
            ),
        ],
        onChanged: (value) => values[field] = value,
      );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      choice('primary_side', 'Primäre Hauptbeilage', const {
        'none': 'Keine Hauptbeilage',
        'rice': 'Reis',
        'pasta': 'Nudeln',
        'potato': 'Kartoffeln',
        'bread': 'Brot',
        'couscous': 'Couscous',
        'bulgur': 'Bulgur',
        'oats': 'Haferflocken',
        'other': 'Andere',
      }),
      for (final field in const {
        'dish_type': 'Gerichtsart',
        'main_ingredient': 'Dominante Hauptzutat',
        'preparation_method': 'Zubereitungsart',
      }.entries)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextFormField(
            key: ValueKey('planning-${field.key}'),
            initialValue: values[field.key] as String? ?? '',
            decoration: InputDecoration(labelText: field.value),
            onChanged: (value) => values[field.key] = value.trim().isEmpty
                ? null
                : value.trim().toLowerCase(),
          ),
        ),
      const SizedBox(height: 12),
      choice('cost_class', 'Grobe Kostenklasse (optional)', const {
        'low': 'Günstig',
        'medium': 'Mittel',
        'high': 'Hoch',
      }),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('planning-active_minutes'),
        initialValue:
            activeMinutesText ?? values['active_minutes']?.toString() ?? '',
        decoration: const InputDecoration(
          labelText: 'Aktive Arbeitszeit in Minuten',
        ),
        keyboardType: TextInputType.number,
        validator: (value) => validateActiveMinutes(value, totalMinutes()),
        onChanged: (value) {
          values['active_minutes'] = int.tryParse(value.trim());
          onActiveMinutesChanged?.call(value);
        },
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('planning-flavors'),
        initialValue: (values['flavors'] as List? ?? []).join(', '),
        decoration: const InputDecoration(
          labelText: 'Geschmacksmerkmale, durch Komma getrennt',
        ),
        onChanged: (value) => values['flavors'] = value
            .split(',')
            .map((item) => item.trim().toLowerCase())
            .where((item) => item.isNotEmpty)
            .toSet()
            .toList(),
      ),
    ],
  );
}
