// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_link_actions.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(emailLinkActions)
final emailLinkActionsProvider = EmailLinkActionsProvider._();

final class EmailLinkActionsProvider
    extends
        $FunctionalProvider<
          EmailLinkActions,
          EmailLinkActions,
          EmailLinkActions
        >
    with $Provider<EmailLinkActions> {
  EmailLinkActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'emailLinkActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$emailLinkActionsHash();

  @$internal
  @override
  $ProviderElement<EmailLinkActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  EmailLinkActions create(Ref ref) {
    return emailLinkActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EmailLinkActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EmailLinkActions>(value),
    );
  }
}

String _$emailLinkActionsHash() => r'63b233cc0036d1f691194cdf217c2f90004d9018';
