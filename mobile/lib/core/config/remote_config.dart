import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:kitaab/core/api/generated/models/remote_config_dto.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:meta/meta.dart';

/// The last remote config the server sent, with its ETag. It is kept in
/// `kv_settings`, so the forced-update decision works offline from the first
/// frame (PLAN §3.4).
@immutable
final class CachedRemoteConfig {
  const new({required this.config, this.etag});

  final RemoteConfigDto config;
  final String? etag;

  /// Parses the stored form, or returns null when it is missing or unreadable
  /// (for example written by an older app version).
  static CachedRemoteConfig? tryParse(String? stored) {
    if (stored == null) {
      return null;
    }
    try {
      final json = jsonDecode(stored) as Map<String, Object?>;
      return CachedRemoteConfig(
        config: RemoteConfigDto.fromJson(
          json['config']! as Map<String, Object?>,
        ),
        etag: json['etag'] as String?,
      );
    } on Object {
      return null;
    }
  }

  String toStorage() => jsonEncode({'etag': etag, 'config': config.toJson()});
}

/// Whether this app version is below the config's minimum. A minimum the app
/// can't parse never blocks the app.
bool isBelowMinimum(RemoteConfigDto config, AppVersion appVersion) {
  final minimum = AppVersion.tryParse(config.minSupportedVersion);
  return minimum != null && appVersion < minimum;
}

/// Fetches `GET /v1/config` (PLAN §10.3) with the cached ETag and stores what
/// comes back. The call is anonymous, also when signed in: it must not wait
/// for a session refresh, which the server may refuse (a 426) or which may
/// fail.
class RemoteConfigRepository {
  new(this._dio, this._settings);

  final Dio _dio;
  final LocalSettingsStore _settings;

  /// The current config: new from the server, or [cached] on a 304.
  Future<CachedRemoteConfig> fetch({
    required String platform,
    required AppVersion appVersion,
    CachedRemoteConfig? cached,
  }) async {
    final response = await _dio.get<Map<String, Object?>>(
      '/v1/config',
      queryParameters: {
        'platform': platform,
        'appVersion': appVersion.toString(),
      },
      options: Options(
        extra: const {authSkipExtra: true},
        headers: {if (cached?.etag != null) 'If-None-Match': cached!.etag},
        validateStatus: (status) =>
            status == 200 || (status == 304 && cached != null),
      ),
    );
    if (response.statusCode == 304) {
      return cached!;
    }

    final fresh = CachedRemoteConfig(
      config: RemoteConfigDto.fromJson(response.data!),
      etag: response.headers.value('etag'),
    );
    await _settings.write(SettingsKeys.remoteConfig, fresh.toStorage());
    return fresh;
  }
}
