import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'auth_callback_uri.dart';

class NativeAuthLinks {
  NativeAuthLinks({MethodChannel? channel})
    : channel = channel ?? const MethodChannel('mise/auth_links');
  final MethodChannel channel;
  bool active = false;
  Future<void> start(Future<void> Function(Uri) receive) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    active = true;
    Future<void> accept(dynamic value) async {
      final uri = value is String ? Uri.tryParse(value) : null;
      if (active && uri != null && isNativeAuthCallback(uri)) {
        await receive(uri);
      }
    }

    channel.setMethodCallHandler((call) async {
      if (call.method == 'authLink') await accept(call.arguments);
    });
    try {
      await accept(await channel.invokeMethod<String>('getInitialLink'));
    } on MissingPluginException {
      /* Desktop/widget tests have no native link bridge. */
    } on PlatformException {
      /* The regular sign-in screen stays available. */
    }
  }

  void dispose() {
    active = false;
    channel.setMethodCallHandler(null);
  }
}
