import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teaminbox/core/providers.dart';
import 'package:teaminbox/features/inbox/inbox_controller.dart';

import '../support/fake_server.dart';
import '../support/harness.dart';

const link = 'https://wa.me/2250701020304?text=Code%20123456';

/// A signed-in inbox whose server holds [rows]; [send] and [reject] override those answers.
class Inbox {
  Inbox({List<Map<String, Object?>>? rows}) : rows = rows ?? [row(1)] {
    harness = Harness((r) async {
      final path = r.path as String;
      if (path == '/v1/refresh') return (200, pair('a', 'r2'));
      if (path == '/v1/admin/relay-queue') return (200, this.rows);
      if (path.endsWith('/send')) return send(r);
      if (path.endsWith('/reject')) return reject(r);
      if (path == '/v1/step-up') return (200, {'access_token': 'fresh'});
      return (204, null);
    });
  }

  List<Map<String, Object?>> rows;
  late final Harness harness;
  Future<(int, Object?)> Function(dynamic) send = (_) async => (200, {'url': link});
  Future<(int, Object?)> Function(dynamic) reject = (_) async => (204, null);

  Future<void> pump(WidgetTester tester) async {
    await harness.disk.write('r1');
    await harness.pump(tester, start: SessionState.open);
  }

  int get sends => harness.server.calls.where((c) => c.path.endsWith('/send')).length;
  int get loads => harness.server.count('/v1/admin/relay-queue');
}

