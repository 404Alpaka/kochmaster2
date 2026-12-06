import '../../meal_planning/data/weekly_plan_repository.dart' show dateKey;
import '../../recipes/domain/recipe.dart';
import 'menu_event.dart';

class MenuLeftoverBatch {
  const MenuLeftoverBatch({
    required this.id,
    required this.courseKey,
    required this.originalPortions,
    required this.storagePortions,
    required this.cookedOn,
    required this.location,
    this.storedOn,
  });
  final String id, courseKey, location;
  final double originalPortions;
  final int storagePortions;
  final DateTime cookedOn;
  final DateTime? storedOn;
  String ledgerPrefix(MenuEvent event) =>
      'menu-leftover:${Uri.encodeComponent(event.id)}:${Uri.encodeComponent(courseKey)}:';
  String ledgerKey(MenuEvent event) =>
      '${ledgerPrefix(event)}${Uri.encodeComponent(id)}';
  double transferred(MenuEvent event, Map<String, double> ledger) => ledger
      .entries
      .where((e) => e.key.startsWith(ledgerPrefix(event)))
      .fold(0, (a, e) => a + e.value);
  String? validation(
    MenuEvent event,
    Map<String, double> ledger,
    DateTime today,
  ) {
    final course = event.courses.where((c) => c.key == courseKey).firstOrNull;
    if (!event.confirmed || course == null) {
      return 'Bestätige zunächst das Menü und prüfe den gewählten Gang.';
    }
    if (id.isEmpty ||
        !originalPortions.isFinite ||
        originalPortions <= 0 ||
        storagePortions < 1 ||
        storagePortions > 120 ||
        !{'Kühlschrank', 'Gefrierfach'}.contains(location)) {
      return 'Bitte prüfe Portionen und Lagerort.';
    }
    if (DateTime(
      cookedOn.year,
      cookedOn.month,
      cookedOn.day,
    ).isAfter(DateTime(today.year, today.month, today.day))) {
      return 'Das Kochdatum darf nicht in der Zukunft liegen.';
    }
    if (storedOn != null &&
        (storedOn!.isBefore(cookedOn) ||
            storedOn!.isAfter(DateTime(today.year, today.month, today.day)))) {
      return 'Bitte prüfe das Lagerdatum.';
    }
    if (ledger.containsKey(ledgerKey(event))) return null;
    if (transferred(event, ledger) + originalPortions > course.portions + 1e-8) {
      return 'Die übernommenen Reste übersteigen die geplanten Portionen dieses Gerichts.';
    }
    return null;
  }

  Map<String, dynamic> preparedMeal(MenuEvent event) {
    final course = event.courses.firstWhere((c) => c.key == courseKey);
    final snapshot = recipeSnapshot(course.recipe);
    final storedId =
        'menu-leftover:${Uri.encodeComponent(event.id)}:${Uri.encodeComponent(courseKey)}:$id';
    snapshot['id'] = storedId;
    snapshot['servings'] = storagePortions;
    snapshot['ingredients'] = [
      for (final item in course.recipe.ingredients)
        {
          'ingredient_id': item.ingredientId,
          'name': item.name,
          'unit': item.unit,
          'step_key': item.referenceKey,
          'quantity': item.quantity * originalPortions / course.recipe.servings,
        },
    ];
    // Keep instructions rendered for the actual leftover amount, independently
    // of how the host divides it into later storage portions.
    final leftovers = MenuCourse(
      type: course.type,
      recipe: course.recipe,
      portions: originalPortions,
    );
    snapshot['steps'] = leftovers.steps;
    return {
      'id': storedId,
      'name': course.recipe.name,
      'portions': storagePortions,
      'location': location,
      'cookedOn': dateKey(cookedOn),
      'storedOn': dateKey(storedOn ?? cookedOn),
      'reservations': <String, dynamic>{},
      'recipe': snapshot,
      'sourceMenuId': event.id,
      'sourceCourseKey': courseKey,
      'menuPortionNote':
          '$originalPortions Menüportionen auf $storagePortions Vorratsportionen verteilt',
    };
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'course_key': courseKey,
    'original_portions': originalPortions,
    'storage_portions': storagePortions,
    'cooked_on': dateKey(cookedOn),
    'stored_on': dateKey(storedOn ?? cookedOn),
    'location': location,
  };
  factory MenuLeftoverBatch.fromJson(Map<String, dynamic> data) =>
      MenuLeftoverBatch(
        id: data['id'] as String,
        courseKey: data['course_key'] as String,
        originalPortions: (data['original_portions'] as num).toDouble(),
        storagePortions: data['storage_portions'] as int,
        cookedOn: DateTime.parse(data['cooked_on'] as String),
        storedOn: data['stored_on'] == null
            ? null
            : DateTime.parse(data['stored_on'] as String),
        location: data['location'] as String,
      );
}
