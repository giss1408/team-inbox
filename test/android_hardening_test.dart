import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('manifest is hardened', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(m, contains('android:allowBackup="false"'));
    expect(m, contains('android:usesCleartextTraffic="false"'));
    expect(m, contains('android.permission.USE_BIOMETRIC'));
    expect(m, contains('android.permission.INTERNET'));
  });
  test('screenshots are blocked', () {
    final a = File('android/app/src/main/kotlin/com/regisse/teaminbox/MainActivity.kt').readAsStringSync();
    expect(a, allOf(contains('FLAG_SECURE'), contains('FlutterFragmentActivity')));
  });
}
