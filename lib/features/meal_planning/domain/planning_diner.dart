import '../../recipes/domain/recipe.dart';

class PlanningDiner {
  const PlanningDiner({
    required this.id,
    required this.name,
    this.participates = true,
    this.confirmed = false,
    this.diet = 'Ohne Einschränkung',
    this.exclusions = const {},
    this.dislikes = const {},
    this.likes = const {},
  });
  final String id, name, diet;
  final bool participates, confirmed;
  final Set<String> exclusions;
  final Set<String> dislikes, likes;
  bool get rulesKnown =>
      confirmed &&
      const {'Ohne Einschränkung', 'Vegetarisch', 'Vegan'}.contains(diet);
  bool allows(Recipe recipe) =>
      rulesKnown && matchesVerifiedRestrictions(recipe, diet, exclusions);
  Map<String, dynamic> toJson() => {
    'name': name,
    'participates': participates,
    'confirmed': confirmed,
    'diet': diet,
    'exclusions': exclusions.toList(),
    'dislikes': dislikes.toList()..sort(),
    'likes': likes.toList()..sort(),
  };
  factory PlanningDiner.fromJson(
    String id,
    String name,
    Map<String, dynamic> data,
  ) => PlanningDiner(
    id: id,
    name: name,
    participates: data['participates'] != false,
    confirmed: data['confirmed'] == true,
    diet: data['diet'] as String? ?? 'Ohne Einschränkung',
    exclusions: (data['exclusions'] as List? ?? []).cast<String>().toSet(),
    dislikes: (data['dislikes'] as List? ?? []).cast<String>().toSet(),
    likes: (data['likes'] as List? ?? []).cast<String>().toSet(),
  );
}
