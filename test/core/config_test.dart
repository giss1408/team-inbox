import 'package:flutter_test/flutter_test.dart';
import 'package:teaminbox/core/config.dart';

void main() {
  test('accepts an https server with a known environment', () {
    final c = AppConfig.fromValues(authUrl: 'https://auth.example', envName: 'STAGING', links: const {});
    expect(c.authUrl, 'https://auth.example');
    expect(AppConfig.lockAfter, const Duration(minutes: 1));
  });
  test('refuses http', () => expect(() => AppConfig.fromValues(authUrl: 'http://x', envName: 'STAGING', links: const {}), throwsArgumentError));
  test('refuses an empty address', () => expect(() => AppConfig.fromValues(authUrl: '', envName: 'STAGING', links: const {}), throwsArgumentError));
  test('refuses an unknown environment name',
      () => expect(() => AppConfig.fromValues(authUrl: 'https://x', envName: 'DEV', links: const {}), throwsArgumentError));
}
