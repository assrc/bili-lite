import 'package:bili_lite/src/login_cookie_probe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds HttpOnly SESSDATA through the native cookie store', () async {
    final probe = LoginCookieProbe(
      readDocumentCookies: () async => 'bili_jct=csrf',
      readNativeCookies: () async => {
        'SESSDATA': 'session',
        'bili_jct': 'csrf',
      },
    );

    final credentials = await probe.read();

    expect(credentials, isNotNull);
    expect(credentials!.sessdata, 'session');
    expect(credentials.biliJct, 'csrf');
  });

  test(
    'does not require the native store for JavaScript-visible cookies',
    () async {
      var nativeRead = false;
      final probe = LoginCookieProbe(
        readDocumentCookies: () async => 'SESSDATA=session; bili_jct=csrf',
        readNativeCookies: () async {
          nativeRead = true;
          return null;
        },
      );

      final credentials = await probe.read();

      expect(credentials?.sessdata, 'session');
      expect(credentials?.biliJct, 'csrf');
      expect(nativeRead, isFalse);
    },
  );

  test(
    'keeps JavaScript cookies when the native store is unavailable',
    () async {
      final probe = LoginCookieProbe(
        readDocumentCookies: () async => 'SESSDATA=session',
        readNativeCookies: () async => throw StateError('unavailable'),
      );

      final credentials = await probe.read();

      expect(credentials?.sessdata, 'session');
      expect(credentials?.biliJct, isEmpty);
    },
  );

  test(
    'falls back to native cookies when JavaScript evaluation fails',
    () async {
      final probe = LoginCookieProbe(
        readDocumentCookies: () async => throw StateError('page unavailable'),
        readNativeCookies: () async => {'SESSDATA': 'session'},
      );

      final credentials = await probe.read();

      expect(credentials?.sessdata, 'session');
    },
  );
}
