// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user_settings_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The install's local owner ID (`SettingsKeys.localOwnerId`), which
/// `LocalData.prepare` makes before the first frame.

@ProviderFor(localOwnerId)
final localOwnerIdProvider = LocalOwnerIdProvider._();

/// The install's local owner ID (`SettingsKeys.localOwnerId`), which
/// `LocalData.prepare` makes before the first frame.

final class LocalOwnerIdProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// The install's local owner ID (`SettingsKeys.localOwnerId`), which
  /// `LocalData.prepare` makes before the first frame.
  LocalOwnerIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localOwnerIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localOwnerIdHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return localOwnerId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$localOwnerIdHash() => r'ef41c4a25de8890d999a8e5a333f7e8f73c2516d';

/// The settings row as read before the first frame, or null when there is
/// none yet. The app overrides it at startup.

@ProviderFor(initialUserSettings)
final initialUserSettingsProvider = InitialUserSettingsProvider._();

/// The settings row as read before the first frame, or null when there is
/// none yet. The app overrides it at startup.

final class InitialUserSettingsProvider
    extends $FunctionalProvider<UserSettings?, UserSettings?, UserSettings?>
    with $Provider<UserSettings?> {
  /// The settings row as read before the first frame, or null when there is
  /// none yet. The app overrides it at startup.
  InitialUserSettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'initialUserSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$initialUserSettingsHash();

  @$internal
  @override
  $ProviderElement<UserSettings?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  UserSettings? create(Ref ref) {
    return initialUserSettings(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UserSettings? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UserSettings?>(value),
    );
  }
}

String _$initialUserSettingsHash() =>
    r'646239ba34bd97cf6dd7af4578e507ba396053d6';

@ProviderFor(userSettingsRepository)
final userSettingsRepositoryProvider = UserSettingsRepositoryProvider._();

final class UserSettingsRepositoryProvider
    extends
        $FunctionalProvider<
          UserSettingsRepository,
          UserSettingsRepository,
          UserSettingsRepository
        >
    with $Provider<UserSettingsRepository> {
  UserSettingsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'userSettingsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$userSettingsRepositoryHash();

  @$internal
  @override
  $ProviderElement<UserSettingsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  UserSettingsRepository create(Ref ref) {
    return userSettingsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UserSettingsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UserSettingsRepository>(value),
    );
  }
}

String _$userSettingsRepositoryHash() =>
    r'75b2d996b8285e62b23854e58a8cb4d9aae1a145';

@ProviderFor(consentLog)
final consentLogProvider = ConsentLogProvider._();

final class ConsentLogProvider
    extends $FunctionalProvider<ConsentLog, ConsentLog, ConsentLog>
    with $Provider<ConsentLog> {
  ConsentLogProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'consentLogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$consentLogHash();

  @$internal
  @override
  $ProviderElement<ConsentLog> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ConsentLog create(Ref ref) {
    return consentLog(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConsentLog value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConsentLog>(value),
    );
  }
}

String _$consentLogHash() => r'8be2c19388597d8e5bb5245cebcbd161525ba243';

/// The user's settings. Null until the first change creates the row; readers
/// use the defaults then (the language falls back to the phone's).
///
/// A change shows at once and is then written with its queue entry.

@ProviderFor(UserSettingsController)
final userSettingsControllerProvider = UserSettingsControllerProvider._();

/// The user's settings. Null until the first change creates the row; readers
/// use the defaults then (the language falls back to the phone's).
///
/// A change shows at once and is then written with its queue entry.
final class UserSettingsControllerProvider
    extends $NotifierProvider<UserSettingsController, UserSettings?> {
  /// The user's settings. Null until the first change creates the row; readers
  /// use the defaults then (the language falls back to the phone's).
  ///
  /// A change shows at once and is then written with its queue entry.
  UserSettingsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'userSettingsControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$userSettingsControllerHash();

  @$internal
  @override
  UserSettingsController create() => UserSettingsController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UserSettings? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UserSettings?>(value),
    );
  }
}

String _$userSettingsControllerHash() =>
    r'2a685b63c77a83cd60d248374f6516caf0ffbabe';

/// The user's settings. Null until the first change creates the row; readers
/// use the defaults then (the language falls back to the phone's).
///
/// A change shows at once and is then written with its queue entry.

abstract class _$UserSettingsController extends $Notifier<UserSettings?> {
  UserSettings? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<UserSettings?, UserSettings?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<UserSettings?, UserSettings?>,
              UserSettings?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// How amounts in [currency] are shown (PLAN §6.2), from the user's
/// settings: the one place screens get their `MoneyFormatOptions`.

@ProviderFor(moneyFormatOptions)
final moneyFormatOptionsProvider = MoneyFormatOptionsFamily._();

/// How amounts in [currency] are shown (PLAN §6.2), from the user's
/// settings: the one place screens get their `MoneyFormatOptions`.

final class MoneyFormatOptionsProvider
    extends
        $FunctionalProvider<
          MoneyFormatOptions,
          MoneyFormatOptions,
          MoneyFormatOptions
        >
    with $Provider<MoneyFormatOptions> {
  /// How amounts in [currency] are shown (PLAN §6.2), from the user's
  /// settings: the one place screens get their `MoneyFormatOptions`.
  MoneyFormatOptionsProvider._({
    required MoneyFormatOptionsFamily super.from,
    required Currency super.argument,
  }) : super(
         retry: null,
         name: r'moneyFormatOptionsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$moneyFormatOptionsHash();

  @override
  String toString() {
    return r'moneyFormatOptionsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<MoneyFormatOptions> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  MoneyFormatOptions create(Ref ref) {
    final argument = this.argument as Currency;
    return moneyFormatOptions(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MoneyFormatOptions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MoneyFormatOptions>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MoneyFormatOptionsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$moneyFormatOptionsHash() =>
    r'30572267ea35e36c70f6a3eda91b9e5e50f9c3cd';

/// How amounts in [currency] are shown (PLAN §6.2), from the user's
/// settings: the one place screens get their `MoneyFormatOptions`.

final class MoneyFormatOptionsFamily extends $Family
    with $FunctionalFamilyOverride<MoneyFormatOptions, Currency> {
  MoneyFormatOptionsFamily._()
    : super(
        retry: null,
        name: r'moneyFormatOptionsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// How amounts in [currency] are shown (PLAN §6.2), from the user's
  /// settings: the one place screens get their `MoneyFormatOptions`.

  MoneyFormatOptionsProvider call(Currency currency) =>
      MoneyFormatOptionsProvider._(argument: currency, from: this);

  @override
  String toString() => r'moneyFormatOptionsProvider';
}
