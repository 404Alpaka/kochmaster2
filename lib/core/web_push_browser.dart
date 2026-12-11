import 'dart:convert';
import 'dart:js_interop';

@JS('miseWebPush.supported')
external JSBoolean _supported();
@JS('miseWebPush.subscribe')
external JSPromise<JSString> _subscribe(JSString key);
@JS('miseWebPush.unsubscribe')
external JSPromise<JSAny?> _unsubscribe();
@JS('miseWebPush.device')
external JSString _device();
String get browserPushDevice {
  try {
    return _device().toDart;
  } catch (_) {
    return '';
  }
}

bool get browserPushSupported {
  try {
    return _supported().toDart;
  } catch (_) {
    return false;
  }
}

Future<Map<String, dynamic>> subscribeBrowserPush() async => jsonDecode(
  (await _subscribe(
    const String.fromEnvironment('WEB_PUSH_PUBLIC_KEY').toJS,
  ).toDart).toDart,
) as Map<String, dynamic>;
Future<void> unsubscribeBrowserPush() async {
  try {
    await _unsubscribe().toDart;
  } catch (_) {
    /* A revoked browser subscription cannot receive further messages. */
  }
}
