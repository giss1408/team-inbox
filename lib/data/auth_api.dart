import 'package:dio/dio.dart';
import 'package:regisse_auth/regisse_auth.dart' show AuthClient, AuthTokens, UnusableAnswer;

import 'models.dart';
import 'token_store.dart';

export 'models.dart';

/// `code` is the server's `detail`; `offline` when it could not be reached.
class ApiError implements Exception {
  const ApiError(this.status, this.code);

  final int status;
  final String code;

  @override
  String toString() => 'ApiError($status, $code)';
}

/// The sign-in service, as the `support` role uses it. The access token stays in memory; nothing here logs requests.
class AuthApi {
  AuthApi(this._dio, this._store, {required this.onSessionEnded});

  final Dio _dio;
  final TokenStore _store;
  final void Function() onSessionEnded;

  String? _access;
  Future<Session>? _refreshing;

  /// The calls to the sign-in service. Our own HTTP layer carries them, so errors stay [ApiError]; a call made as the signed-in person
  /// goes through [_call], which attaches the access token and renews it once if it has expired.
  late final AuthClient _client = AuthClient(_transport, product: 'auth', app: 'admin');

  Future<Map<String, Object?>> _transport(String path, Map<String, Object?> body, {String? bearer, bool signedIn = false}) async {
    if (!signedIn) return _post(path, body);
    final answer = await _call('POST', path, data: body);
    return answer is Map<String, dynamic> ? answer : <String, Object?>{};
  }

  static const _role = 'support';

  /// A 401 with one of these means the access token is no longer good; any other 401 is about what was typed.
  static const _tokenRefused = {'invalid_token', 'missing_token'};

  Future<Session> login(String email, String password, String totp) async {
    final AuthTokens tokens;
    try {
      tokens = await _client.login(email: email, password: password, totp: totp);
    } on UnusableAnswer {
      throw const ApiError(0, 'server_error');
    }
    if (tokens.role != _role) {
      await _quietLogout(tokens.refresh);
      throw const ApiError(403, 'not_support');
    }
    return _keep(tokens);
  }

  Future<Session> resume() => _refresh();

  Future<void> changePassword(String current, String next) async {
    await _client.changePassword(current: current, next: next);
    await _refresh();
  }

  /// A fresh password and code for this session: a new access token, same refresh token.
  Future<void> stepUp(String password, String totp) async {
    final body = await _client.stepUp(password: password, totp: totp);
    _access = body['access_token'] as String;
  }

  Future<void> logout() async {
    final token = await _store.read();
    _access = null;
    await _store.write(null);
    if (token != null) await _quietLogout(token);
  }

  Future<List<QueueItem>> queue() async {
    final rows = await _call('GET', '/v1/admin/relay-queue', query: {'status': 'pending'}) as List;
    return [for (final r in rows) QueueItem.fromJson(r as Map<String, dynamic>)];
  }

  /// The WhatsApp link to open. It holds the code: never log, store or show it.
  Future<Uri> send(int id) async {
    final body = await _call('POST', '/v1/admin/relay/$id/send') as Map<String, dynamic>;
    final uri = Uri.tryParse(body['url'] as String);
    if (uri == null || uri.scheme != 'https' || uri.host != 'wa.me') throw const ApiError(0, 'bad_link');
    return uri;
  }

  Future<void> reject(int id) => _call('POST', '/v1/admin/relay/$id/reject');

  Future<Person> findByPhone(String phone) async =>
      Person.fromJson(await _call('GET', '/v1/admin/users/search', query: {'phone': phone}) as Map<String, dynamic>);

  Future<void> disable(String userId, String note) =>
      _call('POST', '/v1/admin/users/${Uri.encodeComponent(userId)}/disable', data: {'note': note});

  Future<Session> _keep(AuthTokens tokens) async {
    await _store.write(tokens.refresh);
    _access = tokens.access;
    return Session(role: tokens.role ?? '', mustChangePassword: tokens.mustChangePassword);
  }

  /// One refresh at a time: a refresh token works once, and a second use looks like theft to the server.
  Future<Session> _refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<Session> _doRefresh() async {
    final token = await _store.read();
    if (token == null) {
      await _endSession();
      throw const ApiError(401, 'session_expired');
    }
    final AuthTokens tokens;
    try {
      tokens = await _client.refresh(token);
    } on ApiError catch (e) {
      if (e.status == 401 || e.status == 403) await _endSession();
      rethrow;
    } on UnusableAnswer {
      throw const ApiError(0, 'server_error');
    }
    if (tokens.role != _role) {
      await _endSession();
      throw const ApiError(403, 'not_support');
    }
    return _keep(tokens);
  }

  Future<void> _endSession() async {
    if (_access == null && await _store.read() == null) return;
    _access = null;
    await _store.write(null);
    onSessionEnded();
  }

  Future<void> _quietLogout(String refreshToken) async {
    try {
      await _client.logout(refreshToken);
    } on ApiError {
      // the token is already forgotten here; the server drops it when it expires
    }
  }

  Future<Map<String, dynamic>> _post(String path, Object data) async {
    try {
      final r = await _dio.post<dynamic>(path, data: data);
      return r.data is Map<String, dynamic> ? r.data as Map<String, dynamic> : <String, dynamic>{};
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  /// An authenticated call, retried once after renewing an expired access token.
  Future<dynamic> _call(String method, String path, {Object? data, Map<String, dynamic>? query, bool retried = false}) async {
    if (_access == null) await _refresh();
    final used = _access;
    try {
      final r = await _dio.request<dynamic>(path,
          data: data, queryParameters: query, options: Options(method: method, headers: {'Authorization': 'Bearer $used'}));
      return r.data;
    } on DioException catch (e) {
      final error = _error(e);
      if (error.status != 401 || !_tokenRefused.contains(error.code)) throw error;
      if (retried) {
        await _endSession();
        throw const ApiError(401, 'session_expired');
      }
      if (_access == used) await _refresh(); // otherwise another call has just renewed it
      return _call(method, path, data: data, query: query, retried: true);
    }
  }

  ApiError _error(DioException e) {
    final response = e.response;
    if (response == null) return const ApiError(0, 'offline');
    final body = response.data;
    final code = body is Map && body['detail'] is String ? body['detail'] as String : 'server_error';
    return ApiError(response.statusCode ?? 0, code);
  }
}
