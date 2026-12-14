import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/token_store.dart';
import 'biometrics.dart';
import 'config.dart';
import 'providers.dart';
import 'sent_link.dart';

enum SessionState { signedOut, mustChangePassword, locked, open }

/// Where the app starts: a stored session is locked, never open. Without a fingerprint it is thrown away.
Future<SessionState> startState(TokenStore disk, Biometrics biometrics) async {
  if (await disk.read() == null) return SessionState.signedOut;
  if (await biometrics.available()) return SessionState.locked;
  await disk.write(null);
  return SessionState.signedOut;
}

class SessionController extends Notifier<SessionState> {
  DateTime? _pausedAt;
  bool _unlocking = false;

  @override
  SessionState build() => ref.read(initialSessionProvider);

  AuthApi get _api => ref.read(apiProvider);

  bool get isOpen => state == SessionState.open;

  Future<void> signIn(String email, String password, String totp) async {
    final session = await _api.login(email, password, totp);
    state = session.mustChangePassword ? SessionState.mustChangePassword : SessionState.open;
  }

  Future<void> changePassword(String current, String next) async {
    await _api.changePassword(current, next);
    state = SessionState.open;
  }

  Future<void> unlock() async {
    if (_unlocking || state != SessionState.locked) return;
    _unlocking = true;
    try {
      final biometrics = ref.read(biometricsProvider);
      if (!await biometrics.available()) return await signOut();
      if (!await biometrics.confirm('Unlock the team inbox')) return;
      try {
        final session = await _api.resume();
        state = session.mustChangePassword ? SessionState.mustChangePassword : SessionState.open;
      } on ApiError catch (e) {
        // no network: open, the inbox says so. A refused session has already signed out.
        if (e.code == 'offline') state = SessionState.open;
      }
    } finally {
      _unlocking = false;
    }
  }

  /// Hides everything at once, then signs out if there is no fingerprint to come back with.
  void lock() {
    if (state == SessionState.signedOut) return;
    state = SessionState.locked;
    unawaited(_signOutIfNoFingerprint());
  }

  Future<void> _signOutIfNoFingerprint() async {
    if (!await ref.read(biometricsProvider).available()) await signOut();
  }

  Future<void> signOut() async {
    ended();
    await _api.logout();
  }

  /// The server no longer accepts this session.
  void ended() {
    ref.read(sentLinkProvider.notifier).drop();
    state = SessionState.signedOut;
  }

  void onPaused(DateTime at) => _pausedAt ??= at;

  void onResumed(DateTime at) {
    final since = _pausedAt;
    _pausedAt = null;
    if (since != null && at.difference(since) >= AppConfig.lockAfter) lock();
  }
}
