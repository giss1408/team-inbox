import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The only thing kept on the phone is the refresh token.
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? refreshToken);
}

/// Encrypted with a key held in the Android Keystore (the plugin's default).
class KeystoreTokenStore implements TokenStore {
  static const _key = 'refresh_token';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? refreshToken) =>
      refreshToken == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: refreshToken);
}

class MemoryTokenStore implements TokenStore {
  String? _value;
  final List<String> writes = [];

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String? refreshToken) async {
    _value = refreshToken;
    if (refreshToken != null) writes.add(refreshToken);
  }
}

/// Keeps the token on the phone only while it can be locked behind a fingerprint; otherwise it lives in memory and is
/// gone when the app closes.
class GuardedTokenStore implements TokenStore {
  GuardedTokenStore(this._disk, {required this.canPersist});

  final TokenStore _disk;
  final Future<bool> Function() canPersist;
  String? _memory;

  @override
  Future<String?> read() async => _memory ?? await _disk.read();

  @override
  Future<void> write(String? refreshToken) async {
    _memory = refreshToken;
    await _disk.write(refreshToken != null && await canPersist() ? refreshToken : null);
  }
}
