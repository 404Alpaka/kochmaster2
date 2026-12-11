import 'package:supabase/supabase.dart';

import '../domain/menu_event.dart';

abstract interface class HouseholdMenuRepository {
  Future<List<MenuEvent>> load(String household);
  Future<void> save(String household, MenuEvent event);
  Future<void> remove(String household, String id);
}

class SupabaseHouseholdMenuRepository implements HouseholdMenuRepository {
  SupabaseHouseholdMenuRepository(this.client);
  final SupabaseClient client;
  final revisions = <String, int>{};
  String key(String household, String id) => '$household:$id';
  @override
  Future<List<MenuEvent>> load(String household) async {
    final rows = await client
        .from('household_menu_events')
        .select('id,data,revision')
        .eq('household_id', household)
        .eq('deleted', false)
        .order('updated_at')
        .timeout(const Duration(seconds: 15));
    final result = <MenuEvent>[];
    for (final row in rows) {
      final event = MenuEvent.fromJson(
        Map<String, dynamic>.from(row['data'] as Map),
      );
      if (event.id != row['id']) {
        throw const FormatException('Ungültiger Menüschlüssel');
      }
      revisions[key(household, event.id)] = (row['revision'] as num).toInt();
      result.add(event);
    }
    return result;
  }

  @override
  Future<void> save(String household, MenuEvent event) async {
    final result = await client
        .rpc(
          'save_household_menu_event',
          params: {
            'p_household': household,
            'p_id': event.id,
            'p_data': event.toJson(),
            'p_revision': revisions[key(household, event.id)] ?? 0,
          },
        )
        .timeout(const Duration(seconds: 20));
    revisions[key(household, event.id)] = (result as num).toInt();
  }

  @override
  Future<void> remove(String household, String id) async {
    final revision = revisions[key(household, id)];
    if (revision == null) throw StateError('Menü zuerst laden');
    final result = await client
        .rpc(
          'remove_household_menu_event',
          params: {
            'p_household': household,
            'p_id': id,
            'p_revision': revision,
          },
        )
        .timeout(const Duration(seconds: 20));
    revisions[key(household, id)] = (result as num).toInt();
  }
}
