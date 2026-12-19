// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where the sign-in secrets live; tests replace it.

@ProviderFor(authSecretStore)
final authSecretStoreProvider = AuthSecretStoreProvider._();

/// Where the sign-in secrets live; tests replace it.

final class AuthSecretStoreProvider
    extends
        $FunctionalProvider<AuthSecretStore, AuthSecretStore, AuthSecretStore>
    with $Provider<AuthSecretStore> {
  /// Where the sign-in secrets live; tests replace it.
  AuthSecretStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authSecretStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authSecretStoreHash();

  @$internal
  @override
  $ProviderElement<AuthSecretStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AuthSecretStore create(Ref ref) {
    return authSecretStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AuthSecretStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AuthSecretStore>(value),
    );
  }
}

String _$authSecretStoreHash() => r'02e2c576fbe9bf0ef83342a6566206f4c8211c00';

@ProviderFor(authApi)
final authApiProvider = AuthApiProvider._();

final class AuthApiProvider
    extends $FunctionalProvider<AuthApi, AuthApi, AuthApi>
    with $Provider<AuthApi> {
  AuthApiProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authApiProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authApiHash();

  @$internal
  @override
  $ProviderElement<AuthApi> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AuthApi create(Ref ref) {
    return authApi(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AuthApi value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AuthApi>(value),
    );
  }
}

String _$authApiHash() => r'6728b4dea83518c83a38007056106c5d040a7568';

/// The session on this device. It reads secure storage on first use; the
/// app starts that right after the first frame.

@ProviderFor(authSession)
final authSessionProvider = AuthSessionProvider._();

/// The session on this device. It reads secure storage on first use; the
/// app starts that right after the first frame.

final class AuthSessionProvider
    extends $FunctionalProvider<AuthSession, AuthSession, AuthSession>
    with $Provider<AuthSession> {
  /// The session on this device. It reads secure storage on first use; the
  /// app starts that right after the first frame.
  AuthSessionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authSessionProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authSessionHash();

  @$internal
  @override
  $ProviderElement<AuthSession> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AuthSession create(Ref ref) {
    return authSession(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AuthSession value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AuthSession>(value),
    );
  }
}

String _$authSessionHash() => r'9e83bd40a7022663dca4071fa8c4c68f65c55e91';

/// Google ID tokens: the plugin when this build has a Google client ID
/// (`GOOGLE_SERVER_CLIENT_ID`), otherwise none, and the Google buttons hide.

@ProviderFor(googleIdTokens)
final googleIdTokensProvider = GoogleIdTokensProvider._();

/// Google ID tokens: the plugin when this build has a Google client ID
/// (`GOOGLE_SERVER_CLIENT_ID`), otherwise none, and the Google buttons hide.

final class GoogleIdTokensProvider
    extends $FunctionalProvider<GoogleIdTokens, GoogleIdTokens, GoogleIdTokens>
    with $Provider<GoogleIdTokens> {
  /// Google ID tokens: the plugin when this build has a Google client ID
  /// (`GOOGLE_SERVER_CLIENT_ID`), otherwise none, and the Google buttons hide.
  GoogleIdTokensProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'googleIdTokensProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$googleIdTokensHash();

  @$internal
  @override
  $ProviderElement<GoogleIdTokens> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  GoogleIdTokens create(Ref ref) {
    return googleIdTokens(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GoogleIdTokens value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GoogleIdTokens>(value),
    );
  }
}

String _$googleIdTokensHash() => r'2e4f195981e237d98c8e612afb1b42db54854c65';

@ProviderFor(authService)
final authServiceProvider = AuthServiceProvider._();

final class AuthServiceProvider
    extends $FunctionalProvider<AuthService, AuthService, AuthService>
    with $Provider<AuthService> {
  AuthServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authServiceHash();

  @$internal
  @override
  $ProviderElement<AuthService> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AuthService create(Ref ref) {
    return authService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AuthService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AuthService>(value),
    );
  }
}

String _$authServiceHash() => r'e01e7f2246b205ab80f45eb76ae0130f670e6b5d';

/// The session's state for the UI.

@ProviderFor(AuthStatus)
final authStatusProvider = AuthStatusProvider._();

/// The session's state for the UI.
final class AuthStatusProvider
    extends $NotifierProvider<AuthStatus, AuthState> {
  /// The session's state for the UI.
  AuthStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'authStatusProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$authStatusHash();

  @$internal
  @override
  AuthStatus create() => AuthStatus();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AuthState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AuthState>(value),
    );
  }
}

String _$authStatusHash() => r'd7bdb59db6e6aa38fb674d8d922f2a9e5c4c396e';

/// The session's state for the UI.

abstract class _$AuthStatus extends $Notifier<AuthState> {
  AuthState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AuthState, AuthState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AuthState, AuthState>,
              AuthState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
