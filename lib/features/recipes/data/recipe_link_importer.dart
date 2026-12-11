import 'package:supabase/supabase.dart';

abstract class RecipeLinkImporter {
  Future<String> load(String url);
}

class SupabaseRecipeLinkImporter implements RecipeLinkImporter {
  SupabaseRecipeLinkImporter(this.client);
  final SupabaseClient client;
  @override
  Future<String> load(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.hasAuthority && uri.userInfo.isNotEmpty) {
      throw const FormatException(
        'Bitte einen gültigen https-Rezept-Link eingeben.',
      );
    }
    try {
      final response = await client.functions
          .invoke('recipe-import', body: {'url': url})
          .timeout(const Duration(seconds: 20));
      final text = response.data is Map ? response.data['text'] : null;
      if (text is! String || text.trim().isEmpty) {
        throw const FormatException(
          'Kein Rezept erkannt. Bitte Rezepttext einfügen.',
        );
      }
      return text;
    } on FunctionException catch (error) {
      final message = error.details is Map ? error.details['error'] : null;
      throw FormatException(
        message is String ? message : 'Der Linkimport ist noch nicht verfügbar. Bitte Rezepttext einfügen.',
      );
    }
  }
}
