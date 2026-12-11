import 'recipe.dart';
import '../../../core/quantities.dart';

class RecipeQualityIssue {
  const RecipeQualityIssue(this.code, this.message, {this.blocking = false});
  final String code, message;
  final bool blocking;
}

class RecipeQualityReport {
  const RecipeQualityReport(this.issues);
  final List<RecipeQualityIssue> issues;
  bool get hasBlockingIssues => issues.any((issue) => issue.blocking);
}

RecipeQualityReport inspectRecipeQuality(
  Recipe recipe, {
  bool includeFeatureHints = false,
}) {
  final issues = <RecipeQualityIssue>[];
  if (recipe.name.trim().isEmpty) {
    issues.add(
      const RecipeQualityIssue('name', 'Ein Rezeptname fehlt.', blocking: true),
    );
  }
  if (recipe.servings < 1 || recipe.minutes < 1) {
    issues.add(
      const RecipeQualityIssue(
        'base',
        'Portionen und Zubereitungszeit müssen größer als null sein.',
        blocking: true,
      ),
    );
  }
  if (validateActiveMinutes(recipe.activeMinutes?.toString(), recipe.minutes) !=
      null) {
    issues.add(
      const RecipeQualityIssue(
        'active_time',
        'Die aktive Arbeitszeit muss zwischen 0 und der Gesamtzeit liegen.',
        blocking: true,
      ),
    );
  }
  if (recipe.ingredients.isEmpty) {
    issues.add(
      const RecipeQualityIssue(
        'ingredients',
        'Die Zutatenliste fehlt.',
        blocking: true,
      ),
    );
  }
  final seen = <String>{};
  final referenceKeys = <String>{};
  for (final item in recipe.ingredients) {
    if (item.ingredientId.trim().isEmpty ||
        item.name.trim().isEmpty ||
        item.unit.trim().isEmpty ||
        !item.quantity.isFinite ||
        item.quantity <= 0) {
      issues.add(
        RecipeQualityIssue(
          'amount',
          'Bei ${item.name.trim().isEmpty ? 'einer Zutat' : item.name} fehlen ein gültiger Name, eine positive Menge oder die Einheit.',
          blocking: true,
        ),
      );
    }
    if (item.referenceKey.trim().isEmpty ||
        !referenceKeys.add(item.referenceKey)) {
      issues.add(
        const RecipeQualityIssue(
          'ingredient_reference',
          'Zutaten brauchen eindeutige Verknüpfungen für die Mengen in den Kochschritten.',
          blocking: true,
        ),
      );
    }
    if (!seen.add('${item.ingredientId}|${item.unit}')) {
      issues.add(
        RecipeQualityIssue(
          'duplicate',
          '${item.name} steht mehrfach mit derselben Einheit in der Zutatenliste. Mengen und Verwendung prüfen.',
        ),
      );
    }
  }
  if (recipe.steps.isEmpty ||
      recipe.steps.every((step) => step.trim().isEmpty)) {
    issues.add(
      const RecipeQualityIssue(
        'steps',
        'Die Zubereitungsschritte fehlen.',
        blocking: true,
      ),
    );
  }
  if (recipe.steps.any((step) => step.trim().isEmpty)) {
    issues.add(
      const RecipeQualityIssue(
        'empty_step',
        'Ein Zubereitungsschritt ist leer.',
        blocking: true,
      ),
    );
  }
  final references = recipe.instructionIngredients
      .map((item) => item.referenceKey)
      .toSet();
  for (final step in recipe.steps) {
    if (step.contains('[Zutat entfernt]') ||
        RegExp(r'\{\{ingredient:([^}]+)\}\}')
            .allMatches(step)
            .any((match) => !references.contains(match[1]))) {
      issues.add(
        const RecipeQualityIssue(
          'reference',
          'Eine Zutat in der Zubereitung ist nicht mehr mit der Zutatenliste verknüpft.',
          blocking: true,
        ),
      );
      break;
    }
  }
  if (recipe.steps.length == 1 &&
      RegExp(
        r'^(zubereiten|kochen|garen|vermischen|fertig)[.!\s]*$',
        caseSensitive: false,
      ).hasMatch(recipe.steps.single.trim())) {
    issues.add(
      const RecipeQualityIssue(
        'short_steps',
        'Die Zubereitung ist sehr knapp. Reihenfolge, Garzeit und wichtige Handgriffe ergänzen.',
      ),
    );
  }
  final ingredients = recipe.ingredients
      .map((item) => item.name.toLowerCase())
      .join(' ');
  for (final entry in const <String, String>{
    'Hähnchen': r'\b(hähnchen|haehnchen|huhn|chicken)',
    'Thunfisch': r'\bthunfisch',
    'Lachs': r'\blachs',
    'Rindfleisch': r'\brind',
    'Schweinefleisch': r'\bschwein',
    'Tofu': r'\b(?:natur|räucher|raeucher|seiden)?tofu\b',
  }.entries) {
    final pattern = RegExp(entry.value, caseSensitive: false);
    if (pattern.hasMatch(recipe.name) && !pattern.hasMatch(ingredients)) {
      issues.add(
        RecipeQualityIssue(
          'title_ingredient',
          'Im Rezeptnamen steht ${entry.key}. Bitte prüfen, ob diese Zutat in der Zutatenliste fehlt.',
        ),
      );
    }
  }
  final dietIngredients = recipe.ingredients
      .map(
        (item) => item.name.toLowerCase().replaceAll(
          RegExp(r'\bohne\s+(?:ei(?:er)?|milch|butter)\b'),
          '',
        ),
      )
      .join(' ');
  if ((recipe.verifiedDiets?.contains('Vegan') ?? false) &&
      RegExp(
        r'\b(hähnchen|haehnchen|rind|schwein|lachs|thunfisch|butter|kuhmilch|ei\b|eier\b)',
      ).hasMatch(dietIngredients)) {
    issues.add(
      const RecipeQualityIssue(
        'diet',
        'Die Angabe „Vegan“ und die Zutatenliste bitte gemeinsam prüfen.',
      ),
    );
  }
  if (includeFeatureHints) {
    final missing = <String, (bool, String)>{
      'categories_missing': (
        recipe.categories.isEmpty,
        'Kategorien fehlen: Kategoriefilter und Vorschläge für Menügänge sind eingeschränkt.',
      ),
      'variety_missing': (
        recipe.primarySide == null || recipe.dishType == null,
        'Hauptbeilage oder Gerichtsart fehlen: Die Wochenplanung kann Abwechslung nur teilweise prüfen.',
      ),
      'active_time_missing': (
        recipe.activeMinutes == null,
        'Aktive Arbeitszeit fehlt: Bei einem Limit für aktive Kochzeit wird dieses Rezept nicht vorgeschlagen.',
      ),
      'allergens_unreviewed': (
        recipe.verifiedAllergens == null,
        'Allergenprüfung fehlt: Mit festen Allergenausschlüssen steht dieses Rezept nicht für automatische Vorschläge zur Verfügung.',
      ),
      'diets_unreviewed': (
        recipe.verifiedDiets == null,
        'Ernährungsprüfung fehlt: Vegetarische oder vegane Planung benötigt bestätigte Angaben.',
      ),
      'cost_class_missing': (
        !const {
          'low',
          'medium',
          'high',
          'günstig',
          'mittel',
          'hoch',
        }.contains(recipe.costClass?.trim().toLowerCase()),
        'Eine nutzbare Kostenklasse fehlt: Ohne eigene Kostenschätzung wird das Rezept beim Budget neutral bewertet.',
      ),
    };
    for (final entry in missing.entries) {
      if (entry.value.$1) {
        issues.add(RecipeQualityIssue(entry.key, entry.value.$2));
      }
    }
    final units = recipe.ingredients
        .where((i) => normalizeQuantity(i.quantity, i.unit) == null)
        .map((i) => i.unit)
        .toSet();
    if (units.isNotEmpty) {
      issues.add(
        RecipeQualityIssue(
          'stock_units',
          'Einheiten ${units.join(', ')} lassen sich nicht für den automatischen Vorratsabgleich umrechnen. Wenn bekannt, g, kg, ml, l oder Stück verwenden.',
        ),
      );
    }
  }
  return RecipeQualityReport(issues);
}
