import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A scripted sign-in service: the handler answers each request, and every call is recorded.
class FakeServer implements HttpClientAdapter {
  FakeServer(this.handler);

  Future<(int, Object?)> Function(RequestOptions request) handler;
  final List<RequestOptions> calls = [];
  bool offline = false;

  int count(String path) => calls.where((c) => c.path == path).length;

  Dio dio() => Dio(BaseOptions(baseUrl: 'https://auth.test'))..httpClientAdapter = this;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    if (offline) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    final (status, body) = await handler(options);
    return ResponseBody.fromString(body == null ? '' : jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> pair(String access, String refresh, {String role = 'support', bool mustChange = false}) =>
    {'access_token': access, 'refresh_token': refresh, 'role': role, 'must_change_password': mustChange};

Map<String, Object?> detail(String code) => {'detail': code};

Map<String, Object?> row(int id, {String purpose = 'activation', String product = 'scolaris', String? name = 'Awa K', String created = '2026-12-14T10:00:00'}) => {
      'id': id,
      'purpose': purpose,
      'product': product,
      'status': 'open',
      'display_name': name,
      'phone_masked': '+225••••10',
      'created_at': created,
    };
