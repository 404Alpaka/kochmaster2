import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';
import 'package:kochmaster/features/shopping/data/retail_product_repository.dart';
import 'package:kochmaster/features/shopping/presentation/retail_admin_page.dart';

void main() {
  testWidgets(
    'Review excludes conflicting codes, supports cancel and reports concurrent edits',
    (tester) async {
      var writes = 0;
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://retail-admin.supabase.co',
          'public-key',
          httpClient: MockClient((request) async {
            Object data = [
              for (var i = 1; i <= 4; i++)
                {
                  'id': '$i',
                  'label': 'Artikel $i',
                  'ingredient_id': 'a',
                  'retailer': 'REWE',
                  'approved': false,
                  'ean': i > 2 ? '4006381333931' : null,
                  'pack_quantity': i > 2 ? 100 * i : null,
                  'pack_unit': i > 2 ? 'g' : null,
                },
            ];
            if (request.method == 'PATCH') {
              writes++;
              final params = request.url.queryParameters;
              expect(params['approved'], 'eq.false');
              expect(params['ean'], 'is.null');
              expect(params['label'], 'eq.Artikel $writes');
              expect(jsonDecode(request.body), {'approved': true});
              data = writes == 1
                  ? [
                      {'id': '1'},
                    ]
                  : [];
            }
            return http.Response(
              jsonEncode(data),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ))!;
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(client.dispose);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: RetailAdminPage(
            repository: RetailProductRepository(client),
            ingredients: const {'a': 'Butter'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('EAN-Konflikt'), findsNWidgets(2));
      final boxes = find.byType(Checkbox);
      expect(boxes, findsNWidgets(2));
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(boxes.first);
      await tap(boxes.last);
      await tap(find.text('Auswahl prüfen (2)'));
      await tap(find.text('Abbrechen'));
      expect(writes, 0);
      await tap(find.text('Auswahl prüfen (2)'));
      await tap(find.text('2 freigeben'));
      expect(writes, 2);
      expect(
        find.textContaining('1 von 2 Freigaben bestätigt'),
        findsOneWidget,
      );
    },
  );
}
