import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teaminbox/core/providers.dart';

import '../support/fake_server.dart';
import '../support/harness.dart';

Future<(int, Object?)> ok(dynamic r) async => switch (r.path as String) {
      '/v1/login' => (200, pair('a1', 'r1')),
      '/v1/refresh' => (200, pair('a2', 'r2')),
      '/v1/admin/relay-queue' => (200, <Object>[]),
      _ => (204, null),
    };

void main() {
  SessionController controller(dynamic c) => c.read(sessionProvider.notifier) as SessionController;

  test('a stored token starts locked, never open', () async {
    final h = Harness(ok);
    await h.disk.write('r1');
    expect(await startState(h.disk, h.biometrics), SessionState.locked);
  });

  test('nothing stored starts signed out', () async {
    final h = Harness(ok);
    expect(await startState(h.disk, h.biometrics), SessionState.signedOut);
  });

  test('a stored token without a fingerprint is thrown away', () async {
    final h = Harness(ok)..biometrics.enrolled = false;
    await h.disk.write('r1');
    expect(await startState(h.disk, h.biometrics), SessionState.signedOut);
    expect(await h.disk.read(), isNull);
  });

  test('unlock with a matching fingerprint opens', () async {
    final h = Harness(ok);
    await h.disk.write('r1');
    final c = h.container(start: SessionState.locked);
    await controller(c).unlock();
    expect(c.read(sessionProvider), SessionState.open);
    expect(await h.disk.read(), 'r2');
  });

  test('a failed or cancelled fingerprint stays locked and asks the server nothing', () async {
    final h = Harness(ok)..biometrics.match = false;
    await h.disk.write('r1');
    final c = h.container(start: SessionState.locked);
    await controller(c).unlock();
    expect(c.read(sessionProvider), SessionState.locked);
    expect(h.server.calls, isEmpty);
  });

  test('unlocking a session ended elsewhere goes back to sign-in', () async {
    final h = Harness((r) async => (401, detail('session_expired')));
    await h.disk.write('r1');
    final c = h.container(start: SessionState.locked);
    await controller(c).unlock();
    expect(c.read(sessionProvider), SessionState.signedOut);
    expect(await h.disk.read(), isNull);
  });

  test('no fingerprint enrolled: nothing is kept on the phone, the session still works', () async {
    final h = Harness(ok)..biometrics.enrolled = false;
    final c = h.container();
    await controller(c).signIn('me@example.com', 'Secret-Pass-1', '123456');
    expect(c.read(sessionProvider), SessionState.open);
    expect(await h.disk.read(), isNull);
    await c.read(apiProvider).changePassword('a', 'b'); // needs the refresh token, held in memory only
    expect(await h.disk.read(), isNull);
  });

  test('59 seconds in the background stays open, 60 seconds locks', () async {
    final h = Harness(ok);
    await h.disk.write('r1');
    final c = h.container(start: SessionState.open);
    final t = DateTime.utc(2026, 12, 14, 12);
    controller(c)
      ..onPaused(t)
      ..onResumed(t.add(const Duration(seconds: 59)));
    expect(c.read(sessionProvider), SessionState.open);
    controller(c)
      ..onPaused(t)
      ..onResumed(t.add(const Duration(seconds: 60)));
    expect(c.read(sessionProvider), SessionState.locked);
  });

  test('a temporary password goes to the new-password screen, then opens', () async {
    var changed = false;
    final h = Harness((r) async => switch (r.path as String) {
          '/v1/login' => (200, pair('a1', 'r1', mustChange: true)),
          '/v1/refresh' => (200, pair('a2', 'r2', mustChange: !changed)),
          _ => (204, null),
        });
    final c = h.container();
    await controller(c).signIn('me@example.com', 'Temp-Pass-1', '123456');
    expect(c.read(sessionProvider), SessionState.mustChangePassword);
    changed = true;
    await controller(c).changePassword('Temp-Pass-1', 'Brand-New-Pass-1');
    expect(c.read(sessionProvider), SessionState.open);
  });

  testWidgets('a stored session shows the lock screen and unlocks by fingerprint', (tester) async {
    final h = Harness(ok)..biometrics.match = false;
    await h.disk.write('r1');
    await h.pump(tester, start: SessionState.locked);
    expect(find.text('Unlock'), findsOneWidget);
    expect(find.byKey(const Key('inbox')), findsNothing);
    h.biometrics.match = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inbox')), findsOneWidget);
  });

  testWidgets('Android back on the lock screen does not show the inbox', (tester) async {
    final h = Harness(ok)..biometrics.match = false;
    await h.disk.write('r1');
    final c = await h.pump(tester, start: SessionState.open);
    expect(find.byKey(const Key('inbox')), findsOneWidget);
    controller(c).lock();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inbox')), findsNothing);
    expect(c.read(sessionProvider), SessionState.locked);
  });

  testWidgets('a dialog open at lock time is gone behind the lock screen', (tester) async {
    final h = Harness(ok)..biometrics.match = false;
    await h.disk.write('r1');
    final c = await h.pump(tester, start: SessionState.open);
    showDialog<void>(context: tester.element(find.byKey(const Key('inbox'))), builder: (_) => const AlertDialog(content: Text('secret dialog')));
    await tester.pumpAndSettle();
    controller(c).lock();
    await tester.pumpAndSettle();
    expect(find.text('secret dialog'), findsNothing);
  });

  testWidgets('the environment banner is on the sign-in, lock and inbox screens', (tester) async {
    final h = Harness(ok)..biometrics.match = false;
    final c = await h.pump(tester);
    expect(find.text('STAGING'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('email')), 'me@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'Secret-Pass-1');
    await tester.enterText(find.byKey(const Key('totp')), '123456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('inbox')), findsOneWidget);
    expect(find.text('STAGING'), findsOneWidget);
    controller(c).lock();
    await tester.pumpAndSettle();
    expect(find.text('STAGING'), findsOneWidget);
  });

  testWidgets('each sign-in refusal has its own sentence and the secrets are cleared', (tester) async {
    var code = '';
    var status = 401;
    final h = Harness((r) async => (status, detail(code)));
    await h.pump(tester);
    const sentences = {
      'invalid_credentials': 'Wrong email or password.',
      'invalid_totp': 'Wrong or already used code. Wait for the next one.',
      'login_locked': 'Too many attempts. Try again in 15 minutes.',
      'totp_not_set_up': 'No authenticator is set up for this account. A super admin must reset it.',
    };
    for (final e in sentences.entries) {
      code = e.key;
      status = code == 'login_locked' ? 429 : 401;
      await tester.enterText(find.byKey(const Key('email')), 'me@example.com');
      await tester.enterText(find.byKey(const Key('password')), 'Secret-Pass-1');
      await tester.enterText(find.byKey(const Key('totp')), '123456');
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text(e.value), findsOneWidget, reason: e.key);
      expect(find.text('Secret-Pass-1'), findsNothing);
      expect(find.text('123456'), findsNothing);
    }
  });
}
