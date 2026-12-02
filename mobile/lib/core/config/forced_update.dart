import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/remote_config.dart';
import 'package:kitaab/core/platform/client_platform.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'forced_update.g.dart';

@Riverpod(keepAlive: true)
RemoteConfigRepository remoteConfigRepository(Ref ref) =>
    RemoteConfigRepository(
      ref.watch(apiClientProvider),
      ref.watch(localSettingsStoreProvider),
    );

/// Whether this app version must be updated before it can be used
/// (PLAN §3.4: the first route guard). True when the remote config's minimum
/// is above this version, or when the server answered 426.
@Riverpod(keepAlive: true)
class ForcedUpdate extends _$ForcedUpdate {
  CachedRemoteConfig? _cached;

  /// Decided from the cached config, so it holds offline from the first
  /// frame.
  @override
  bool build() {
    _cached = CachedRemoteConfig.tryParse(
      ref.read(initialSettingsProvider)[SettingsKeys.remoteConfig],
    );
    final cached = _cached;
    return cached != null &&
        isBelowMinimum(cached.config, ref.read(appInfoProvider).version);
  }

  /// Fetches the remote config (after the first frame, PLAN §3.4 step 3) and
  /// decides again; the server may also lower the minimum. Offline or a
  /// server error throws and keeps the current decision.
  Future<void> refresh() async {
    final version = ref.read(appInfoProvider).version;
    final fresh = await ref
        .read(remoteConfigRepositoryProvider)
        .fetch(
          platform: clientPlatformName,
          appVersion: version,
          cached: _cached,
        );
    _cached = fresh;
    state = isBelowMinimum(fresh.config, version);
  }

  /// The server rejected this version with 426.
  void markUnsupported() => state = true;
}
