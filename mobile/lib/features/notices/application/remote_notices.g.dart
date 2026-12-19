// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'remote_notices.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The remote config's notices Home shows, in the config's order (2D plan
/// §5): every notice the user hasn't dismissed, and every `critical` one.
/// Dismissed IDs are kept in `notices.dismissed`; the ones the config no
/// longer sends are pruned, so a notice sent again later under a new ID
/// shows again.

@ProviderFor(RemoteNotices)
final remoteNoticesProvider = RemoteNoticesProvider._();

/// The remote config's notices Home shows, in the config's order (2D plan
/// §5): every notice the user hasn't dismissed, and every `critical` one.
/// Dismissed IDs are kept in `notices.dismissed`; the ones the config no
/// longer sends are pruned, so a notice sent again later under a new ID
/// shows again.
final class RemoteNoticesProvider
    extends $NotifierProvider<RemoteNotices, List<NoticeDto>> {
  /// The remote config's notices Home shows, in the config's order (2D plan
  /// §5): every notice the user hasn't dismissed, and every `critical` one.
  /// Dismissed IDs are kept in `notices.dismissed`; the ones the config no
  /// longer sends are pruned, so a notice sent again later under a new ID
  /// shows again.
  RemoteNoticesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'remoteNoticesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$remoteNoticesHash();

  @$internal
  @override
  RemoteNotices create() => RemoteNotices();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<NoticeDto> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<NoticeDto>>(value),
    );
  }
}

String _$remoteNoticesHash() => r'f5a978359e8b51164d0884aa5699055f691f9088';

/// The remote config's notices Home shows, in the config's order (2D plan
/// §5): every notice the user hasn't dismissed, and every `critical` one.
/// Dismissed IDs are kept in `notices.dismissed`; the ones the config no
/// longer sends are pruned, so a notice sent again later under a new ID
/// shows again.

abstract class _$RemoteNotices extends $Notifier<List<NoticeDto>> {
  List<NoticeDto> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<List<NoticeDto>, List<NoticeDto>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<NoticeDto>, List<NoticeDto>>,
              List<NoticeDto>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
