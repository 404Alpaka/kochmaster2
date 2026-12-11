import 'dart:convert';

import '../../../core/local_store.dart';

/// Durable shared fields, scoped by project, account and household. No tokens.
class HouseholdPendingWriteStore {
  HouseholdPendingWriteStore(this.project, this.user, {LocalStore? store})
    : store = store ?? LocalStore.instance;
  final String project, user;
  final LocalStore store;
  static int _sequence = 0;
  String get prefix =>
      'household-pending:${Uri.encodeComponent(project)}:${Uri.encodeComponent(user)}:';
  String key(String household) => '$prefix${Uri.encodeComponent(household)}';
  List<Map<String, dynamic>> operations(String household) {
    final text = store.read(key(household));
    if (text == null) return [];
    final value = Map<String, dynamic>.from(jsonDecode(text) as Map);
    if (value['operations'] == null) return [value];
    return (value['operations'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Map<String, dynamic>? read(String household) =>
      operations(household).firstOrNull;
  Map<String, dynamic>? last(String household) =>
      operations(household).lastOrNull;

  String stage(
    String household,
    Map<String, dynamic> base,
    Map<String, dynamic> local,
  ) {
    final token = '${DateTime.now().microsecondsSinceEpoch}:${_sequence++}';
    store.writeLater(
      key(household),
      jsonEncode({
        'operations': [
          ...operations(household),
          {'token': token, 'base': base, 'local': local},
        ],
      }),
    );
    return token;
  }

  Future<void> clearIf(String household, String token) async {
    final remaining = operations(household)
        .where((op) => op['token'] != token)
        .toList();
    await store.write(
      key(household),
      remaining.isEmpty ? null : jsonEncode({'operations': remaining}),
    );
  }

  Future<void> discard(String household) => store.write(key(household), null);
  Future<void> flush() => store.flush();
}
