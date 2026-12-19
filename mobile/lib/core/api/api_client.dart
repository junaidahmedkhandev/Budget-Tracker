import 'package:dio/dio.dart';
import 'package:kitaab/core/api/guest_allow_list.dart';
import 'package:kitaab/core/auth/auth_interceptor.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/platform/client_platform.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'api_client.g.dart';

/// `426 Upgrade Required`: the server no longer accepts this app version
/// (`app_version_unsupported`, PLAN §10.1).
const statusAppVersionUnsupported = 426;

/// Adds the headers every app request carries (PLAN §10.1) and reports a 426
/// so the app shows the forced-update screen.
class AppRequestInterceptor extends Interceptor {
  new({
    required this.deviceId,
    required this.appVersion,
    required this.platform,
    required this.language,
    required this.onVersionUnsupported,
  });

  /// This install's ID (`X-Device-Id`), read from secure storage once.
  final Future<String> Function() deviceId;
  final String appVersion;
  final String platform;

  /// The current UI language, `en` or `ur` (read per request).
  final String Function() language;

  final void Function() onVersionUnsupported;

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
    ),
    AuthInterceptor(
      session: () => ref.read(authSessionProvider),
      dio: () => dio,
    ),
  ]);
  ref.onDispose(dio.close);
  return dio;
}
