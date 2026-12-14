import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teaminbox/app.dart';
import 'package:teaminbox/core/biometrics.dart';
import 'package:teaminbox/core/config.dart';
import 'package:teaminbox/core/providers.dart';
import 'package:teaminbox/data/token_store.dart';

import 'fake_server.dart';

class FakeBiometrics implements Biometrics {
  bool enrolled = true;
  bool match = true;

  @override
  Future<bool> available() async => enrolled;

  @override
  Future<bool> confirm(String reason) async => enrolled && match;
}

/// Everything outside the app, replaced: server, disk, fingerprint reader, clock, the browser and WhatsApp.
class Harness {
  Harness(Future<(int, Object?)> Function(dynamic request) handler) : server = FakeServer(handler);

  final FakeServer server;
  final MemoryTokenStore disk = MemoryTokenStore();
  final FakeBiometrics biometrics = FakeBiometrics();
  DateTime now = DateTime.utc(2026, 12, 14, 12);
  bool linksOpen = true;
  final List<Uri> opened = [];
  final Map<String, String> links = {'Scolaris': 'https://scolaris.example/'};

  List<Override> overrides(SessionState start) => [
        configProvider.overrideWithValue(AppConfig.fromValues(authUrl: 'https://auth.test', envName: 'STAGING', links: links)),
        dioProvider.overrideWithValue(server.dio()),
        diskStoreProvider.overrideWithValue(disk),
        biometricsProvider.overrideWithValue(biometrics),
        clockProvider.overrideWithValue(() => now),
        linkOpenerProvider.overrideWithValue((uri) async {
          opened.add(uri);
          return linksOpen;
        }),
        initialSessionProvider.overrideWithValue(start),
      ];

  ProviderContainer container({SessionState start = SessionState.signedOut}) {
    final c = ProviderContainer(overrides: overrides(start));
    addTearDown(c.dispose);
    return c;
  }

  Future<ProviderContainer> pump(WidgetTester tester, {SessionState start = SessionState.signedOut}) async {
    await tester.pumpWidget(ProviderScope(overrides: overrides(start), child: const TeamInboxApp()));
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }
}
