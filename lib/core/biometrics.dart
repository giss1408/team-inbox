import 'package:local_auth/local_auth.dart';

/// Fingerprint (or face) only: the phone's PIN does not open this app.
abstract class Biometrics {
  Future<bool> available();
  Future<bool> confirm(String reason);
}

class DeviceBiometrics implements Biometrics {
  final _auth = LocalAuthentication();

  @override
  Future<bool> available() async {
    try {
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> confirm(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, biometricOnly: true, persistAcrossBackgrounding: true);
    } catch (_) {
      return false; // cancelled, locked out or no sensor: stay locked
    }
  }
}
