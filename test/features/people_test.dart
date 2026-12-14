import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teaminbox/core/providers.dart';

import '../support/fake_server.dart';
import '../support/harness.dart';

class People {
  People() {
    harness = Harness((r) async {
      final path = r.path as String;
      if (path == '/v1/refresh') return (200, pair('a', 'r2'));
      if (path == '/v1/admin/relay-queue') return (200, <Object>[]);
      if (path == '/v1/step-up') {
        fresh = true;
        return (200, {'access_token': 'fresh'});
      }
      if (path == '/v1/admin/users/search') return search();
      if (path.endsWith('/disable')) return disable();
      return (204, null);
    });
  }

  late final Harness harness;
  bool fresh = false;
  bool disabled = false;
  late Future<(int, Object?)> Function() search = () async => (200, {
        'id': 'u1',
        'display_name': 'Awa K',
        'status': disabled ? 'disabled' : 'active',
        'phone_masked': '+225••••10',
        'memberships': [
          {'product': 'scolaris', 'role': 'parent'},
          {'product': 'eventafrik', 'role': 'organizer'},
        ],
      });
  late Future<(int, Object?)> Function() disable = () async {
    if (!fresh) return (403, detail('step_up_required'));
    disabled = true;
    return (204, null);
  };

  Future<void> pump(WidgetTester tester, {String? tab}) async {
    await harness.disk.write('r1');
    await harness.pump(tester, start: SessionState.open);
    if (tab != null) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }
  }

  Future<void> find_(WidgetTester tester) async {
    await pump(tester, tab: 'Find a person');
    await tester.enterText(find.byKey(const Key('phone')), '0701020304');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('search shows name, state, masked number, products and roles', (tester) async {
    await People().find_(tester);
    for (final text in ['Awa K', 'active · +225••••10', 'Scolaris: parent', 'eventAfrik: organizer']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('nobody found and a bad number have their own sentence', (tester) async {
    final people = People()..search = () async => (404, detail('user_not_found'));
    await people.find_(tester);
    expect(find.text('Nobody has this number.'), findsOneWidget);
    people.search = () async => (400, detail('invalid_phone'));
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('This is not a valid phone number.'), findsOneWidget);
    expect(find.text('Nobody has this number.'), findsNothing);
  });

  testWidgets('switching off needs a reason of 10 characters, then the code, then shows disabled', (tester) async {
    final people = People();
    await people.find_(tester);
    await tester.tap(find.text('Switch off'));
    await tester.pumpAndSettle();
    FilledButton confirm() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Switch off account'));
    expect(confirm().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('reason')), '123456789   ');
    await tester.pump();
    expect(confirm().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('reason')), 'stolen phone');
    await tester.pump();
    await tester.tap(find.text('Switch off account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('step-password')), 'p');
    await tester.enterText(find.byKey(const Key('step-totp')), '654321');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('disabled · +225••••10'), findsOneWidget);
    expect(find.text('Switch off'), findsNothing);
    final sent = people.harness.server.calls.lastWhere((c) => c.path.endsWith('/disable'));
    expect(sent.data, {'note': 'stolen phone'});
  });

  testWidgets('a staff account is handled from the computer', (tester) async {
    final people = People()..disable = () async => (403, detail('super_admin_only'));
    await people.find_(tester);
    await tester.tap(find.text('Switch off'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reason')), 'stolen phone');
    await tester.pump();
    await tester.tap(find.text('Switch off account'));
    await tester.pumpAndSettle();
    expect(find.text('Staff account: handle it from the computer.'), findsOneWidget);
  });

  testWidgets('there is no button to switch an account back on', (tester) async {
    final people = People()..disabled = true;
    await people.find_(tester);
    expect(find.text('disabled · +225••••10'), findsOneWidget);
    for (final label in ['Switch off', 'Switch on', 'Enable']) {
      expect(find.text(label), findsNothing);
    }
  });

  testWidgets('products lists one button per configured link and opens it', (tester) async {
    final people = People();
    people.harness.links['eventAfrik'] = 'https://eventafrik.example/equipe';
    await people.pump(tester, tab: 'Products');
    expect(find.text('Open Scolaris'), findsOneWidget);
    await tester.tap(find.text('Open eventAfrik'));
    await tester.pumpAndSettle();
    expect(people.harness.opened.single, Uri.parse('https://eventafrik.example/equipe'));
  });

  testWidgets('settings shows the server; sign out clears the token and returns to sign-in', (tester) async {
    final people = People();
    await people.pump(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('https://auth.test'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(await people.harness.disk.read(), isNull);
    expect(find.text('Sign in'), findsOneWidget);
    expect(people.harness.server.count('/v1/logout'), 1);
  });
}
