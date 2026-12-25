import '../../../core/quantities.dart';
import '../../shopping/domain/ingredient_dictionary.dart';

/// The printed line total may exclude coupons applied at checkout.
String? receiptPriceLabel(Map<String, dynamic> item) {
  final price = item['price'];
  if (price is! num || !price.isFinite || price <= 0) return null;
  String euros(num value) =>
      '${value.toStringAsFixed(2).replaceAll('.', ',')} €';
  final label = 'Bonpreis ${euros(price)}';
  if (item['quantityMissing'] == true) return label;
  final amount = parseQuantity(item['amount'] as String?);
  if (amount == null || !{'g', 'ml'}.contains(amount.$2)) return label;
  final rate = price * 1000 / amount.$1;
  if (!rate.isFinite || rate < 0.005) return label;
  return '$label · ${euros(rate)}/${amount.$2 == 'g' ? 'kg' : 'l'}';
}

class ParsedReceipt {
  const ParsedReceipt(this.items, this.merchant);
  final List<Map<String, dynamic>> items;
  final String merchant;
}

// OCR sometimes breaks the name and the right-aligned price onto two
// lines. Only recover adjacent article labels followed by a taxed price.
Iterable<String> _articleLines(List<String> lines) sync* {
  final lonePrice = RegExp(r'^\d+[.,]\d{2}\s*[ABCD]\*?$', caseSensitive: false);
  final article = RegExp(
    r'^[a-zäöüß][a-zäöüß0-9 .!,%/\-]{1,54}$',
    caseSensitive: false,
  );
  final number = RegExp(r'\d+[.,]\d{2}\s*[ABCD]?$', caseSensitive: false);
  final metadata = RegExp(
    r'\b(?:eur|datum|kasse|bon|tel|steuer|mwst|rewe markt|kundenkarte|service|iban|uid|ust|nr|karte|zahlung)\b',
    caseSensitive: false,
  );
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (i + 1 < lines.length &&
        article.hasMatch(line) &&
        !metadata.hasMatch(line) &&
        !number.hasMatch(line) &&
        lonePrice.hasMatch(lines[i + 1].trim())) {
      yield '$line ${lines[++i].trim()}';
    } else {
      yield line;
    }
  }
}

String receiptStorage(String name) {
  if (RegExp(
    r'\b(?:tk|tiefkuehl|tiefkühl|tiefgefroren|tiefgekühlt|gefroren)\b',
    caseSensitive: false,
  ).hasMatch(name)) {
    return 'Gefrierfach';
  }
  if (RegExp(
    r'\b(?:h[ .-]?milch|haltbare milch|butterkeks\w*|erdnussbutter|kakaobutter|hackfleischgewürz)\b',
    caseSensitive: false,
  ).hasMatch(name)) {
    return 'Trocken';
  }
  return foodProduct(name)?.storage ??
      (_chilled.hasMatch(name) ? 'Kühlschrank' : 'Trocken');
}

final _chilled = RegExp(
  r'mascarpone|sahne|hack|thunfischsteak|salami|cacciatora|wurst|käse|kaese|mueritz|bresso|butter|quark|joghurt|yoghurt|milchreis|spinat|rosenkohl|radies|gurke|fleisch|hähnchen|haehnchen|lachs|frisch|paprikapastete|mozzarella|\beier\b|\bfeta\b|\bvollmilch\b',
  caseSensitive: false,
);

