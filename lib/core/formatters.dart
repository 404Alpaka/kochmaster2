/// German display formats. Stored dates and quantities keep their own codecs.
String formatDecimal(
  num value, {
  int fractionDigits = 3,
  bool trimZeros = true,
}) {
  var text = value.toStringAsFixed(fractionDigits);
  if (trimZeros && text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return text.replaceAll('.', ',');
}

String formatEuro(num value) =>
    '${formatDecimal(value, fractionDigits: 2, trimZeros: false)} €';

String formatEuroCents(int cents) => formatEuro(cents / 100);

String formatDisplayDate(DateTime date) =>
    '${date.day}.${date.month}.${date.year}';
