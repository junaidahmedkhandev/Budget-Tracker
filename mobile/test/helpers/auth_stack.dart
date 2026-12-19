import 'package:dio/dio.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_interceptor.dart';
import 'package:kitaab/core/auth/auth_session.dart';

import 'map_auth_secret_store.dart';
import 'test_app.dart';

/// A 401 ProblemDetails with [code].
ResponseBody unauthorized(String code) => FakeHttpAdapter.json({
  'status': 401,
  'code': code,
  'correlationId': 'corr-1',
}, status: 401);

/// The app's client stack without Riverpod: device headers, then the
/// session's token, with the session refreshing through the same client.
final class Stack {
  new(ResponseBody Function(RequestOptions request) respond)
    : adapter = FakeHttpAdapter(respond) {
    dio = Dio(BaseOptions(baseUrl: 'http://api.test'))
      ..httpClientAdapter = adapter;
    api = AuthApi(dio);
    session = AuthSession(store: store, transport: api);
    dio.interceptors.addAll([
      AppRequestInterceptor(
        deviceId: () async {
          await session.load();
          return session.deviceId;
        },
        appVersion: '1.4.0',
        platform: 'android',
        language: () => 'ur',
        onVersionUnsupported: () => versionUnsupported++,
        onServiceMaintenance: () => serviceMaintenance++,
      ),
      AuthInterceptor(session: () => session, dio: () => dio),
    ]);
  }

  final FakeHttpAdapter adapter;
  final store = MapAuthSecretStore();
  late final Dio dio;
  late final AuthApi api;
  late final AuthSession session;
  int versionUnsupported = 0;

  /// How many times a call was answered `503 service_maintenance`.
  int serviceMaintenance = 0;

  List<RequestOptions> to(String path) =>
      adapter.requests.where((r) => r.path == path).toList();
}
