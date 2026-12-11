import '../../meal_planning/data/weekly_plan_repository.dart'
    show dateKey, mondayOf;
import '../../recipes/domain/recipe.dart';
import '../../shopping/domain/build_shopping_list.dart';
import '../../../core/quantities.dart';
import 'menu_timing.dart';
import 'menu_preparation_task.dart';

enum MenuCourseType {
  starter('Vorspeise'),
  main('Hauptspeise'),
  dessert('Nachspeise');

  const MenuCourseType(this.label);
  final String label;

  bool suggests(Recipe recipe) => switch (this) {
    starter => recipe.categories.intersection({
      'starter',
      'soup',
      'salad',
    }).isNotEmpty,
    main =>
      !recipe.categories.contains('dessert') &&
          !recipe.categories.contains('cake'),
    dessert => recipe.categories.intersection({
      'dessert',
      'cake',
      'baking',
    }).isNotEmpty,
  };
}

class MenuGuest {
  const MenuGuest({
    required this.id,
    required this.name,
    this.isChild = false,
    this.confirmed = false,
    this.diet = 'Ohne Einschränkung',
    this.exclusions = const {},
  });
  final String id, name, diet;
  final bool isChild, confirmed;
  final Set<String> exclusions;
  bool get rulesKnown =>
      confirmed && {'Ohne Einschränkung', ...planningDiets}.contains(diet);
  bool allows(Recipe recipe) =>
      matchesVerifiedRestrictions(recipe, diet, exclusions);
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'child': isChild,
    'confirmed': confirmed,
    'diet': diet,
    'exclusions': exclusions.toList(),
  };
  factory MenuGuest.fromJson(Map<String, dynamic> data) => MenuGuest(
    id: data['id'] as String,
    name: data['name'] as String,
    isChild: data['child'] == true,
    confirmed: data['confirmed'] == true,
    diet: data['diet'] as String? ?? 'Ohne Einschränkung',
    exclusions: (data['exclusions'] as List? ?? []).cast<String>().toSet(),
  );
}

class MenuCourse {
  const MenuCourse({
    required this.type,
    required this.recipe,
    required this.portions,
    this.timing,
    this.variantId,
    this.guestIds,
    this.costPerPortion,
  });
  final MenuCourseType type;
  final Recipe recipe;
  final double portions;
  final MenuCourseTiming? timing;
  final String? variantId;
  final Set<String>? guestIds;
  final double? costPerPortion;
  String get key => variantId ?? type.name;
  MenuCourse copyWith({
    Recipe? recipe,
    double? portions,
    Set<String>? guestIds,
    double? costPerPortion,
    bool clearCost = false,
    MenuCourseTiming? timing,
    bool clearTiming = false,
  }) => MenuCourse(
    type: type,
    recipe: recipe ?? this.recipe,
    portions: portions ?? this.portions,
    variantId: variantId,
    guestIds: guestIds ?? this.guestIds,
    costPerPortion: clearCost ? null : costPerPortion ?? this.costPerPortion,
    timing: clearTiming ? null : timing ?? this.timing,
  );
  List<IngredientAmount> get ingredients => [
    for (final item in recipe.ingredients)
      IngredientAmount(
        item.ingredientId,
        item.name,
        item.quantity * portions / recipe.servings,
        item.unit,
        stepKey: item.referenceKey,
      ),
  ];
  List<String> get steps {
    final snapshot = recipeSnapshot(recipe);
    snapshot['ingredients'] = [
      for (final item in ingredients)
        {
          'ingredient_id': item.ingredientId,
          'name': item.name,
          'quantity': item.quantity,
          'unit': item.unit,
          'step_key': item.stepKey,
        },
    ];
    return renderedRecipeSteps(recipeFromSnapshot(snapshot));
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'recipe': recipeSnapshot(recipe),
    'portions': portions,
    if (timing != null) 'timing': timing!.toJson(),
    if (variantId != null) 'variant_id': variantId,
    if (guestIds != null) 'guest_ids': guestIds!.toList(),
    if (costPerPortion != null) 'cost_per_portion': costPerPortion,
  };
  factory MenuCourse.fromJson(Map<String, dynamic> data) => MenuCourse(
    type: MenuCourseType.values.byName(data['type'] as String),
    recipe: recipeFromSnapshot(
      Map<String, dynamic>.from(data['recipe'] as Map),
    ),
    portions: (data['portions'] as num).toDouble(),
    variantId: data['variant_id'] as String?,
    guestIds: (data['guest_ids'] as List?)?.cast<String>().toSet(),
    costPerPortion: (data['cost_per_portion'] as num?)?.toDouble(),
    timing: data['timing'] is Map
        ? MenuCourseTiming.fromJson(
            Map<String, dynamic>.from(data['timing'] as Map),
          )
        : null,
  );
}

