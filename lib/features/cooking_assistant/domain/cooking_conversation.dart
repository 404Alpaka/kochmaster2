import '../../recipes/domain/recipe.dart';

class CookingRequest {
  CookingRequest({
    Set<String>? wanted,
    Set<String>? missing,
    this.diet,
    this.portions = 2,
    this.maxMinutes,
    this.usePantry = false,
  }) : wanted = wanted ?? {},
       missing = missing ?? {};
  final Set<String> wanted, missing;
  String? diet;
  int portions;
  int? maxMinutes;
  bool usePantry;
  Map<String, dynamic> toJson() => {
    'wanted': wanted.toList(),
    'missing': missing.toList(),
    'diet': diet,
    'portions': portions,
    'maxMinutes': maxMinutes,
    'usePantry': usePantry,
  };
  factory CookingRequest.fromJson(Map<String, dynamic> data) => CookingRequest(
    wanted: Set<String>.from(data['wanted'] as List? ?? []),
    missing: Set<String>.from(data['missing'] as List? ?? []),
    diet: ['Vegetarisch', 'Vegan'].contains(data['diet'])
        ? data['diet'] as String
        : null,
    portions: ((data['portions'] as num?)?.toInt() ?? 2).clamp(1, 99),
    maxMinutes: (data['maxMinutes'] as num?)?.toInt().clamp(1, 1440),
    usePantry: data['usePantry'] == true,
  );
}

class CookingSuggestion {
  const CookingSuggestion(this.recipe, {this.kind = 'catalog', this.source});
  final Recipe recipe;
  final String kind;
  final String? source;
  bool get isDraft => kind != 'catalog';
  Map<String, dynamic> toJson() => {
    'recipe': recipeSnapshot(recipe),
    'kind': kind,
    'source': source,
  };
  factory CookingSuggestion.fromJson(Map<String, dynamic> row) =>
      CookingSuggestion(
        recipeFromSnapshot(Map<String, dynamic>.from(row['recipe'] as Map)),
        kind: row['kind'] as String? ?? 'catalog',
        source: row['source'] as String?,
      );
}

class CookingReply {
  const CookingReply(this.text, [this.suggestions = const []]);
  final String text;
  final List<CookingSuggestion> suggestions;
  Map<String, dynamic> toJson() => {
    'text': text,
    'suggestions': suggestions.map((s) => s.toJson()).toList(),
  };
  factory CookingReply.fromJson(Map<String, dynamic> row) => CookingReply(
    row['text'] as String,
    (row['suggestions'] as List? ?? [])
        .map(
          (s) =>
              CookingSuggestion.fromJson(Map<String, dynamic>.from(s as Map)),
        )
        .toList(),
  );
}

class CookingTurn {
  const CookingTurn(this.message, this.reply);
  final String message;
  final CookingReply reply;
  Map<String, dynamic> toJson() => {
    'message': message,
    'reply': reply.toJson(),
  };
  factory CookingTurn.fromJson(Map<String, dynamic> row) => CookingTurn(
    row['message'] as String,
    CookingReply.fromJson(Map<String, dynamic>.from(row['reply'] as Map)),
  );
}

class CookingAssistantSelection {
  const CookingAssistantSelection(this.suggestion, this.portions);
  final CookingSuggestion suggestion;
  final int portions;
}
