import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

import 'receipt_parser.dart';

/// Different scans have different file hashes. Match only with a unique
/// purchase timestamp and the same retailer and complete item sequence.
/// Never deduplicate on just a date, a total or an identical shopping list.
String? receiptScanKey(String text, ParsedReceipt parsed) {
  if (parsed.merchant == 'Kassenbon' || parsed.items.isEmpty) return null;
  final dates =
      RegExp(
        r'^\s*(?:kaufdatum\s*:?\s*|bondatum\s*:?\s*|datum\s*:?\s*)?(\d{2})\.(\d{2})\.(\d{4}|\d{2})\s+([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?\b',
        caseSensitive: false,
        multiLine: true,
      ).allMatches(text).map((m) {
        final year = int.parse(m[3]!) + (m[3]!.length == 2 ? 2000 : 0);
        final month = int.parse(m[2]!), day = int.parse(m[1]!);
        final stamp = DateTime.utc(
          year,
          month,
          day,
          int.parse(m[4]!),
          int.parse(m[5]!),
          int.parse(m[6] ?? '0'),
        );
        if (stamp.month != month || stamp.day != day) return null;
        return stamp.toIso8601String();
      }).toSet();
  if (dates.length != 1 || dates.single == null) return null;
  final signature = jsonEncode([
    parsed.merchant,
    dates.single,
    for (final item in parsed.items)
      [
        (item['name'] as String).toLowerCase().replaceAll(RegExp(r'\s+'), ''),
        item['amount'],
        ((item['price'] as num) * 100).round(),
      ],
  ]);
  return sha256.convert(utf8.encode(signature)).toString();
}

/// Private account data. Never copy raw documents, prices, payment data,
/// household inventory IDs or transient review flags into the archive.
class ArchivedReceipt {
  ArchivedReceipt._(
    this.id,
    this.scope,
    this.merchant,
    this.day,
    this.savedOn,
    this.items,
  );

  final String id, scope, merchant, savedOn;
  final String? day;
  final List<Map<String, dynamic>> items;

  static Map<String, dynamic> _snapshot(Map row) => {
    for (final key in ['name', 'amount', 'location', 'expires', 'ingredientId'])
      if (row[key] is String) key: row[key],
    if (row['unlinked'] == true) 'unlinked': true,
  };

  factory ArchivedReceipt.capture({
    required String id,
    required String scope,
    required String merchant,
    required String? day,
    required String savedOn,
    required Iterable<Map<String, dynamic>> selected,
  }) => ArchivedReceipt._(
    id,
    scope,
    merchant,
    day,
    savedOn,
    selected.map(_snapshot).toList(growable: false),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'scope': scope,
    'merchant': merchant,
    'day': day,
    'savedOn': savedOn,
    'items': items,
  };

  static Iterable<ArchivedReceipt> read(Object? data) sync* {
    if (data is! List) return;
    for (final entry in data) {
      if (entry case {
        'id': String id,
        'scope': String scope,
        'merchant': String merchant,
        'day': String? day,
        'savedOn': String savedOn,
        'items': List rows,
      }) {
        if (id.isEmpty ||
            scope.isEmpty ||
            DateTime.tryParse(savedOn) == null ||
            (day != null && DateTime.tryParse(day) == null) ||
            rows.isEmpty ||
            !rows.every(
              (r) =>
                  r is Map &&
                  r['name'] is String &&
                  r['amount'] is String &&
                  r['location'] is String,
            ))
          continue;
        yield ArchivedReceipt._(id, scope, merchant, day, savedOn, [
          for (final row in rows) _snapshot(row as Map),
        ]);
      }
    }
  }

  /// Amounts are already line totals. Two packs of 250 g must stay 500 g.
  ParsedReceipt draft() => ParsedReceipt([
    for (final row in items) {...row, 'selected': true},
  ], merchant);
}