class MenuEvent {
  const MenuEvent({
    required this.id,
    required this.title,
    required this.date,
    required this.guests,
    required this.courses,
    this.hour = 19,
    this.minute = 0,
    this.confirmed = false,
    this.kitchen = const MenuKitchen(),
    this.tasks = const [],
    this.budget,
  });
  final String id, title;
  final DateTime date;
  final int hour, minute;
  final List<MenuGuest> guests;
  final List<MenuCourse> courses;
  final bool confirmed;
  final MenuKitchen kitchen;
  final List<MenuPreparationTask> tasks;
  final double? budget;
  Set<String> guestsFor(MenuCourse course) =>
      course.guestIds ?? guests.map((g) => g.id).toSet();
  bool courseRulesAllow(MenuCourse course) => guests
      .where((g) => guestsFor(course).contains(g.id))
      .every((g) => g.allows(course.recipe));
  double get knownCost => courses.fold(
    0,
    (total, c) => total + (c.costPerPortion ?? 0) * c.portions,
  );
  bool get costsComplete =>
      courses.isNotEmpty && courses.every((c) => c.costPerPortion != null);
  double? get totalCost => costsComplete ? knownCost : null;
  double? get costPerGuest =>
      totalCost == null || guests.isEmpty ? null : totalCost! / guests.length;
  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  int get adults => guests.where((g) => !g.isChild).length;
  int get children => guests.where((g) => g.isChild).length;
  List<IngredientAmount> get ingredients => mergeIngredientAmounts([
    for (final course in courses) ...course.ingredients,
  ]);
  bool inWeek(DateTime week) =>
      dateKey(mondayOf(date)) == dateKey(mondayOf(week));

  String? validation({
    bool forConfirmation = false,
    bool Function(Recipe)? allowed,
    bool Function(Recipe, Set<String>)? allowedForGuests,
  }) {
    if (!kitchen.valid) return 'Bitte prüfe die Küchenkapazität.';
    if (date.year < 2020 || date.year > 2100) {
      return 'Bitte wähle ein Datum zwischen 2020 und 2100.';
    }
    if (id.isEmpty || title.trim().isEmpty || title.length > 100) {
      return 'Bitte gib deinem Anlass einen Namen.';
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return 'Bitte prüfe die Essenszeit.';
    }
    if (guests.isEmpty ||
        guests.length > 60 ||
        adults < 1 ||
        guests.map((g) => g.id).toSet().length != guests.length) {
      return 'Bitte plane 1 bis 60 Personen inklusive Gastgeber.';
    }
    if (guests.any((g) => g.name.trim().isEmpty || g.name.length > 80)) {
      return 'Bitte prüfe die Namen deiner Gäste.';
    }
    if (guests.any(
      (g) => !{'Ohne Einschränkung', ...planningDiets}.contains(g.diet),
    )) {
      return 'Bitte prüfe die Ernährungsweise deiner Gäste.';
    }
    if (budget != null &&
        (!budget!.isFinite || budget! < 0 || budget! > 1000000)) {
      return 'Bitte prüfe dein Menübudget.';
    }
    if (tasks.length > 100 ||
        tasks.map((t) => t.id).toSet().length != tasks.length ||
        tasks.any(
          (t) => t.id.isEmpty || t.label.trim().isEmpty || t.label.length > 200,
        )) {
      return 'Bitte prüfe die Vorbereitungsaufgaben.';
    }
    if (courses.map((c) => c.key).toSet().length != courses.length) {
      return 'Jede Rezeptvariante darf nur einmal vorkommen.';
    }
    final people = guests.map((g) => g.id).toSet();
    for (final type in MenuCourseType.values) {
      final group = courses.where((c) => c.type == type).toList();
      final assigned = <String>{};
      for (final course in group) {
        final targets = guestsFor(course);
        if (targets.isEmpty ||
            !people.containsAll(targets) ||
            assigned.intersection(targets).isNotEmpty) {
          return 'Ordne jeden Gast genau einer Variante der ${type.label} zu.';
        }
        assigned.addAll(targets);
      }
      if (forConfirmation && group.isNotEmpty && !assigned.containsAll(people)) {
        return 'Bei der ${type.label} fehlt eine Gästezuordnung.';
      }
    }
    for (final course in courses) {
      if (course.costPerPortion != null &&
          (!course.costPerPortion!.isFinite ||
              course.costPerPortion! < 0 ||
              course.costPerPortion! > 1000000)) {
        return 'Bitte prüfe die Kostenschätzung.';
      }
      if (course.timing?.validation() case final problem?) return problem;
      if (!course.portions.isFinite ||
          course.portions <= 0 ||
          course.portions > 120 ||
          course.recipe.servings <= 0 ||
          course.recipe.ingredients.isEmpty ||
          course.ingredients.any(
            (i) =>
                normalizeQuantity(i.quantity, i.unit, allowUnknown: true) ==
                null,
          )) {
        return 'Bitte prüfe Rezept und Portionen für ${course.type.label}.';
      }
    }
    if (forConfirmation) {
      if (courses.isEmpty) return 'Wähle mindestens einen Gang für dein Menü.';
      if (guests.any((g) => !g.rulesKnown)) {
        return 'Bitte bestätige die Ernährungswünsche für alle Gäste.';
      }
      for (final course in courses) {
        if (!courseRulesAllow(course) ||
            (allowed != null && !allowed(course.recipe)) ||
            (allowedForGuests != null &&
                !allowedForGuests(course.recipe, guestsFor(course)))) {
          return '${course.type.label} passt nicht zu den bestätigten Ernährungsregeln. Bitte wähle ein anderes Rezept.';
        }
      }
    }
    return null;
  }

