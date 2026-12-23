import 'dart:convert';

import 'package:supabase/supabase.dart';

import '../../../core/local_store.dart';
import '../domain/retail_products.dart';

class RetailProductRepository {
  RetailProductRepository(this.client);
  final SupabaseClient client;
  String get _cacheKey => 'retail-products-v1:${client.rest.url}';

  Future<List<RetailProduct>> load({bool review = false}) async {
    final products = <RetailProduct>[];
    for (var offset = 0; ; offset += 500) {
      final query = client
          .from('retail_products')
          .select(
            'id,retailer,label,ingredient_id,ean,pack_quantity,pack_unit,approved',
          );
      final rows = await (review ? query : query.eq('approved', true))
          .order('id')
          .range(offset, offset + 499)
          .timeout(const Duration(seconds: 5));
      for (final row in rows) {
        if (review || row['approved'] == true) {
          products.add(RetailProduct.fromJson(row));
        }
      }
      if (rows.length < 500) return products;
    }
  }

  Future<List<RetailProduct>> published({bool offline = false}) async {
    if (!offline) {
      try {
        final rows = await load().timeout(const Duration(seconds: 6));
        LocalStore.instance.writeLater(
          _cacheKey,
          jsonEncode({
            'time': DateTime.now().millisecondsSinceEpoch,
            'rows': [
              for (final p in rows) {...p.toJson(), 'id': p.id},
            ],
          }),
        );
        return rows;
      } on Exception {
        // Keep receipt imports usable before migration and during outages.
      }
    }
    try {
      final data =
          jsonDecode(LocalStore.instance.read(_cacheKey) ?? '{}') as Map;
      final time = data['time'] as int?;
      if (time == null ||
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(time)) >
              const Duration(days: 7)) {
        return [];
      }
      return [
        for (final row in data['rows'] as List)
          if (row['approved'] == true) RetailProduct.fromJson(row),
      ];
    } catch (_) {
      return [];
    }
  }

  // Compare every reviewed field server-side so a concurrent edit stays private.
  Future<int> approveDrafts(List<RetailProduct> drafts) async {
    var count = 0;
    for (final p in drafts) {
      if (p.approved || p.id == null) continue;
      try {
        var query = client
            .from('retail_products')
            .update({'approved': true})
            .eq('id', p.id!);
        for (final e in p.toJson().entries) {
          query = e.value == null
              ? query.isFilter(e.key, null)
              : query.eq(e.key, e.value);
        }
        final row = await query
            .select('id')
            .timeout(const Duration(seconds: 8));
        if (row.length == 1) count++;
      } on PostgrestException {
        continue;
      } on Exception {
        break;
      }
    }
    LocalStore.instance.writeLater(_cacheKey, null);
    return count;
  }

  Future<void> save(RetailProduct p) async {
    final table = client.from('retail_products');
    if (p.id == null) {
      await table.insert(p.toJson()).select('id').single();
    } else {
      await table.update(p.toJson()).eq('id', p.id!).select('id').single();
    }
    LocalStore.instance.writeLater(_cacheKey, null);
  }
}
