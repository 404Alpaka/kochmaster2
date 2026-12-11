import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase/supabase.dart';
import 'package:kochmaster/features/recipes/data/supabase_recipe_repository.dart';

Map<String, dynamic> catalogRow(int index) => {
  'id': 'recipe-$index',
  'name': 'Gericht $index',
  'prep_minutes': 25,
  'servings': 2,
  'steps': ['Kochen.'],
  'recipe_ingredients': <dynamic>[],
};

void main() {
  test('Alle Katalogseiten werden mit stabiler Sortierung geladen', () async {
    final offsets = <int>[];
    final transport = MockClient((request) async {
      if (request.url.path.endsWith('recipe_popularity')) {
        return http.Response('[]', 200, request: request);
      }
      expect(
        request.url.queryParameters['order'],
        'name.asc.nullslast,id.asc.nullslast',
      );
      final offset = int.parse(request.url.queryParameters['offset']!);
      expect(request.url.queryParameters['limit'], '100');
      offsets.add(offset);
      return http.Response(
        jsonEncode([
          for (var n = offset; n < offset + 100 && n < 225; n++) catalogRow(n),
        ]),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: transport,
    );
    addTearDown(client.dispose);
    final recipes = await SupabaseRecipeRepository(client).getAll();
    expect(offsets, [0, 100, 200]);
    expect(recipes, hasLength(225));
    expect(recipes.map((r) => r.id).toSet(), hasLength(225));
    expect(recipes.last.id, 'recipe-224');
  });

  test(
    'Fehler auf einer Folgeseite liefert keinen unvollständigen Katalog',
    () async {
      final transport = MockClient((request) async {
        if (request.url.path.endsWith('recipe_popularity')) {
          return http.Response('[]', 200, request: request);
        }
        if (request.url.queryParameters['offset'] != '0') {
          return http.Response(
            jsonEncode({'code': 'XX000', 'message': 'offline'}),
            500,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode([for (var n = 0; n < 100; n++) catalogRow(n)]),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      await expectLater(
        SupabaseRecipeRepository(client).getAll(),
        throwsA(isA<PostgrestException>()),
      );
    },
  );
}
