/// One server per build: `--dart-define-from-file=env/<name>.json`.
class AppConfig {
  const AppConfig._(this.authUrl, this.envName, this.links);

  factory AppConfig.fromValues({required String authUrl, required String envName, required Map<String, String> links}) {
    final uri = Uri.tryParse(authUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw ArgumentError('AUTH_URL must be an https address');
    }
    if (envName != 'STAGING' && envName != 'PRODUCTION') {
      throw ArgumentError('ENV_NAME must be STAGING or PRODUCTION');
    }
    return AppConfig._(authUrl, envName, links);
  }

  factory AppConfig.fromEnvironment() => AppConfig.fromValues(
        authUrl: const String.fromEnvironment('AUTH_URL'),
        envName: const String.fromEnvironment('ENV_NAME'),
        links: {
          for (final e in const {
            'Scolaris': String.fromEnvironment('LINK_SCOLARIS'),
            'eventAfrik': String.fromEnvironment('LINK_EVENTAFRIK'),
            'Supermarket': String.fromEnvironment('LINK_SUPERMARKET'),
          }.entries)
            if (e.value.startsWith('https://')) e.key: e.value,
        },
      );

  final String authUrl;
  final String envName;

  /// Product name to the address of its team screens.
  final Map<String, String> links;

  static const lockAfter = Duration(minutes: 1);
}
