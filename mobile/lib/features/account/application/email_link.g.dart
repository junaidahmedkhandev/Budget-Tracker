// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_link.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(pendingEmailLink)
final pendingEmailLinkProvider = PendingEmailLinkProvider._();

final class PendingEmailLinkProvider
    extends
        $FunctionalProvider<
          PendingEmailLink,
          PendingEmailLink,
          PendingEmailLink
        >
    with $Provider<PendingEmailLink> {
  PendingEmailLinkProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingEmailLinkProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingEmailLinkHash();

  @$internal
  @override
  $ProviderElement<PendingEmailLink> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PendingEmailLink create(Ref ref) {
    return pendingEmailLink(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PendingEmailLink value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PendingEmailLink>(value),
    );
  }
}

String _$pendingEmailLinkHash() => r'c5fc810c1284ce499ce252649c9cd9692be000ad';
