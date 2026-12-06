import 'package:material_ui/material_ui.dart';

import '../domain/recipe_quality.dart';

class RecipeQualityPanel extends StatelessWidget {
  const RecipeQualityPanel({super.key, required this.report});
  final RecipeQualityReport report;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            report.issues.isEmpty
                ? 'Keine Prüfhinweise'
                : 'Rezeptprüfung · ${report.issues.length} Hinweise',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (report.issues.isEmpty)
            const Text(
              'Mengen und Zubereitung sind ausgefüllt. Inhalt und Ernährungsangaben vor der Veröffentlichung prüfen.',
            ),
          for (final issue in report.issues)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                issue.message,
                style: TextStyle(
                  color: issue.blocking
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
