import 'menu_event.dart';
import 'menu_preparation_task.dart';

MenuEvent copyMenu(
  MenuEvent source, {
  required String id,
  required DateTime date,
  required String title,
  bool keepGuestDetails = false,
}) {
  final host = source.guests.indexWhere((g) => !g.isChild);
  final guestIds = {
    for (var index = 0; index < source.guests.length; index++)
      source.guests[index].id: index == host ? 'host' : 'guest-$index',
  };
  return MenuEvent(
    id: id,
    title: title,
    date: date,
    hour: source.hour,
    minute: source.minute,
    confirmed: false,
    kitchen: source.kitchen,
    budget: source.budget,
    courses: [
      for (final course in source.courses)
        course.guestIds != null
            ? course.copyWith(
                guestIds: {
                  for (final guest in course.guestIds!) guestIds[guest]!,
                },
              )
            : course,
    ],
    guests: [
      for (var index = 0; index < source.guests.length; index++)
        MenuGuest(
          id: guestIds[source.guests[index].id]!,
          name: keepGuestDetails
              ? source.guests[index].name
              : source.guests[index].isChild
              ? 'Kind ${index + 1}'
              : index == host
              ? 'Du'
              : 'Gast $index',
          isChild: source.guests[index].isChild,
          diet: keepGuestDetails
              ? source.guests[index].diet
              : 'Ohne Einschränkung',
          exclusions: keepGuestDetails
              ? {...source.guests[index].exclusions}
              : {},
          confirmed: false,
        ),
    ],
    tasks: [
      for (final task in source.tasks)
        MenuPreparationTask(id: task.id, label: task.label),
    ],
  );
}

class MenuTemplate {
  const MenuTemplate({
    required this.id,
    required this.name,
    required this.prototype,
  });
  final String id, name;
  final MenuEvent prototype;
  factory MenuTemplate.fromMenu(MenuEvent event, String id, String name) =>
      MenuTemplate(
        id: id,
        name: name,
        prototype: copyMenu(
          event,
          id: 'template:$id',
          date: DateTime(2026, 1, 1),
          title: name,
        ),
      );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'prototype': prototype.toJson(),
  };
  factory MenuTemplate.fromJson(Map<String, dynamic> data) {
    final result = MenuTemplate(
      id: data['id'] as String,
      name: data['name'] as String,
      prototype: MenuEvent.fromJson(
        Map<String, dynamic>.from(data['prototype'] as Map),
      ),
    );
    if (result.name.trim().isEmpty ||
        result.name.length > 100 ||
        result.prototype.confirmed) {
      throw const FormatException('Ungültige Menüvorlage');
    }
    return result;
  }
}