/// Receipt text is untrusted data. Only priced article rows are imported;
/// payment details, footer text and instructions are never executed or stored.
ParsedReceipt parseReceipt(String text) {
  final lines = text
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll('\f', '\n')
      .split('\n');
  final merchant =
      RegExp(
        r'\b(rewe|edeka|lidl|aldi|kaufland)\b',
        caseSensitive: false,
      ).firstMatch(lines.take(20).join(' '))?[1]?.toUpperCase() ??
      'Kassenbon';
  final priceRow = RegExp(
    r'^(.+?)\s+(-?\d+[.,]\d{2})\s*(?:[ABCD*]|[ABCD]\s*\*)?\s*$',
    caseSensitive: false,
  );
  final quantityRow = RegExp(
    r'^\s*(\d+(?:[.,]\d+)?)\s*(kg|g|ml|l|stk\.?|stück|st\.?)\s*[x×*]\s*(\d+[.,]\d{2})\b',
    caseSensitive: false,
  );
  final ignored = RegExp(
    r'^(?:summe|gesamt|total|zwischen|geg\.?|gegeben|rückgeld|rueckgeld|betrag|steuer|netto|brutto|rabatt|coupon|bonus|pfand|leergut|retoure|storno|ersparnis|eur\b|bar\b|ec.cash|kartenzahlung)',
    caseSensitive: false,
  );
  final weighedAtCounter = RegExp(
    r'^Handeingabe\s+E[- ]?Bon\s+(\d+(?:[.,]\d+)?)\s*(kg|g|ml|l)$',
    caseSensitive: false,
  );
  final nonFood = RegExp(
    r'toipa|toiletten|taschent|muellb|müllb|teelicht|waschmittel|spuelmittel|spülmittel|haushalts|kuechenrolle|küchenrolle|putzmittel|engel metallic|geschenkband|geschenkpapier|farbfangtuch|hygienereiniger|duftkerze|duftglas|maxi duft|finish salz|wc fr\.|nivea dg|zewa w|backpapierz|fireside night|^gt wein allg',
    caseSensitive: false,
  );
  final ambiguous = RegExp(
    r'^(?:natur|diverse sorten|original|extra ungesalzen|mixed minis|african blue|beste bohne cl\.?|alpenmilch(?:\s*\d+\s*g)?|latin grande|weihnachtsmann|weih\..*|weihn\..*|lemon|karamell|caramel|kokos|pittiplat|schwielowseer me|basils paprika|schnittl\.-kugel|gr\. dessert doub|kuerbiskernbr|contessa(?:\s*\d+\s*g)?)$',
    caseSensitive: false,
  );
  final items = <Map<String, dynamic>>[];
  Map<String, dynamic>? previous;
  for (final line in _articleLines(lines)) {
    if (line.isEmpty) continue;
    if (RegExp(
      r'^(?:summe|gesamtbetrag|total)\b',
      caseSensitive: false,
    ).hasMatch(line)) {
      break;
    }
    final quantity = quantityRow.firstMatch(line);
    final prior = previous;
    previous = null;
    final weighed = weighedAtCounter.firstMatch(line);
    if (weighed != null) {
      if (prior != null) {
        final measured = parseQuantity('${weighed[1]} ${weighed[2]}');
        if (measured != null) {
          prior['amount'] = quantityLabel(measured.$1, measured.$2);
          prior['quantityMissing'] = false;
        } else {
          prior['quantityConflict'] = true;
          prior['selected'] = false;
          prior['reviewNote'] = 'Gewicht auf dem Bon prüfen.';
        }
      }
      continue;
    }
    if (quantity != null) {
      if (prior == null) continue;
      final value = double.tryParse(quantity[1]!.replaceAll(',', '.'));
      if (value != null && value > 0) {
        final unit = quantity[2]!.toLowerCase();
        final unitPrice = double.tryParse(quantity[3]!.replaceAll(',', '.'));
        final lineTotal = prior['price'] as double;
        if (!value.isFinite ||
            unitPrice == null ||
            !unitPrice.isFinite ||
            (unit.startsWith('st') && value % 1 != 0) ||
            (unitPrice * value - lineTotal).abs() > 0.011) {
          prior['quantityConflict'] = true;
          prior['selected'] = false;
          prior['reviewNote'] =
              'Menge und Zeilenpreis passen nicht zusammen. Bitte prüfen.';
          continue;
        }
        // On receipts, Stk counts purchased packages, not pieces inside a pack.
        prior['amount'] =
            '${quantity[1]!.replaceAll('.', ',')} ${unit.startsWith('st') ? (value == 1 ? 'Packung' : 'Packungen') : unit}';
        prior['quantityMissing'] = false;
      }
      continue;
    }
    final match = priceRow.firstMatch(line);
    if (match == null || ignored.hasMatch(line)) continue;
    final name = match[1]!.trim();
    final price = double.tryParse(match[2]!.replaceAll(',', '.'));
    if (price == null ||
        !price.isFinite ||
        price <= 0 ||
        name.length < 2 ||
        !RegExp(r'[a-zäöüß]', caseSensitive: false).hasMatch(name)) {
      continue;
    }
    if (name.contains('=')) {
      continue;
    }
    final excluded = nonFood.hasMatch(name);
    final unclear = ambiguous.hasMatch(name);
    previous = {
      'name': name,
      'amount': '1 Packung',
      'location': receiptStorage(name),
      'expires': null,
      'selected': !excluded && !unclear,
      if (unclear) 'unclearLabel': true,
      'quantityMissing': true,
      'reviewNote': excluded
          ? 'Haushaltsartikel – nicht vorausgewählt'
          : unclear
          ? 'Artikelbezeichnung unklar – bitte zuordnen'
          : 'Packungsinhalt und Lagerort prüfen',
      'price': price,
    };
    items.add(previous);
  }
  return ParsedReceipt(items, merchant);
}

bool validProductBarcode(String code) {
  if (RegExp(r'^0+$').hasMatch(code) ||
      !RegExp(r'^(?:\d{8}|\d{12}|\d{13}|\d{14})$').hasMatch(code)) {
    return false;
  }
  final digits = code.split('').map(int.parse).toList();
  var sum = 0;
  for (
    var i = digits.length - 2, weight = 3;
    i >= 0;
    i--, weight = weight == 3 ? 1 : 3
  ) {
    sum += digits[i] * weight;
  }
  return (10 - sum % 10) % 10 == digits.last;
}

/// Only use labelled purchase dates or a standalone date with till time.
/// Ignore coupon deadlines and let the customer confirm the proposed week.
DateTime? receiptPurchaseDate(String text, DateTime today) {
  final dates = <DateTime>{};
  final pattern = RegExp(
    r'^\s*(?:(?:kaufdatum|bondatum|datum)\s*:?\s*(\d{2}\.\d{2}\.\d{2,4})\b|(\d{2}\.\d{2}\.\d{2,4})\s+\d{1,2}:\d{2}\b)',
    caseSensitive: false,
    multiLine: true,
  );
  for (final match in pattern.allMatches(text)) {
    final parts = (match[1] ?? match[2]!).split('.');
    if (parts.last.length == 3) continue;
    final year = int.parse(parts.last) + (parts.last.length == 2 ? 2000 : 0);
    final month = int.parse(parts[1]), day = int.parse(parts.first);
    final date = DateTime(year, month, day);
    if (date.day == day &&
        date.month == month &&
        year >= 2000 &&
        !date.isAfter(today)) {
      dates.add(date);
    }
  }
  return dates.length == 1 ? dates.single : null;
}
