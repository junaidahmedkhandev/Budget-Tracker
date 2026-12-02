import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/config/remote_config.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/settings/local_settings.dart';

import '../../helpers/test_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RemoteConfigRepository through the app client', () {
    test(
      'sends the query and the app headers, and caches the answer',
      () async {
        final container = createTestContainer();
        final adapter = FakeHttpAdapter(
          (_) => FakeHttpAdapter.json(
            remoteConfigJson(minSupportedVersion: '1.2.0'),
            headers: {
              'etag': ['"abc"'],
            },
          ),
        );
        container.read(apiClientProvider).httpClientAdapter = adapter;
        container.read(appLocaleProvider.notifier).select(AppLocales.urdu);

        final result = await container
            .read(remoteConfigRepositoryProvider)
            .fetch(platform: 'android', appVersion: testAppVersion);

        final request = adapter.requests.single;
        expect(
          request.uri.toString(),
          startsWith('http://10.0.2.2:8080/v1/config'),
        );
        expect(request.uri.queryParameters, {
          'platform': 'android',
          'appVersion': '1.4.0',
        });
        expect(request.headers['X-App-Version'], '1.4.0');
        expect(request.headers['X-Platform'], 'android');
        expect(request.headers['Accept-Language'], 'ur');
        expect(request.headers.containsKey('If-None-Match'), isFalse);

        expect(result.config.minSupportedVersion, '1.2.0');
        expect(result.etag, '"abc"');
        final saved = await container
            .read(localSettingsStoreProvider)
            .readAll();
        expect(
          CachedRemoteConfig.tryParse(saved[SettingsKeys.remoteConfig])?.etag,
          '"abc"',
        );
      },
    );

    test('a 304 for the cached ETag keeps the cached config', () async {
      final container = createTestContainer();
      final adapter = FakeHttpAdapter((_) => FakeHttpAdapter.empty(304));
      container.read(apiClientProvider).httpClientAdapter = adapter;
      final cached = CachedRemoteConfig.tryParse(
        cachedConfigSetting(minSupportedVersion: '1.1.0', etag: '"old"'),
      )!;

      final result = await container
          .read(remoteConfigRepositoryProvider)
          .fetch(
            platform: 'android',
            appVersion: testAppVersion,
            cached: cached,
          );

      expect(adapter.requests.single.headers['If-None-Match'], '"old"');
      expect(result, same(cached));
    });

    test('ignores fields this app version does not know', () async {
      final container = createTestContainer();
      container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
        (_) => FakeHttpAdapter.json({
          ...remoteConfigJson(),
          'addedInALaterRelease': {'anything': true},
        }),
      );

      final result = await container
          .read(remoteConfigRepositoryProvider)
          .fetch(platform: 'android', appVersion: testAppVersion);

      expect(result.config.latestVersion, '1.4.0');
    });

    test('a 426 from any request turns on the forced update', () async {
      final container = createTestContainer();
      container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
        (_) => FakeHttpAdapter.json({
          'code': 'app_version_unsupported',
        }, status: statusAppVersionUnsupported),
      );
      expect(container.read(forcedUpdateProvider), isFalse);

      await expectLater(
        container.read(apiClientProvider).get<Object?>('/v1/anything'),
        throwsA(isA<DioException>()),
      );

      expect(container.read(forcedUpdateProvider), isTrue);
    });
  });

  group('ForcedUpdate', () {
    test('is off without a cached config', () {
      expect(createTestContainer().read(forcedUpdateProvider), isFalse);
    });

    test('is on at startup when the cached minimum is above this version', () {
      final container = createTestContainer(
        settings: {
          SettingsKeys.remoteConfig: cachedConfigSetting(
            minSupportedVersion: '1.5.0',
          ),
        },
      );
      expect(container.read(forcedUpdateProvider), isTrue);
    });

    test('is off when this version meets the minimum exactly', () {
      final container = createTestContainer(
        settings: {
          SettingsKeys.remoteConfig: cachedConfigSetting(
            minSupportedVersion: '1.4.0',
          ),
        },
      );
      expect(container.read(forcedUpdateProvider), isFalse);
    });

    test('ignores a minimum it cannot parse, and an unreadable cache', () {
      for (final stored in [
        cachedConfigSetting(minSupportedVersion: 'two'),
        '{not json',
      ]) {
        final container = createTestContainer(
          settings: {SettingsKeys.remoteConfig: stored},
        );
        expect(container.read(forcedUpdateProvider), isFalse, reason: stored);
      }
    });

    test('a refresh decides again, both ways', () async {
      final container = createTestContainer(
        settings: {
          SettingsKeys.remoteConfig: cachedConfigSetting(
            minSupportedVersion: '2.0.0',
          ),
        },
      );
      var minimum = '1.0.0';
      container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
        (_) => FakeHttpAdapter.json(
          remoteConfigJson(minSupportedVersion: minimum),
        ),
      );
      expect(container.read(forcedUpdateProvider), isTrue);

      await container.read(forcedUpdateProvider.notifier).refresh();
      expect(container.read(forcedUpdateProvider), isFalse);

      minimum = '1.5.0';
      await container.read(forcedUpdateProvider.notifier).refresh();
      expect(container.read(forcedUpdateProvider), isTrue);
    });

    test('offline keeps the cached decision', () async {
      final container = createTestContainer(
        settings: {
          SettingsKeys.remoteConfig: cachedConfigSetting(
            minSupportedVersion: '2.0.0',
          ),
        },
      );
      container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
        (request) => throw DioException.connectionError(
          requestOptions: request,
          reason: 'offline',
        ),
      );

      await expectLater(
        container.read(forcedUpdateProvider.notifier).refresh(),
        throwsA(isA<DioException>()),
      );
      expect(container.read(forcedUpdateProvider), isTrue);
    });
  });
}