void main() {
  testWidgets('rows show product, kind, name, masked number and age, oldest first', (tester) async {
    final inbox = Inbox(rows: [
      row(2, product: 'eventafrik', purpose: 'password_reset', name: 'Jean B', created: '2026-12-14T11:55:00'),
      row(1, created: '2026-12-14T10:00:00'),
    ]);
    await inbox.pump(tester);
    for (final text in ['Scolaris · Activation', 'eventAfrik · Password reset', 'Awa K · +225••••10', '2 h', '5 min']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(tester.getTopLeft(find.byKey(const Key('row-1'))).dy, lessThan(tester.getTopLeft(find.byKey(const Key('row-2'))).dy));
  });

  testWidgets('only an activation can be rejected', (tester) async {
    final inbox = Inbox(rows: [row(1, purpose: 'password_reset')]);
    await inbox.pump(tester);
    expect(find.text('Reject'), findsNothing);
  });

  testWidgets('two quick taps on Send make one request', (tester) async {
    final answer = Completer<(int, Object?)>();
    final inbox = Inbox()..send = (_) => answer.future;
    await inbox.pump(tester);
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pump();
    await tester.tap(find.text('Send on WhatsApp'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    answer.complete((200, {'url': link}));
    await tester.pumpAndSettle();
    expect(inbox.sends, 1);
    expect(inbox.harness.opened, hasLength(1));
  });

  testWidgets('send opens the link and the link is nowhere on screen', (tester) async {
    final inbox = Inbox();
    await inbox.pump(tester);
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pumpAndSettle();
    expect(inbox.harness.opened.single.toString(), link);
    expect(find.textContaining('wa.me'), findsNothing);
    expect(find.textContaining('123456'), findsNothing);
    expect(inbox.loads, 2);
  });

  testWidgets('if WhatsApp does not open, Open again reopens the same link without a new send', (tester) async {
    final inbox = Inbox(rows: [row(1, purpose: 'password_reset')])..harness.linksOpen = false;
    await inbox.pump(tester);
    inbox.send = (_) async {
      inbox.rows = []; // the server has already reset the password: the row is gone
      return (200, {'url': link});
    };
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp did not open.'), findsOneWidget);
    inbox.harness.linksOpen = true;
    await tester.tap(find.text('Open again'));
    await tester.pumpAndSettle();
    expect(inbox.sends, 1);
    expect(inbox.harness.opened, [Uri.parse(link), Uri.parse(link)]);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Open again'), findsNothing);
  });

  Future<SessionController> lockNow(WidgetTester tester, Inbox inbox) async {
    final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('inbox'))));
    final session = c.read(sessionProvider.notifier);
    inbox.harness.biometrics.match = false;
    session.lock();
    await tester.pumpAndSettle();
    return session;
  }

  Future<void> unlockNow(WidgetTester tester, Inbox inbox) async {
    inbox.harness.biometrics.match = true;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
  }

  testWidgets('a lock keeps the link for after the fingerprint, and hides it until then', (tester) async {
    final inbox = Inbox(rows: [row(1, purpose: 'password_reset')]);
    await inbox.pump(tester);
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pumpAndSettle();
    await lockNow(tester, inbox);
    expect(find.text('Open again'), findsNothing);
    expect(find.textContaining('Awa K'), findsNothing);
    await unlockNow(tester, inbox);
    await tester.tap(find.text('Open again'));
    await tester.pumpAndSettle();
    expect(inbox.sends, 1);
    expect(inbox.harness.opened, [Uri.parse(link), Uri.parse(link)]);
  });

  testWidgets('a link that arrives while locked is kept, not opened behind the lock', (tester) async {
    final answer = Completer<(int, Object?)>();
    final inbox = Inbox(rows: [row(1, purpose: 'password_reset')])..send = (_) => answer.future;
    await inbox.pump(tester);
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pump();
    await lockNow(tester, inbox);
    answer.complete((200, {'url': link}));
    await tester.pumpAndSettle();
    expect(inbox.harness.opened, isEmpty);
    await unlockNow(tester, inbox);
    await tester.tap(find.text('Open again'));
    await tester.pumpAndSettle();
    expect(inbox.harness.opened, [Uri.parse(link)]);
  });

  for (final how in ['signed out', 'ended by the server']) {
    testWidgets('a session $how drops the link', (tester) async {
      final inbox = Inbox();
      await inbox.pump(tester);
      await tester.tap(find.text('Send on WhatsApp'));
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byKey(const Key('inbox'))));
      expect(c.read(sentLinkProvider), isNotNull);
      final session = c.read(sessionProvider.notifier);
      how == 'signed out' ? unawaited(session.signOut()) : session.ended();
      await tester.pumpAndSettle();
      expect(c.read(sentLinkProvider), isNull);
    });
  }

  testWidgets('a password reset whose answer is lost says what may have happened', (tester) async {
    final inbox = Inbox(rows: [row(1, purpose: 'password_reset')]);
    await inbox.pump(tester);
    inbox.harness.server.offline = true;
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('No connection. The password may already have been reset: if the request is gone, they must ask again.'), findsOneWidget);
  });

  testWidgets('rejecting asks for the code when the server wants a fresh one', (tester) async {
    var fresh = false;
    final inbox = Inbox()..reject = (_) async => fresh ? (204, null) : (403, detail('step_up_required'));
    await inbox.pump(tester);
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reject request'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('step-password')), 'p');
    await tester.enterText(find.byKey(const Key('step-totp')), '654321');
    fresh = true;
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(inbox.harness.server.count('/v1/admin/relay/1/reject'), 2); // refused, then confirmed
    expect(inbox.harness.server.count('/v1/step-up'), 1);
  });

  testWidgets('step_up_required asks password and code, then sends once', (tester) async {
    var fresh = false;
    final inbox = Inbox()..send = (_) async => fresh ? (200, {'url': link}) : (403, detail('step_up_required'));
    await inbox.pump(tester);
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('step-password')), 'Secret-Pass-1');
    await tester.enterText(find.byKey(const Key('step-totp')), '654321');
    fresh = true;
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(inbox.harness.server.count('/v1/step-up'), 1);
    expect(inbox.sends, 2); // the refused try and the confirmed one
    expect(inbox.harness.opened, hasLength(1));
  });

  testWidgets('cancelling the code sends nothing', (tester) async {
    final inbox = Inbox()..send = (_) async => (403, detail('step_up_required'));
    await inbox.pump(tester);
    await tester.tap(find.text('Send on WhatsApp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(inbox.sends, 1);
    expect(inbox.harness.opened, isEmpty);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Send on WhatsApp')).onPressed, isNotNull);
  });

  testWidgets('reject asks to confirm; cancel does nothing', (tester) async {
    final inbox = Inbox();
    await inbox.pump(tester);
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(inbox.harness.server.count('/v1/admin/relay/1/reject'), 0);
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reject request'));
    await tester.pumpAndSettle();
    expect(inbox.harness.server.count('/v1/admin/relay/1/reject'), 1);
  });

  for (final e in {
    'request_closed': 'Already handled.',
    'request_not_found': 'Already handled.',
    'relay_not_allowed_for_privileged': 'Staff account: handle it from the computer.',
  }.entries) {
    testWidgets('${e.key} shows its sentence and reloads', (tester) async {
      final inbox = Inbox()..send = (_) async => (409, detail(e.key));
      await inbox.pump(tester);
      await tester.tap(find.text('Send on WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.text(e.value), findsOneWidget);
      expect(inbox.loads, 2);
    });
  }

  testWidgets('offline: message shown and no old rows kept', (tester) async {
    final inbox = Inbox();
    await inbox.pump(tester);
    inbox.harness.server.offline = true;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('No connection.'), findsOneWidget);
    expect(find.byKey(const Key('row-1')), findsNothing);
    expect(find.text('Nothing is waiting.'), findsNothing);
  });

  testWidgets('an empty queue says so', (tester) async {
    await Inbox(rows: []).pump(tester);
    expect(find.text('Nothing is waiting.'), findsOneWidget);
  });

  testWidgets('200 rows: showing the 200 oldest', (tester) async {
    await Inbox(rows: [for (var i = 1; i <= 200; i++) row(i)]).pump(tester);
    expect(find.text('Showing the 200 oldest.'), findsOneWidget);
  });

  testWidgets('no overflow at 320 px wide with text scale 2.0', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final inbox = Inbox(rows: [row(1, name: 'Marie-Claire Kouassi N’Guessan Ouattara', purpose: 'phone_changed_notice', product: 'supermarket'), row(2)]);
    await inbox.pump(tester);
    await tester.tap(find.text('Send on WhatsApp').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('pull to refresh and coming back to the app both reload', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final inbox = Inbox();
    await inbox.pump(tester);
    await tester.fling(find.byKey(const Key('row-1')), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(inbox.loads, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(inbox.loads, 3);
  });
}
