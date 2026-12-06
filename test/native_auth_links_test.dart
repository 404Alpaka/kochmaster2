import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kochmaster/features/auth/data/native_auth_links.dart';
import 'package:kochmaster/features/auth/data/auth_callback_uri.dart';

class LinkChannel extends MethodChannel {
  LinkChannel() : super('test.auth.links');
  Future<dynamic> Function(MethodCall)? handler;
  String? initial;
  @override
  void setMethodCallHandler(Future<dynamic> Function(MethodCall)? handler) =>
      this.handler = handler;
  @override
  Future<T?> invokeMethod<T>(String method, [dynamic arguments]) async {
    expect(method, 'getInitialLink');
    return initial as T?;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Native auth callbacks accept only the configured destination and a single code', () {
    expect(
      isNativeAuthCallback(Uri.parse('mise://auth-callback/?code=one')),
      isTrue,
    );
    for (final link in [
      'https://evil.test/?code=one',
      'mise://other/?code=one',
      'mise://auth-callback/other?code=one',
      'mise://auth-callback/?code=one&code=two',
      'mise://user@auth-callback/?code=one',
    ]) {
      expect(isNativeAuthCallback(Uri.parse(link)), isFalse);
    }
  });
  test('Cold and warm native links are delivered, foreign links and disposed receivers are ignored', () async {
    final channel = LinkChannel()..initial = 'mise://auth-callback/?code=cold';
    final links = NativeAuthLinks(channel: channel);
    final received = <Uri>[];
    await links.start((uri) async => received.add(uri));
    await channel.handler!(
      const MethodCall('authLink', 'mise://auth-callback/?code=warm'),
    );
    await channel.handler!(
      const MethodCall('authLink', 'https://foreign.test/?code=evil'),
    );
    expect(received.map((uri) => uri.queryParameters['code']), [
      'cold',
      'warm',
    ]);
    links.dispose();
    expect(channel.handler, isNull);
  });
}
