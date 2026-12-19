import 'dart:async';

import 'package:kitaab/core/analytics/analytics_providers.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/auth/google_id_tokens.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/platform/client_platform.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_providers.g.dart';

/// Where the sign-in secrets live; tests replace it.
@Riverpod(keepAlive: true)
AuthSecretStore authSecretStore(Ref ref) => SecureAuthSecretStore();

@Riverpod(keepAlive: true)
AuthApi authApi(Ref ref) => AuthApi(ref.watch(apiClientProvider));

/// The session on this device. It reads secure storage on first use; the
/// app starts that right after the first frame.
@Riverpod(keepAlive: true)
AuthSession authSession(Ref ref) {
  final session = AuthSession(
    store: ref.watch(authSecretStoreProvider),
    // Read lazily: the API client's interceptor reads this session too.
    transport: _LazyTransport(() => ref.read(authApiProvider)),
    onError: (error, stackTrace) => unawaited(
      ref.read(crashReportingProvider.notifier).record(error, stackTrace),
    ),
  );
  ref.onDispose(session.dispose);
  return session;
}

/// Google ID tokens: the plugin when this build has a Google client ID
/// (`GOOGLE_SERVER_CLIENT_ID`), otherwise none, and the Google buttons hide.
@Riverpod(keepAlive: true)
GoogleIdTokens googleIdTokens(Ref ref) {
  final clientId = ref.watch(appConfigProvider).googleServerClientId;
  return clientId == null
      ? const NoGoogleIdTokens()
      : PluginGoogleIdTokens(clientId);
}

@Riverpod(keepAlive: true)
AuthService authService(Ref ref) => AuthService(
  api: ref.watch(authApiProvider),
  session: ref.watch(authSessionProvider),
  google: ref.watch(googleIdTokensProvider),
  appVersion: ref.watch(appInfoProvider).version.toString(),
  platform: clientPlatformName,
  language: () => ref.read(appLocaleProvider).languageCode,
  // PLAN §14.3's sign_in_completed and sign_up_completed (sent only with
  // analytics consent).
  onSignedIn: ({required method, required created}) => unawaited(
    ref.read(analyticsProvider).signedIn(method: method, created: created),
  ),
);

/// The session's state for the UI.
@Riverpod(keepAlive: true)
class AuthStatus extends _$AuthStatus {
  @override
  AuthState build() {
    final session = ref.watch(authSessionProvider);
    final subscription = session.changes.listen((next) => state = next);
    ref.onDispose(subscription.cancel);
    return session.state;
  }
}

final class _LazyTransport implements SessionTransport {
  const new(this._api);

  final AuthApi Function() _api;

  @override
  Future<TokenPair> refresh(RefreshRequest request) => _api().refresh(request);
}
