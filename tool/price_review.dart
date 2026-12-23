// Reads an existing Zutio catalogue snapshot from stdin, never calls a provider.
import 'dart:convert';
import 'dart:io';

import '../lib/features/offers/domain/price_policy.dart';

Future<void> main() async {
  final input = jsonDecode(await stdin.transform(utf8.decoder).join()) as Map;
  final now = DateTime.now().toUtc();
  final queue = <Map<String, Object>>[];
  for (final p in input['products'] as List) {
    final policy = PricePolicy.forProduct(p['name'] as String, p['categories']);
    final observed = DateTime.parse(
      p['regular_observed_at'] ?? p['observed_at'],
    ).toUtc();
    final scoped =
        p['scope_matches'] == true &&
        p['currency'] == 'EUR' &&
        p['source_market_id'] == input['market']['id'] &&
        p['source_service'] == input['service'];
    final valid =
        scoped &&
        p['available'] == true &&
        p['regular_cents'] != null &&
        policy.usable(observed, now, now);
    final offer =
        p['offer_to'] != null &&
        p['offer_to'].toString().compareTo(
              now.toIso8601String().substring(0, 10),
            ) >=
            0;
    final check = observed.add(Duration(days: policy.reviewDays));
    final promoCheck = DateTime.parse(p['observed_at'])
        .toUtc()
        .add(const Duration(days: 1));
    final due = offer && promoCheck.isBefore(check) ? promoCheck : check;
    if (!valid || !now.isBefore(due)) {
      queue.add({
        'id': p['id'] as String,
        'name': p['name'] as String,
        'group': policy.label,
        'reason': !scoped
            ? 'Filialbezug fehlt'
            : !valid
            ? 'Normalpreis offen oder abgelaufen'
            : offer
            ? 'Angebot prüfen'
            : 'Normalpreis prüfen',
        'due': valid ? due.toIso8601String() : observed.toIso8601String(),
      });
    }
  }
  queue.sort((a, b) => a['due'].toString().compareTo(b['due'].toString()));
  stdout.write(
    jsonEncode({
      'market': input['market']['id'],
      'service': input['service'],
      'due': queue,
    }),
  );
}
