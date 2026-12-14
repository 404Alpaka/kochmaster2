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
        : DateTime.utc(
            date.year,
            date.month,
            date.day,
          ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }
}

enum ExpiryGroup {
  past('Datum überschritten'),
  today('Heute'),
  soon('In 1 bis 3 Tagen'),
  week('In 4 bis 7 Tagen'),
  later('Später'),
  missing('Datum fehlt');

  const ExpiryGroup(this.label);
  final String label;

  static ExpiryGroup fromDays(int? days) => switch (days) {
    null => missing,
    < 0 => past,
    0 => today,
    <= 3 => soon,
    <= 7 => week,
    _ => later,
  };
}
