import '../../../core/quantities.dart';

/// Typed inspection of the existing pantry document, including free-form units.
class PantryItem {
  PantryItem.fromJson(Map<String, dynamic> data)
    : ingredientId = data['ingredientId'] as String?,
      name = data['name'] as String? ?? 'Lebensmittel',
      amount = data['amount'] as String?,
      expires = data['expires'] as String?,
      location = data['location'] as String?;

  final String? ingredientId, amount, expires, location;
  final String name;

  (double, String)? get quantity => parseQuantity(amount);
  String get storage =>
      location == null || location!.trim().isEmpty ? 'Trocken' : location!;

  int? daysUntilDue(DateTime today) {
    final date = DateTime.tryParse(expires ?? '');
    return date == null
        ? null
        : DateTime(date.year, date.month, date.day).difference(today).inDays;
  }
}
