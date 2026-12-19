import 'package:kitaab/core/api/generated/models/remote_config_dto.dart';
import 'package:kitaab/core/config/remote_config.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_remote_config.g.dart';

/// The remote config the app goes by (PLAN §10.3): the cached one from the
/// first frame, then each answer from the server. Null until the server has
/// answered once on this install.
///
/// Every answer notifies, a `304` (the same config) included: "until the
/// next config says maintenance is off" must hear it.
@Riverpod(keepAlive: true)
class CurrentRemoteConfig extends _$CurrentRemoteConfig {
  @override
  RemoteConfigDto? build() => CachedRemoteConfig.tryParse(
    ref.read(initialSettingsProvider)[SettingsKeys.remoteConfig],
  )?.config;

  /// The server answered `GET /v1/config` (new, or a `304` for the cache).
  void received(CachedRemoteConfig answer) => state = answer.config;

  @override
  bool updateShouldNotify(RemoteConfigDto? previous, RemoteConfigDto? next) =>
      true;
}
