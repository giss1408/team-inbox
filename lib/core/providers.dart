import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/auth_api.dart';
import '../data/token_store.dart';
import 'biometrics.dart';
import 'config.dart';
import 'session_controller.dart';

export '../data/auth_api.dart';
export 'session_controller.dart';

final configProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

final dioProvider = Provider<Dio>((ref) => Dio(BaseOptions(
      baseUrl: ref.watch(configProvider).authUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      followRedirects: false,
    )));

final diskStoreProvider = Provider<TokenStore>((ref) => KeystoreTokenStore());

final biometricsProvider = Provider<Biometrics>((ref) => DeviceBiometrics());

final tokenStoreProvider = Provider<TokenStore>(
    (ref) => GuardedTokenStore(ref.watch(diskStoreProvider), canPersist: ref.watch(biometricsProvider).available));

final apiProvider = Provider<AuthApi>((ref) => AuthApi(
      ref.watch(dioProvider),
      ref.watch(tokenStoreProvider),
      onSessionEnded: () => ref.read(sessionProvider.notifier).ended(),
    ));

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Opens WhatsApp or a web page outside the app. False when nothing could open it.
final linkOpenerProvider = Provider<Future<bool> Function(Uri)>((ref) => (uri) async {
      try {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    });

final initialSessionProvider = Provider<SessionState>((ref) => SessionState.signedOut);

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
