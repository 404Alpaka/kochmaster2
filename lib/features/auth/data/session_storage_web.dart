import 'package:web/web.dart' as web;

import 'auth_callback_uri.dart';
import '../../../core/local_store.dart';
import '../../../core/config/app_config.dart';

String? readSession(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeSession(String key, String? session) {
  try {
    if (session == null) {
      web.window.localStorage.removeItem(key);
    } else {
      web.window.localStorage.setItem(key, session);
    }
  } catch (_) {
    LocalStore.instance.issue.value = 'Änderungen konnten nicht im Browser gespeichert werden. Bitte prüfe die Website-Daten.';
  }
}

Future<void> writeSessionDurable(String key, String value) async {
  web.window.localStorage.setItem(key, value);
}

String? authCallbackCode() => Uri.base.queryParameters['code'];

// Destructive actions must surface a storage failure instead of claiming success.
Future<void> removeSessionValues(Iterable<String> keys) async {
  for (final key in keys) {
    web.window.localStorage.removeItem(key);
  }
}

String? authCallbackError() => authErrorFromUri(Uri.base);
String? authRedirectUrl() => AppConfig.publicAppUrl.isEmpty
    ? authReturnAddress(Uri.base)
    : AppConfig.publicAppUrl;
void clearAuthCallback() {
  web.window.history.replaceState(
    null,
    '',
    withoutAuthCallback(Uri.base).toString(),
  );
}
