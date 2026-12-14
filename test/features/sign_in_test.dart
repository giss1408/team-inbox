import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:teaminbox/core/providers.dart';

import '../support/harness.dart';

const warning = 'Add a fingerprint in Android settings, or you’ll be signed out when you leave the app.';

void main() {
  Harness harness() => Harness((r) async => (204, null));

  testWidgets('without a fingerprint, sign-in says what will happen', (tester) async {
    final h = harness()..biometrics.enrolled = false;
    await h.pump(tester);
    expect(find.text(warning), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull); // a warning, not a block
  });

  testWidgets('with a fingerprint there is no warning', (tester) async {
    await harness().pump(tester);
    expect(find.text(warning), findsNothing);
  });

  testWidgets('the warning goes once a fingerprint was added and the app comes back', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final h = harness()..biometrics.enrolled = false;
    await h.pump(tester);
    expect(find.text(warning), findsOneWidget);
    h.biometrics.enrolled = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(warning), findsNothing);
  });

  testWidgets('the logo is on the sign-in screen', (tester) async {
    await harness().pump(tester);
    expect(find.byKey(const Key('logo')), findsOneWidget);
  });

  testWidgets('the logo is on the lock screen', (tester) async {
    final h = harness()..biometrics.match = false;
    await h.disk.write('r1');
    await h.pump(tester, start: SessionState.locked);
    expect(find.byKey(const Key('logo')), findsOneWidget);
  });
}
