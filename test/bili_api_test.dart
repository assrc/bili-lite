import 'dart:convert';

import 'package:bili_lite/src/bili_api.dart';
import 'package:bili_lite/src/session_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemorySessionStore implements SessionStore {
  String? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

http.Response _jsonResponse(Map<String, Object?> data) => http.Response(
  jsonEncode({'code': 0, 'data': data}),
  200,
  headers: const {'content-type': 'application/json'},
);

void main() {
  test('web login validates the cookie before persisting it', () async {
    final store = _MemorySessionStore();
    final api = BiliApi(
      sessionStore: store,
      client: MockClient((request) async {
        expect(request.headers['Cookie'], 'SESSDATA=session; bili_jct=csrf');
        return _jsonResponse({
          'isLogin': true,
          'mid': 42,
          'uname': '测试用户',
          'face': '',
        });
      }),
    );

    final user = await api.loginWithCookie('session', 'csrf');

    expect(user.id, 42);
    expect(store.value, 'SESSDATA=session; bili_jct=csrf');
  });

  test('invalid web login cookie is never persisted', () async {
    final store = _MemorySessionStore();
    final api = BiliApi(
      sessionStore: store,
      client: MockClient((_) async => _jsonResponse({'isLogin': false})),
    );

    await expectLater(
      api.loginWithCookie('expired', ''),
      throwsA(isA<BiliApiException>()),
    );
    expect(store.value, isNull);
  });

  test('space videos use the current WBI endpoint and required flags', () async {
    var requestCount = 0;
    final api = BiliApi(
      client: MockClient((request) async {
        requestCount++;
        if (requestCount == 1) {
          expect(request.url.path, '/x/web-interface/nav');
          return _jsonResponse({
            'wbi_img': {
              'img_url':
                  'https://i0.hdslb.com/bfs/wbi/'
                  'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789ab.png',
              'sub_url':
                  'https://i0.hdslb.com/bfs/wbi/'
                  '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZab.png',
            },
          });
        }

        expect(request.url.path, '/x/space/wbi/arc/search');
        expect(request.url.queryParameters['mid'], '42');
        expect(request.url.queryParameters['pn'], '1');
        expect(request.url.queryParameters['ps'], '30');
        expect(request.url.queryParameters['order'], 'pubdate');
        expect(request.url.queryParameters['index'], '1');
        expect(request.url.queryParameters['platform'], 'web');
        expect(request.url.queryParameters['order_avoided'], 'true');
        expect(request.url.queryParameters['wts'], isNotEmpty);
        expect(request.url.queryParameters['w_rid'], hasLength(32));
        return _jsonResponse({
          'list': {'vlist': <Object?>[]},
        });
      }),
    );

    expect(await api.spaceUserVideos(42), isEmpty);
    expect(requestCount, 2);
  });
}
