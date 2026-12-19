import 'package:dio/dio.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/guest_allow_list.dart';
import 'package:kitaab/core/auth/auth_interceptor.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/config/maintenance.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/platform/client_platform.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'api_client.g.dart';

/// `426 Upgrade Required`: the server no longer accepts this app version
/// (`app_version_unsupported`, PLAN §10.1).
const statusAppVersionUnsupported = 426;

/// `503 Service Unavailable`; with the code `service_maintenance`, the server
/// is under maintenance (PLAN §10.5).
const statusServiceUnavailable = 503;

/// Adds the headers every app request carries (PLAN §10.1). Reports a 426, so
/// the app shows the forced-update screen, and a `503 service_maintenance`,
/// so it shows the maintenance banner (2D plan §5).
class AppRequestInterceptor extends Interceptor {
  new({
    required this.deviceId,
    required this.appVersion,
    required this.platform,
    required this.language,
    required this.onVersionUnsupported,
    required this.onServiceMaintenance,
  });

  /// This install's ID (`X-Device-Id`), read from secure storage once.
  final Future<String> Function() deviceId;
  final String appVersion;
  final String platform;

  /// The current UI language, `en` or `ur` (read per request).
  final String Function() language;

  final void Function() onVersionUnsupported;
  final void Function() onServiceMaintenance;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.headers
      ..['X-Device-Id'] = await deviceId()
      ..['X-App-Version'] = appVersion
      ..['X-Platform'] = platform
      ..['Accept-Language'] = language();
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == statusAppVersionUnsupported) {
      onVersionUnsupported();
    } else if (err.response?.statusCode == statusServiceUnavailable &&
        ApiProblem.fromDio(err).code == ApiProblem.serviceMaintenance) {
      onServiceMaintenance();
    }
    handler.next(err);
  }
}

/// The HTTP client for the API. Timeouts suit slow prepaid connections. A
/// guest's call that isn't public stops first ([GuestAllowListInterceptor]);
/// then it sends the device headers, then the session's access token
/// ([AuthInterceptor]). Nothing logs requests or bodies (2C plan §3).
@Riverpod(keepAlive: true)
Dio apiClient(Ref ref) {
  final config = ref.watch(appConfigProvider);
  final info = ref.watch(appInfoProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUrl.toString(),
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  dio.interceptors.addAll([
    GuestAllowListInterceptor(session: () => ref.read(authSessionProvider)),
    AppRequestInterceptor(
      deviceId: () async {
        final session = ref.read(authSessionProvider);
        await session.load();
        return session.deviceId;
      },
      appVersion: info.version.toString(),
      platform: clientPlatformName,
      language: () => ref.read(appLocaleProvider).languageCode,
      onVersionUnsupported: () =>
          ref.read(forcedUpdateProvider.notifier).markUnsupported(),
      onServiceMaintenance: () =>
          ref.read(maintenanceProvider.notifier).reportServiceMaintenance(),
    ),
    AuthInterceptor(
      session: () => ref.read(authSessionProvider),
      dio: () => dio,
    ),
  ]);
  ref.onDispose(dio.close);
  return dio;
}
