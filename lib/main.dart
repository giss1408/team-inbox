import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/biometrics.dart';
import 'core/config.dart';
import 'core/providers.dart';
import 'data/token_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment(); // a build without its env file must not start
  final disk = KeystoreTokenStore();
  final biometrics = DeviceBiometrics();
  final start = await startState(disk, biometrics);
  runApp(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      configProvider.overrideWithValue(config),
      diskStoreProvider.overrideWithValue(disk),
      biometricsProvider.overrideWithValue(biometrics),
      initialSessionProvider.overrideWithValue(start),
    ],
    child: const TeamInboxApp(),
  ));
}
