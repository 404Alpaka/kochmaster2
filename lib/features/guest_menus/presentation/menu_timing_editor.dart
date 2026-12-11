import 'package:material_ui/material_ui.dart';

import '../domain/menu_event.dart';
import '../domain/menu_timing.dart';

Future<MenuCourseTiming?> editMenuTiming(
  BuildContext context,
  MenuEvent event,
  MenuCourse course,
) async {
  final old = course.timing;
  final first =
      (event.courses.map((c) => c.type.index).toList()..sort()).first ==
      course.type.index;
  final values = [
    old?.preparationMinutes?.toString() ?? '',
    old?.cookingMinutes?.toString() ?? '',
    old?.restingMinutes?.toString() ?? '',
    old?.servingOffsetMinutes?.toString() ?? (first ? '0' : ''),
    old?.preparationNote ?? '',
  ];
  var source = old?.heatSource ?? MenuHeatSource.none;
  var attention = old?.cookingNeedsAttention ?? true;
  var previousDay = old?.preparationPreviousDay ?? false;
  var confirmed = old?.appliesTo(course.recipe, course.portions) ?? false;
  final form = GlobalKey<FormState>();
  String? error;
  return showDialog<MenuCourseTiming>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text('Zeitangaben · ${course.type.label}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${course.recipe.name} · ${course.portions.toString().replaceFirst(RegExp(r'\.0$'), '')} Portionen',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Trage geprüfte Zeiten für diese Menge ein. Leer bedeutet unbekannt; 0 bedeutet ausdrücklich keine Zeit für diese Phase.',
                  ),
                  for (var index = 0; index < 4; index++)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: TextFormField(
                        key: ValueKey(
                          [
                            'time-preparation',
                            'time-cooking',
                            'time-resting',
                            'time-serving-offset',
                          ][index],
                        ),
                        initialValue: values[index],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: [
                            'Vorbereitung (Min.)',
                            'Garen (Min.)',
                            'Ruhen / Abkühlen (Min.)',
                            'Servieren: Minuten nach ${event.timeLabel} Uhr',
                          ][index],
                        ),
                        onChanged: (v) => update(() {
                          values[index] = v;
                          confirmed = false;
                          error = null;
                        }),
                        validator: (value) {
                          if (value!.trim().isEmpty) return null;
                          final number = int.tryParse(value.trim());
                          return number == null || number < 0 || number > 1440
                              ? 'Bitte ganze Minuten von 0 bis 1.440 eingeben.'
                              : null;
                        },
                      ),
                    ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<MenuHeatSource>(
                    borderRadius: BorderRadius.circular(18),
                    initialValue: source,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Beim Garen benötigt',
                    ),
                    items: [
                      for (final value in MenuHeatSource.values)
                        DropdownMenuItem(
                          value: value,
                          child: Text(value.label),
                        ),
                    ],
                    onChanged: (v) => update(() {
                      source = v!;
                      confirmed = false;
                    }),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Die Garzeit braucht meine Aufmerksamkeit',
                    ),
                    subtitle: const Text(
                      'Zum Beispiel für Rühren oder Braten. Diese Zeit belegt eine helfende Person.',
                    ),
                    value: attention,
                    onChanged: (v) => update(() {
                      attention = v == true;
                      confirmed = false;
                    }),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Vorbereitung am Vortag einplanen'),
                    subtitle: const Text(
                      'Nur auswählen, wenn dies für das Rezept ausdrücklich vorgesehen ist.',
                    ),
                    value: previousDay,
                    onChanged: (v) => update(() {
                      previousDay = v == true;
                      confirmed = false;
                    }),
                  ),
                  TextFormField(
                    key: const ValueKey('time-preparation-note'),
                    initialValue: values[4],
                    maxLength: 500,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Vorbereitungshinweis',
                      hintText: 'Welche Arbeit kannst du vorab erledigen?',
                    ),
                    onChanged: (v) => update(() {
                      values[4] = v;
                      confirmed = false;
                      error = null;
                    }),
                  ),
                  CheckboxListTile(
                    key: const ValueKey('time-confirmed'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Zeiten und Vorbereitung für diese Portionen geprüft',
                    ),
                    value: confirmed,
                    onChanged: (v) => update(() => confirmed = v == true),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            key: const ValueKey('save-menu-timing'),
            onPressed: () {
              if (!form.currentState!.validate()) return;
              final timing = MenuCourseTiming(
                recipeSignature: menuRecipeSignature(course.recipe),
                portions: course.portions,
                preparationMinutes: int.tryParse(values[0].trim()),
                cookingMinutes: int.tryParse(values[1].trim()),
                restingMinutes: int.tryParse(values[2].trim()),
                servingOffsetMinutes: int.tryParse(values[3].trim()),
                preparationNote: values[4].trim(),
                preparationPreviousDay: previousDay,
                heatSource: source,
                cookingNeedsAttention: attention,
                confirmed: confirmed,
              );
              final problem = timing.validation();
              if (problem != null) {
                update(() => error = problem);
                return;
              }
              Navigator.pop(context, timing);
            },
            child: const Text('Zeitangaben speichern'),
          ),
        ],
      ),
    ),
  );
}