  MenuEvent withStatus(bool value) => MenuEvent(
    id: id,
    title: title,
    date: date,
    guests: guests,
    courses: courses,
    hour: hour,
    minute: minute,
    confirmed: value,
    kitchen: kitchen,
    tasks: tasks,
    budget: budget,
  );
  MenuEvent withSchedule({
    List<MenuCourse>? courses,
    MenuKitchen? kitchen,
    List<MenuPreparationTask>? tasks,
    double? budget,
    bool clearBudget = false,
  }) => MenuEvent(
    id: id,
    title: title,
    date: date,
    hour: hour,
    minute: minute,
    guests: guests,
    courses: courses ?? this.courses,
    confirmed: confirmed,
    kitchen: kitchen ?? this.kitchen,
    tasks: tasks ?? this.tasks,
    budget: clearBudget ? null : budget ?? this.budget,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': dateKey(date),
    'hour': hour,
    'minute': minute,
    'confirmed': confirmed,
    'kitchen': kitchen.toJson(),
    if (tasks.isNotEmpty) 'tasks': tasks.map((t) => t.toJson()).toList(),
    if (budget != null) 'budget': budget,
    'guests': guests.map((g) => g.toJson()).toList(),
    'courses': courses.map((c) => c.toJson()).toList(),
  };
  factory MenuEvent.fromJson(Map<String, dynamic> data) {
    final rawDate = data['date'] as String;
    final parsed = DateTime.parse(rawDate);
    if (dateKey(parsed) != rawDate) {
      throw const FormatException('Ungültiges Menüdatum');
    }
    final result = MenuEvent(
      id: data['id'] as String,
      title: data['title'] as String,
      date: parsed,
      hour: data['hour'] as int,
      minute: data['minute'] as int,
      confirmed: data['confirmed'] == true,
      tasks: (data['tasks'] as List? ?? [])
          .map(
            (t) => MenuPreparationTask.fromJson(
              Map<String, dynamic>.from(t as Map),
            ),
          )
          .toList(),
      budget: (data['budget'] as num?)?.toDouble(),
      kitchen: data['kitchen'] is Map
          ? MenuKitchen.fromJson(
              Map<String, dynamic>.from(data['kitchen'] as Map),
            )
          : const MenuKitchen(),
      guests: (data['guests'] as List)
          .map((g) => MenuGuest.fromJson(Map<String, dynamic>.from(g as Map)))
          .toList(),
      courses: (data['courses'] as List)
          .map((c) => MenuCourse.fromJson(Map<String, dynamic>.from(c as Map)))
          .toList(),
    );
    if (result.validation(forConfirmation: result.confirmed) != null) {
      throw const FormatException('Ungültiges Menü');
    }
    return result;
  }
}

/// A menu stays separate from regular dinners: its main course is never also
/// inserted as a PlannedMeal. Duplicate event IDs contribute only once.
List<IngredientAmount> menuShoppingIngredients(
  Iterable<MenuEvent> events,
  DateTime week,
) {
  final unique = {for (final event in events) event.id: event};
  return mergeIngredientAmounts([
    for (final event in unique.values)
      if (event.confirmed && event.inWeek(week)) ...event.ingredients,
  ]);
}

/// Only changed menu quantities invalidate existing shopping checkmarks.
Set<(String, String)> changedMenuIngredients(
  Iterable<MenuEvent> before,
  Iterable<MenuEvent> after,
  DateTime week,
) {
  Map<(String, String), double> quantities(Iterable<MenuEvent> events) => {
    for (final item in menuShoppingIngredients(events, week))
      (item.ingredientId, item.unit): item.quantity,
  };
  final old = quantities(before), next = quantities(after);
  return {
    ...old.keys,
    ...next.keys,
  }.where((key) => !sameQuantity(old[key] ?? 0, next[key] ?? 0)).toSet();
}
