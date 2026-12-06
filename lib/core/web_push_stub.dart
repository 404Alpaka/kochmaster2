bool get browserPushSupported => false;
String get browserPushDevice => '';
Future<Map<String, dynamic>> subscribeBrowserPush() async =>
    throw UnsupportedError(
      'Geräte-Push ist in dieser App-Version noch nicht eingerichtet.',
    );
Future<void> unsubscribeBrowserPush() async {}
