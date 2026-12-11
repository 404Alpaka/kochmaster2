import 'dart:async';

import 'package:supabase/supabase.dart';

abstract interface class HouseholdLiveSource {
  void start(Set<String> households, String user, void Function() onChange);
  Future<void> dispose();
}

class SupabaseHouseholdLiveSource implements HouseholdLiveSource {
  SupabaseHouseholdLiveSource(this.client);
  final SupabaseClient client;
  RealtimeChannel? _channel;
  Timer? _poll;
  bool _closed = false;

  @override
  void start(Set<String> households, String user, void Function() onChange) {
    _closed = false;
    void changed() {
      if (!_closed) onChange();
    }

    final channel = client.channel(
      'household-live-$user-${DateTime.now().microsecondsSinceEpoch}',
    );
    _channel = channel;
    for (final household in households) {
      for (final table in [
        'household_week_plans',
        'household_state',
        'household_menu_events',
      ]) {
        for (final event in [
          PostgresChangeEvent.insert,
          PostgresChangeEvent.update,
        ]) {
          channel.onPostgresChanges(
            event: event,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'household_id',
              value: household,
            ),
            callback: (_) => changed(),
          );
        }
      }
    }
    for (final event in [
      PostgresChangeEvent.insert,
      PostgresChangeEvent.update,
    ]) {
      channel.onPostgresChanges(
        event: event,
        schema: 'public',
        table: 'household_notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'recipient_id',
          value: user,
        ),
        callback: (_) => changed(),
      );
    }
    channel.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) changed();
    });
    // Also catches reconnect gaps, revoked membership and disabled Realtime.
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => changed());
  }

  @override
  Future<void> dispose() async {
    _closed = true;
    _poll?.cancel();
    if (_channel != null) {
      try {
        await client.removeChannel(_channel!);
      } catch (_) {
        /* Already disconnected. */
      }
    }
  }
}

class HouseholdNotice {
  HouseholdNotice.fromJson(Map<String, dynamic> row)
    : id = row['id'] as String,
      household = row['household_id'] as String,
      actor = row['actor_id'] as String?,
      kind = row['kind'] as String,
      title = row['title'] as String,
      body = row['body'] as String,
      recipe = row['recipe_id'] as String?,
      week = DateTime.tryParse(row['week_start'] as String? ?? ''),
      days = (row['days'] as List? ?? []).cast<int>(),
      created = DateTime.parse(row['created_at'] as String),
      read = row['read_at'] != null;
  final String id, household, kind, title, body;
  final String? actor, recipe;
  final DateTime? week;
  final List<int> days;
  final DateTime created;
  final bool read;
}

class HouseholdNoticeRepository {
  HouseholdNoticeRepository(this.client);
  final SupabaseClient client;
  Future<List<HouseholdNotice>> load({int limit = 100}) async {
    final rows = await client
        .from('household_notifications')
        .select()
        .eq('recipient_id', client.auth.currentUser!.id)
        .order('created_at', ascending: false)
        .order('id')
        .limit(limit)
        .retry(enabled: false)
        .timeout(const Duration(seconds: 15));
    return rows.map((row) => HouseholdNotice.fromJson(row)).toList();
  }

  Future<void> markRead([List<String>? ids]) async {
    await client
        .rpc('mark_household_notifications_read', params: {'p_ids': ids})
        .timeout(const Duration(seconds: 15));
  }
}
