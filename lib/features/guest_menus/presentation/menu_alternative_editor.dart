import 'package:material_ui/material_ui.dart';

import '../../recipes/domain/recipe.dart';
import '../domain/menu_event.dart';
import 'menu_events_page.dart' show MenuRecipePickerPage, menuPortions;

Future<List<MenuCourse>?> addMenuAlternative(
  BuildContext context,
  MenuEvent event,
  MenuCourse base,
  List<Recipe> catalog,
  bool Function(Recipe, Set<String>) allowed,
) async {
  final people = event.guests
      .where((g) => event.guestsFor(base).contains(g.id))
      .toList();
  final selected = <String>{};
  String? error;
  final targets = await showDialog<Set<String>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text('Alternative · ${base.type.label}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Wer bekommt ein anderes Gericht? Diese Gäste wechseln aus der bisherigen Variante.',
              ),
              for (final guest in people)
                CheckboxListTile(
                  title: Text(guest.name),
                  subtitle: Text(guest.diet),
                  value: selected.contains(guest.id),
                  onChanged: (v) => update(() {
                    v == true
                        ? selected.add(guest.id)
                        : selected.remove(guest.id);
                    error = null;
                  }),
                ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (selected.isEmpty || selected.length == people.length) {
                update(
                  () => error = 'Wähle mindestens einen Gast. Für alle Gäste kannst du das bisherige Rezept ändern.',
                );
                return;
              }
              Navigator.pop(context, {...selected});
            },
            child: const Text('Rezept für diese Gäste wählen'),
          ),
        ],
      ),
    ),
  );
  if (targets == null || !context.mounted) return null;
  final recipe = await Navigator.of(context).push<Recipe>(
    MaterialPageRoute(
      builder: (_) => MenuRecipePickerPage(
        type: base.type,
        catalog: catalog,
        allowed: (r) =>
            allowed(r, targets) &&
            people
                .where((g) => targets.contains(g.id))
                .every((g) => g.allows(r)),
      ),
    ),
  );
  if (recipe == null || !context.mounted) return null;
  var remaining = menuPortions(
    base.portions * (people.length - targets.length) / people.length,
  );
  var alternative = menuPortions(
    base.portions * targets.length / people.length,
  );
  final form = GlobalKey<FormState>();
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Portionen beider Varianten prüfen'),
      content: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${base.recipe.name}: ${people.length - targets.length} Gäste',
              ),
              TextFormField(
                initialValue: remaining,
                key: const ValueKey('alternative-original-portions'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Portionen des bisherigen Gerichts',
                ),
                onChanged: (v) => remaining = v,
                validator: (v) => _portionError(v),
              ),
              const SizedBox(height: 12),
              Text('${recipe.name}: ${targets.length} Gäste'),
              TextFormField(
                initialValue: alternative,
                key: const ValueKey('alternative-new-portions'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Portionen der Alternative',
                ),
                onChanged: (v) => alternative = v,
                validator: (v) => _portionError(v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(context, true);
          },
          child: const Text('Alternative übernehmen'),
        ),
      ],
    ),
  );
  if (accepted != true) return null;
  return [
    for (final course in event.courses)
      if (course.key == base.key)
        base.copyWith(
          portions: double.parse(remaining.replaceAll(',', '.')),
          guestIds: event.guestsFor(base).difference(targets),
        )
      else
        course,
    MenuCourse(
      type: base.type,
      variantId: 'variant-${DateTime.now().microsecondsSinceEpoch}',
      recipe: recipe,
      portions: double.parse(alternative.replaceAll(',', '.')),
      guestIds: targets,
    ),
  ];
}

String? _portionError(String? value) {
  final n = double.tryParse((value ?? '').replaceAll(',', '.'));
  return n == null || !n.isFinite || n <= 0 || n > 120
      ? 'Bitte mehr als 0 und höchstens 120 eingeben.'
      : null;
}
