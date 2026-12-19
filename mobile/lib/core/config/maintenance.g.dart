// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'maintenance.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether the maintenance banner shows, and with what (2D plan §5):
/// - while the current remote config says `maintenance.active`;
/// - after any call answered `503 service_maintenance`, until the next
///   config arrives: from then on the config decides.
///
/// Null when there's no maintenance.

@ProviderFor(Maintenance)
final maintenanceProvider = MaintenanceProvider._();

/// Whether the maintenance banner shows, and with what (2D plan §5):
/// - while the current remote config says `maintenance.active`;
/// - after any call answered `503 service_maintenance`, until the next
///   config arrives: from then on the config decides.
///
/// Null when there's no maintenance.
final class MaintenanceProvider
    extends $NotifierProvider<Maintenance, MaintenanceNotice?> {
  /// Whether the maintenance banner shows, and with what (2D plan §5):
  /// - while the current remote config says `maintenance.active`;
  /// - after any call answered `503 service_maintenance`, until the next
  ///   config arrives: from then on the config decides.
  ///
  /// Null when there's no maintenance.
  MaintenanceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'maintenanceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$maintenanceHash();

  @$internal
  @override
  Maintenance create() => Maintenance();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MaintenanceNotice? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MaintenanceNotice?>(value),
    );
  }
}

String _$maintenanceHash() => r'6c6056bf03e262218539154cbd2c68cace27edd6';

/// Whether the maintenance banner shows, and with what (2D plan §5):
/// - while the current remote config says `maintenance.active`;
/// - after any call answered `503 service_maintenance`, until the next
///   config arrives: from then on the config decides.
///
/// Null when there's no maintenance.

abstract class _$Maintenance extends $Notifier<MaintenanceNotice?> {
  MaintenanceNotice? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<MaintenanceNotice?, MaintenanceNotice?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<MaintenanceNotice?, MaintenanceNotice?>,
              MaintenanceNotice?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
