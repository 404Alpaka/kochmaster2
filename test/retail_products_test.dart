import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';
import 'package:kochmaster/features/shopping/data/retail_product_repository.dart';
import 'package:kochmaster/features/shopping/domain/retail_products.dart';
import 'package:kochmaster/features/meal_planning/domain/receipt_parser.dart';

void main() {
  const product = RetailProduct(
    retailer: 'LIDL',
    label: 'Alpenrahmbutter',
    ingredientId: 'butter',
    pack: (250.0, 'g'),
    ean: '4006381333931',
    approved: true,
  );
  const draft = RetailProduct(
    retailer: 'ALDI',
    label: 'Butter',
    ingredientId: 'butter',
  );
  const names = {'butter': 'Butter', 'other': 'Sonstiges'};
  test('Receipt retailer and pack quantities', () {
    for (final shop in supportedRetailers) {
      expect(parseReceipt('$shop\nTest 1,99 B\nSUMME 1,99').merchant, shop);
    }
    expect(product.amountFor('2 Packungen'), '500 g');
    expect(product.amountFor('0,35 kg'), isNull);
    expect(product.amountFor('1,5 Packungen'), isNull);
    expect(
      () =>
          RetailProduct.fromJson({...product.toJson(), 'ean': '4006381333932'}),
      throwsFormatException,
    );
  });
  test('Only reviewed retailer labels match, conflicting codes and suggestions stay open', () {
    final index = RetailIndex([product, draft], names);
    expect(index.byLabel('LIDL', 'ALPENRAHMBUTTER'), product);
    expect(index.byLabel('ALDI', product.label), isNull);
    expect(index.byLabel('ALDI', draft.label), isNull);
    expect(index.byBarcode(product.ean!), product);
    expect(index.suggest('Alpenrahmbuttar'), 'butter');
    final conflict = RetailProduct.fromJson({
      ...product.toJson(),
      'retailer': 'ALDI',
      'ingredient_id': 'other',
    });
    final both = RetailIndex([product, conflict], names);
    expect(both.byBarcode(product.ean!), isNull);
    expect(both.suggest('Alpenrahmbuttar'), isNull);
  });
  test(
    'Published catalog only caches approved rows for offline access',
    () async {
      var requests = 0;
      final client = SupabaseClient(
        'https://retail-test.supabase.co',
        'public-key',
        httpClient: MockClient((request) async {
          requests++;
          expect(request.url.queryParameters['approved'], 'eq.true');
          return http.Response.bytes(
            utf8.encode(jsonEncode([product, draft])),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final repo = RetailProductRepository(client);
      expect((await repo.published()).single.label, product.label);
      expect((await repo.published(offline: true)).single.pack, product.pack);
      expect(requests, 1);
    },
  );
}
