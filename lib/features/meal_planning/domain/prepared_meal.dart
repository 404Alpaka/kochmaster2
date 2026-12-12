import 'dart:convert';

import '../../recipes/domain/recipe.dart';

enum PreparedMealDate { cooked, stored }

/// A stored meal keeps its identity while portions and reservations change.
/// Unknown JSON fields are retained for menu metadata and older account data.
class PreparedMeal {
  PreparedMeal.fromJson(Map<String, dynamic> data)
    : _original = Map<String, dynamic>.from(data),
      id = data['id'] as String,
      name = data['name'] as String? ?? '',
      portions = (data['portions'] as num?)?.toInt() ?? 0,
      location = data['location'] as String? ?? 'Kühlschrank',
      cookedOn = data['cookedOn'] as String?,
      storedOn = data['storedOn'] as String?,
      reservations = (data['reservations'] as Map? ?? {}).map(
        (key, value) => MapEntry(key as String, (value as num).toInt()),
      );

  Map<String, dynamic> _original;
  final String id;
  String name, location;
  int portions;
  String? cookedOn, storedOn;
  Map<String, int> reservations;

  String? get menuPortionNote {
    final note = _original['menuPortionNote'];
    return note is String ? note : null;
  }

  DateTime? get cookedDate => DateTime.tryParse(cookedOn ?? '');
  DateTime? get storedDate => DateTime.tryParse(storedOn ?? cookedOn ?? '');

  int reserved({String? exceptDate}) => reservations.entries
      .where((entry) => entry.key != exceptDate)
      .fold(0, (total, entry) => total + entry.value);

  int available({String? exceptDate}) =>
      (portions - reserved(exceptDate: exceptDate)).clamp(0, 9999);

  String? dateValue(PreparedMealDate field) => switch (field) {
    PreparedMealDate.cooked => cookedOn,
    PreparedMealDate.stored => storedOn,
  };

  void setDate(PreparedMealDate field, String value) {
    switch (field) {
      case PreparedMealDate.cooked:
        cookedOn = value;
        break;
      case PreparedMealDate.stored:
        storedOn = value;
        break;
    }
  }

  Recipe toRecipe() {
    final snapshot = _original['recipe'];
    return snapshot is Map
        ? recipeFromSnapshot(Map<String, dynamic>.from(snapshot))
        : Recipe(
            id: 'prepared-$id',
            name: name,
            minutes: 0,
            servings: 1,
            ingredients: const [],
            steps: const [],
          );
  }

  Map<String, dynamic> toJson() => jsonDecode(
    jsonEncode({
      ..._original,
      'id': id,
      'name': name,
      'portions': portions,
      'location': location,
      if (cookedOn != null || _original.containsKey('cookedOn'))
        'cookedOn': cookedOn,
      if (storedOn != null || _original.containsKey('storedOn'))
        'storedOn': storedOn,
      if (reservations.isNotEmpty || _original.containsKey('reservations'))
        'reservations': reservations,
    }),
  ) as Map<String, dynamic>;

  PreparedMeal copy() => PreparedMeal.fromJson(toJson());

  void updateFrom(PreparedMeal other) {
    assert(id == other.id);
    name = other.name;
    portions = other.portions;
    location = other.location;
    cookedOn = other.cookedOn;
    storedOn = other.storedOn;
    reservations = Map.from(other.reservations);
    _original = other.toJson();
  }
}
