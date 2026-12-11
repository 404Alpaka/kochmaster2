import '../../recipes/domain/recipe.dart';
import '../../meal_planning/domain/pantry_recipe_matcher.dart';
import 'ingredient_vocabulary.dart';
import 'cooking_conversation.dart';
import 'cooking_templates.dart';

class CookingAssistant {
  CookingAssistant({
    required this.catalog,
    required this.allowCatalog,
    required this.allowDraft,
    this.pantry = const [],
    this.favorites = const {},
    CookingRequest? request,
  }) : request = request ?? CookingRequest(),
       vocabulary = IngredientVocabulary(catalog);
  final List<Recipe> catalog;
  final bool Function(Recipe) allowCatalog, allowDraft;
  final List<Map<String, dynamic>> pantry;
  final Set<String> favorites;
  final CookingRequest request;
  final IngredientVocabulary vocabulary;
  List<CookingSuggestion> recent = [];
  CookingSuggestion? focus;
  final _shown = <String>{};

  CookingReply respond(String input) {
    final text = cookingWords(input);
    if (text.isEmpty) {
      return const CookingReply('Welche Zutaten möchtest du verwenden?');
    }
    if (RegExp(r'allerg|laktose|glutenfrei').hasMatch(text)) {
      return const CookingReply(
        'Für feste Allergien und Ernährungsregeln nutze bitte dein Profil. Ich ändere diese Regeln nicht im Chat. Hier kannst du vorhandene oder fehlende Zutaten und Kochwünsche eingrenzen.',
      );
    }
    final before = request.toJson().toString();
    if (RegExp(r'\b(?:neustart|zuruecksetzen)\b|neu anfangen|neues gespraech')
        .hasMatch(text)) {
      request.wanted.clear();
      request.missing.clear();
      request.diet = null;
      request.maxMinutes = null;
      request.usePantry = false;
      focus = null;
      recent = [];
      _shown.clear();
      return const CookingReply(
        'Wir beginnen neu. Welche Zutaten hast du oder worauf hast du Lust?',
      );
    }
    if (RegExp(r'\bnicht (?:mehr )?(?:vegan|vegetarisch)\b').hasMatch(text)) {
      request.diet = null;
    } else if (RegExp(r'\bvegan\b').hasMatch(text)) {
      request.diet = 'Vegan';
    } else if (RegExp(r'\bvegetarisch\b|\bvegetarische[nrs]?\b|\bveggie\b')
        .hasMatch(text)) {
      request.diet = 'Vegetarisch';
    }
    if (text.contains('ernaehrung egal') ||
        text.contains('alle ernaehrungsweisen')) {
      request.diet = null;
    }
    if (text.contains('zeit egal') || text.contains('ohne zeitlimit')) {
      request.maxMinutes = null;
    }
    final time = RegExp(r'\b(\d{1,3})\s*(?:minuten|min|mins)\b')
        .firstMatch(text);
    if (time != null && int.parse(time.group(1)!) > 0) {
      request.maxMinutes = int.parse(time.group(1)!);
    }
    if (text.contains('halbe stunde')) request.maxMinutes = 30;
    if (text.contains('viertelstunde')) request.maxMinutes = 15;
    final portions = RegExp(
      r'\b(\d{1,3})\s*(?:personen|person|portionen|portion|leute)\b',
    ).firstMatch(text);
    if (portions != null) {
      final count = int.parse(portions.group(1)!);
      if (count < 1 || count > 99) {
        return const CookingReply(
          'Für wie viele Personen möchtest du kochen? Bitte nenne eine Zahl zwischen 1 und 99.',
        );
      }
      request.portions = count;
    } else {
      const numbers = {
        'eine': 1,
        'einen': 1,
        'zwei': 2,
        'drei': 3,
        'vier': 4,
        'fuenf': 5,
        'sechs': 6,
      };
      for (final n in numbers.entries) {
        if (RegExp('fuer (?:uns )?${n.key}(?: personen)?(?: |\$)')
            .hasMatch(text)) {
          request.portions = n.value;
        }
      }
    }
    if (text.contains('meinen vorrat') ||
        text.contains('meinem vorrat') ||
        text == 'aus vorrat') {
      request.usePantry = true;
    }
    if (text.contains('ohne vorrat') || text.contains('vorrat ignorieren')) {
      request.usePantry = false;
    }
    final newIdea = RegExp(
      r'neue idee|neue rezeptidee|neues rezept|eigene idee|erfinde|variante|anders zubereiten',
    ).hasMatch(text);
    final more = RegExp(
      r'noch andere|weitere vorschlaege|andere vorschlaege|etwas anderes',
    ).hasMatch(text);
    final refresh = text == 'vorschlaege aktualisieren';
    final knownControl =
        time != null ||
        portions != null ||
        RegExp(
          r'\b(?:vegan|vegetarisch|veggie|vorrat|zeitlimit)\b|zeit egal|halbe stunde|viertelstunde|fuer (?:uns )?(?:eine?n?|zwei|drei|vier|fuenf|sechs)\b',
        ).hasMatch(text);
    if ((newIdea && !text.contains('variante')) || more) focus = null;
    if (RegExp(r'\blieber\b|stattdessen').hasMatch(text) &&
        vocabulary.find(text).isNotEmpty) {
      request.wanted.clear();
      focus = null;
    }
    var negative = false;
    final ingredients = <String>{};
    final clauses = text.split(RegExp(r'\b(?:aber|und|sondern|dafuer)\b'));
    final segments = <String>[];
    for (final clause in clauses) {
      if (RegExp(
        r'\b(?:habe|hab|ist|sind)\b.*\b(?:kein(?:e|en|er|es|em)?|aufgebraucht|ausgegangen)\b',
      ).hasMatch(clause)) {
        segments.add('ohne $clause');
      } else {
        segments.addAll(
          clause.split(RegExp(r'(?=\b(?:ohne|kein(?:e|en|er|es|em)?|mit)\b)')),
        );
      }
    }
    for (final clause in segments) {
      final found = vocabulary.find(clause);
      if (found.isEmpty) continue;
      ingredients.addAll(found);
      if (RegExp(
        r'\bkein(?:e|en|er|es|em)?\b|\bohne\b|\bfehlt\b|\bfehlen\b|nicht mehr|aufgebraucht|ausgegangen',
      ).hasMatch(clause)) {
        negative = true;
      } else if (RegExp(
        r'\bmit\b|\bhabe\b|\bhab\b|\bvorhanden\b|\bwieder\b|\bdoch\b|\blieber\b|stattdessen',
      ).hasMatch(clause)) {
        negative = false;
      }
      for (final key in found) {
        if (negative) {
          request.wanted.remove(key);
          request.missing.add(key);
        } else {
          final wasMissing = request.missing.remove(key);
          if (!wasMissing || RegExp(r'\bmit\b').hasMatch(clause)) {
            request.wanted.add(key);
          }
        }
      }
    }
    if (text.contains('ohne fleisch')) request.missing.add('fleisch');
    if (text.contains('ohne fisch')) request.missing.add('fisch');
    if (before == request.toJson().toString() &&
        ingredients.isEmpty &&
        !newIdea &&
        !more &&
        !refresh &&
        !knownControl) {
      return const CookingReply(
        'Welche Zutat oder welchen Wunsch meinst du? Zum Beispiel „Kartoffeln“, „ohne Milch“, „vegetarisch“, „für 3 Personen“ oder „höchstens 25 Minuten“.',
      );
    }
    if (request.wanted.isEmpty && !request.usePantry && focus == null) {
      return const CookingReply(
        'Das merke ich mir. Welche Hauptzutat möchtest du verwenden? Zum Beispiel Kartoffeln, Reis oder Nudeln.',
      );
    }
    if (request.usePantry && pantry.isEmpty && request.wanted.isEmpty) {
      return const CookingReply(
        'Dein Vorrat ist noch leer. Nenne mir Zutaten, die du verwenden möchtest, oder ergänze deinen Vorrat in der App.',
      );
    }
    final templates = CookingTemplates(vocabulary, catalog);
    final suggestions = <CookingSuggestion>[];
    final stock = {
      for (final m in const PantryRecipeMatcher().match(
        recipes: catalog,
        pantry: pantry,
        portions: request.portions,
      ))
        m.recipe.id: m.percentage,
    };
    if (!newIdea && focus == null) {
      final matchesCatalog = catalog
          .where((r) => allowCatalog(r) && matchesRequest(r))
          .toList();
      matchesCatalog.sort((a, b) {
        double score(Recipe r) =>
            (request.usePantry ? (stock[r.id] ?? 0) * 1.0 : 0) +
            (favorites.contains(r.id) ? 10 : 0) -
            r.minutes / 100;
        final difference = score(b).compareTo(score(a));
        return difference == 0 ? a.name.compareTo(b.name) : difference;
      });
      suggestions.addAll(matchesCatalog.map((r) => CookingSuggestion(r)));
    }
    final bases = focus == null ? catalog.where(allowCatalog) : [focus!.recipe];
    for (final base in bases) {
      final variant = templates.withoutMilk(base, request, pantry);
      if (variant != null &&
          matchesRequest(variant.recipe) &&
          allowDraft(variant.recipe)) {
        suggestions.add(variant);
      }
    }
    if (focus == null) {
      for (final candidate in templates.create(request)) {
        if (matchesRequest(candidate.recipe) && allowDraft(candidate.recipe)) {
          suggestions.add(candidate);
        }
      }
    }
    if (more) {
      _shown.addAll(recent.map((s) => s.recipe.id));
      suggestions.removeWhere((s) => _shown.contains(s.recipe.id));
    } else {
      _shown.clear();
    }
    recent = suggestions.take(3).toList();
    _shown.addAll(recent.map((s) => s.recipe.id));
    if (recent.isEmpty) {
      final focused = focus != null;
      return CookingReply(
        focused
            ? 'Für dieses Gericht habe ich keine passende geprüfte Austauschregel. Du kannst einen anderen Vorschlag wählen oder eine neue Rezeptidee suchen.'
            : 'Dazu finde ich gerade keinen passenden Vorschlag innerhalb deiner Wünsche und festen Regeln. Du kannst die Zeit ändern, eine Zutat entfernen oder eine andere Hauptzutat nennen.',
      );
    }
    final ingredientText = request.wanted
        .map((i) => vocabulary.labels[i] ?? i)
        .join(', ');
    return CookingReply(
      '${ingredientText.isEmpty ? 'Hier sind passende Ideen' : 'Hier sind Vorschläge mit $ingredientText'} für ${request.portions} ${request.portions == 1 ? 'Person' : 'Personen'}.${request.missing.isEmpty ? '' : ' Ohne ${request.missing.map((i) => vocabulary.labels[i] ?? i).join(', ')}.'}${recent.any((s) => s.isDraft) ? ' Neue Ideen und Varianten sind Entwürfe zum Prüfen.' : ''}',
      recent,
    );
  }

  bool matchesRequest(Recipe r) =>
      isDinnerRecipe(r) &&
      request.wanted.every((i) => vocabulary.contains(r, i)) &&
      !request.missing.any((i) => vocabulary.contains(r, i)) &&
      (request.maxMinutes == null || r.minutes <= request.maxMinutes!) &&
      _dietMatches(r);
  bool _dietMatches(Recipe r) {
    final ingredients = vocabulary.ingredientsOf(r);
    if (request.diet == null) return true;
    if (ingredients.intersection({
      'fleisch',
      'haehnchen',
      'fisch',
    }).isNotEmpty) {
      return false;
    }
    if (request.diet == 'Vegan' &&
        ingredients.intersection({
          'milch',
          'sahne',
          'kaese',
          'butter',
          'joghurt',
          'ei',
        }).isNotEmpty) {
      return false;
    }
    return r.verifiedDiets?.contains(request.diet) == true ||
        r.categories.contains(
          request.diet == 'Vegan' ? 'vegan' : 'vegetarian',
        ) ||
        (request.diet == 'Vegetarisch' && r.categories.contains('vegan'));
  }
}
