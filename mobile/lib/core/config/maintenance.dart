import 'package:kitaab/core/api/generated/models/localized_text.dart';
import 'package:kitaab/core/config/current_remote_config.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'maintenance.g.dart';

/// The server is under maintenance (owner, 2D answer 5): the app keeps
/// working, and a banner says so. [message] is the server's, in both
/// languages, or null for the app's own text.
@immutable
final class MaintenanceNotice {
  const new({this.message});

  final LocalizedText? message;
}

/// Whether the maintenance banner shows, and with what (2D plan §5):
/// - while the current remote config says `maintenance.active`;
/// - after any call answered `503 service_maintenance`, until the next
///   config arrives: from then on the config decides.
///
/// Null when there's no maintenance.
@Riverpod(keepAlive: true)
class Maintenance extends _$Maintenance {
  @override
  MaintenanceNotice? build() {
    final maintenance = ref.watch(currentRemoteConfigProvider)?.maintenance;
    return maintenance != null && maintenance.active
        ? MaintenanceNotice(message: maintenance.message)
        : null;
  }

  /// A call was answered `503 service_maintenance`. The config's own
  /// message, when it has one, stays.
  void reportServiceMaintenance() {
    state ??= const MaintenanceNotice();
  }
}
