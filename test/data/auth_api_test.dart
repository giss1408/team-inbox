import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teaminbox/data/auth_api.dart';
import 'package:teaminbox/data/token_store.dart';

import '../support/fake_server.dart';

void main() {
  late MemoryTokenStore store;
  late int ended;

  AuthApi api(FakeServer server) => AuthApi(server.dio(), store, onSessionEnded: () => ended++);

  setUp(() {
    store = MemoryTokenStore();
    ended = 0;
  });

  Matcher apiError(String code) => throwsA(isA<ApiError>().having((e) => e.code, 'code', code));

  test('login stores only the refresh token', () async {
    final server = FakeServer((r) async => (200, pair('a1', 'r1')));
    final session = await api(server).login('me@example.com', 'Secret-Pass-1', '123456');
    expect(session.role, 'support');
    expect(await store.read(), 'r1');
    expect(store.writes.join(), isNot(contains('Secret-Pass-1')));
    expect(server.calls.single.data, {'email': 'me@example.com', 'password': 'Secret-Pass-1', 'product': 'auth', 'app': 'admin', 'totp': '123456'});
  });

  test('a role other than support is refused and logged out', () async {
    final server = FakeServer((r) async => r.path == '/v1/login' ? (200, pair('a1', 'r1', role: 'super_admin')) : (204, null));
    await expectLater(api(server).login('me@example.com', 'p', '123456'), apiError('not_support'));
    expect(server.count('/v1/logout'), 1);
    expect(await store.read(), isNull);
  });

  test('two calls hitting 401 refresh once', () async {
    final server = FakeServer((r) async => (500, null));
    server.handler = (r) async {
      if (r.path == '/v1/login') return (200, pair('old', 'r1'));
      if (r.path == '/v1/refresh') {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return (200, pair('new', 'r2'));
      }
      return r.headers['Authorization'] == 'Bearer new' ? (200, [row(1)]) : (401, detail('invalid_token'));
    };
    final a = api(server);
    await a.login('me@example.com', 'p', '123456');
    final both = await Future.wait([a.queue(), a.queue()]);
    expect(both.map((q) => q.single.id), [1, 1]);
    expect(server.count('/v1/refresh'), 1);
    expect(await store.read(), 'r2');
  });

  test('a refused refresh ends the session', () async {
    await store.write('r1');
    final server = FakeServer((r) async => r.path == '/v1/refresh' ? (401, detail('session_expired')) : (401, detail('invalid_token')));
    final a = api(server);
    await expectLater(a.queue(), apiError('session_expired'));
    expect(await store.read(), isNull);
    expect(ended, 1);
  });

  test('a wrong password at step-up does not renew or end the session', () async {
    final server = FakeServer((r) async => r.path == '/v1/login' ? (200, pair('a1', 'r1')) : (401, detail('invalid_credentials')));
    final a = api(server);
    await a.login('me@example.com', 'p', '123456');
    await expectLater(a.stepUp('wrong', '000000'), apiError('invalid_credentials'));
    expect(server.count('/v1/refresh'), 0);
    expect(ended, 0);
    expect(await store.read(), 'r1');
  });

  test('step-up uses the new access token and keeps the refresh token', () async {
    final server = FakeServer((r) async {
      if (r.path == '/v1/login') return (200, pair('a1', 'r1'));
      if (r.path == '/v1/step-up') return (200, {'access_token': 'fresh'});
      return (204, null);
    });
    final a = api(server);
    await a.login('me@example.com', 'p', '123456');
    await a.stepUp('p', '654321');
    await a.reject(5);
    expect(server.calls.last.headers['Authorization'], 'Bearer fresh');
    expect(await store.read(), 'r1');
  });

  test('server times without a zone are UTC', () async {
    await store.write('r1');
    final server = FakeServer((r) async => r.path == '/v1/refresh' ? (200, pair('a', 'r2')) : (200, [row(1, created: '2026-12-14T10:00:00')]));
    final a = api(server);
    await a.resume();
    expect((await a.queue()).single.createdAt, DateTime.utc(2026, 12, 14, 10));
  });

  test('after a password change the session is renewed', () async {
    final server = FakeServer((r) async {
      if (r.path == '/v1/login') return (200, pair('a1', 'r1', mustChange: true));
      if (r.path == '/v1/refresh') return (200, pair('a2', 'r2'));
      return (204, null);
    });
    final a = api(server);
    expect((await a.login('me@example.com', 'Temp-Pass-1', '123456')).mustChangePassword, isTrue);
    await a.changePassword('Temp-Pass-1', 'Brand-New-Pass-1');
    expect([for (final c in server.calls) c.path], ['/v1/login', '/v1/password/change', '/v1/refresh']);
    expect(await store.read(), 'r2');
  });

  test('a network failure is ApiError offline and keeps the session', () async {
    await store.write('r1');
    final server = FakeServer((r) async => (200, null))..offline = true;
    await expectLater(api(server).resume(), apiError('offline'));
    expect(await store.read(), 'r1');
    expect(ended, 0);
  });

  test('send returns only wa.me https links', () async {
    var url = 'https://wa.me/2250701020304?text=code';
    await store.write('r1');
    final server = FakeServer((r) async => r.path == '/v1/refresh' ? (200, pair('a', 'r2')) : (200, {'url': url}));
    final a = api(server);
    await a.resume();
    expect((await a.send(1)).host, 'wa.me');
    for (final bad in ['https://evil.example/x', 'http://wa.me/1', 'intent://wa.me/1', 'https://wa.me.evil.example/1']) {
      url = bad;
      await expectLater(a.send(1), apiError('bad_link'), reason: bad);
    }
  });

  test('a person is read with products and roles; disable sends the reason', () async {
    await store.write('r1');
    final server = FakeServer((r) async {
      if (r.path == '/v1/refresh') return (200, pair('a', 'r2'));
      if (r.path == '/v1/admin/users/search') {
        return (200, {
          'id': 'u1',
          'display_name': 'Awa K',
          'status': 'active',
          'phone_masked': '+225••••10',
          'memberships': [
            {'product': 'scolaris', 'role': 'parent'}
          ],
        });
      }
      return (204, null);
    });
    final a = api(server);
    await a.resume();
    final person = await a.findByPhone('0701020304');
    expect(person.memberships, [('scolaris', 'parent')]);
    expect(server.calls.last.queryParameters, {'phone': '0701020304'});
    await a.disable('u1', 'stolen phone');
    expect(server.calls.last.path, '/v1/admin/users/u1/disable');
    expect(server.calls.last.data, {'note': 'stolen phone'});
  });
}
