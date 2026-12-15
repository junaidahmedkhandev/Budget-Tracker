// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'account_actions.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(accountActions)
final accountActionsProvider = AccountActionsProvider._();

final class AccountActionsProvider
    extends $FunctionalProvider<AccountActions, AccountActions, AccountActions>
    with $Provider<AccountActions> {
  AccountActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'accountActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$accountActionsHash();

  @$internal
  @override
  $ProviderElement<AccountActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AccountActions create(Ref ref) {
    return accountActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AccountActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AccountActions>(value),
    );
  }
}

String _$accountActionsHash() => r'3057881a30d39ea08e463653b33d9973c9edfdff';
