import 'dart:async';

import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/current_remote_config.dart';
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
/// is above this version, or when the server answered 426 to any call
/// (`/v1/config` included, PLAN §10.4).
@Riverpod(keepAlive: true)
class ForcedUpdate extends _$ForcedUpdate {
  CachedRemoteConfig? _cached;

  /// Decided from the cached config and the remembered 426, so it holds
  /// offline from the first frame.
  @override
  bool build() {
    final settings = ref.read(initialSettingsProvider);
    final version = ref.read(appInfoProvider).version;
    final cached = _cached = CachedRemoteConfig.tryParse(
      settings[SettingsKeys.remoteConfig],
    );
    return settings[SettingsKeys.unsupportedVersion] == version.toString() ||
        (cached != null && isBelowMinimum(cached.config, version));
  }

  /// Fetches the remote config (after the first frame, PLAN §3.4 step 3) and
  /// decides again; the server may also lower the minimum. Only this answer
  /// lifts a remembered 426. Offline, a 426 or a server error throws and
  /// keeps the current decision.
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
    ref.read(currentRemoteConfigProvider.notifier).received(fresh);
    final blocked = isBelowMinimum(fresh.config, version);
    state = blocked;
    if (!blocked) {
      await ref
          .read(localSettingsStoreProvider)
          .remove(SettingsKeys.unsupportedVersion);
    }
  }

  /// The server refused this version with a 426: remembered for the next
  /// starts.
  void markUnsupported() {
    state = true;
    unawaited(
      ref
          .read(localSettingsStoreProvider)
          .write(
            SettingsKeys.unsupportedVersion,
            ref.read(appInfoProvider).version.toString(),
          ),
    );
  }
}
