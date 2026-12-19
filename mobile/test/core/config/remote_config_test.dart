import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/config/app_info.dart';
import 'package:kitaab/core/config/app_version.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/config/remote_config.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/settings/local_settings.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/map_auth_secret_store.dart';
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
        container
            .read(apiClientProvider)
            .get<Object?>('/v1/anything', options: _publicCall),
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

  group('a 426, remembered (stop C, F1)', () {
    late AppDatabase database;

    setUp(() => database = AppDatabase(NativeDatabase.memory()));
    tearDown(() => database.close());

    ResponseBody unsupported() => FakeHttpAdapter.json({
      'code': 'app_version_unsupported',
    }, status: statusAppVersionUnsupported);

    /// A start of the app on what the earlier ones saved, as [version].
    Future<ProviderContainer> start(
      ResponseBody Function(RequestOptions request) respond, {
      AppVersion version = testAppVersion,
    }) async {
      final settings = await LocalSettingsStore(database).readAll();
      final container = createTestContainer(
        database: database,
        settings: settings,
        appInfo: AppInfo(
          version: version,
          packageName: testAppInfo.packageName,
        ),
      );
      container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
        respond,
      );
      return container;
    }

    ResponseBody offline(RequestOptions request) =>
        throw DioException.connectionError(
          requestOptions: request,
          reason: 'offline',
        );

    /// Runs one start whose config call gets a 426.
    Future<void> blockedStart() async {
      final container = await start((_) => unsupported());
      await expectLater(
        container.read(forcedUpdateProvider.notifier).refresh(),
        throwsA(isA<DioException>()),
      );
      expect(container.read(forcedUpdateProvider), isTrue);
    }

    test('the next start, offline, is blocked from its first read', () async {
      await blockedStart();

      final container = await start(offline);

      expect(container.read(forcedUpdateProvider), isTrue);
      await expectLater(
        container.read(forcedUpdateProvider.notifier).refresh(),
        throwsA(isA<DioException>()),
      );
      expect(container.read(forcedUpdateProvider), isTrue);
      expect((await start(offline)).read(forcedUpdateProvider), isTrue);
    });

    test('a cached config that allows this version does not lift it', () async {
      await LocalSettingsStore(database).write(
        SettingsKeys.remoteConfig,
        cachedConfigSetting(minSupportedVersion: '1.0.0'),
      );
      await blockedStart();

      expect((await start(offline)).read(forcedUpdateProvider), isTrue);
    });

    test('a newer app version ignores it', () async {
      await blockedStart();

      final updated = await start(offline, version: const AppVersion(1, 5, 0));

      expect(updated.read(forcedUpdateProvider), isFalse);
    });

    for (final (name, answer) in [
      ('200', (RequestOptions _) => FakeHttpAdapter.json(remoteConfigJson())),
      ('304', (RequestOptions _) => FakeHttpAdapter.empty(304)),
    ]) {
      test('a $name that allows this version lifts it for good', () async {
        await LocalSettingsStore(database).write(
          SettingsKeys.remoteConfig,
          cachedConfigSetting(minSupportedVersion: '1.0.0'),
        );
        await blockedStart();

        final container = await start(answer);
        await container.read(forcedUpdateProvider.notifier).refresh();

        expect(container.read(forcedUpdateProvider), isFalse);
        expect((await start(offline)).read(forcedUpdateProvider), isFalse);
      });
    }

    test('an answer from another call does not lift it', () async {
      await blockedStart();

      final container = await start(
        (_) => FakeHttpAdapter.json(<String, Object?>{}),
      );
      await container
          .read(apiClientProvider)
          .get<Object?>('/v1/anything', options: _publicCall);

      expect(container.read(forcedUpdateProvider), isTrue);
      expect((await start(offline)).read(forcedUpdateProvider), isTrue);
    });
  });

  group('signed in', () {
    /// A start with a stored session and no access token yet.
    ({ProviderContainer container, FakeHttpAdapter adapter}) signedIn(
      ResponseBody Function(RequestOptions request) respond,
    ) {
      final container = createTestContainer(
        authStore: MapAuthSecretStore()
          ..values[AuthSession.deviceIdKey] = testDeviceId
          ..values[AuthSession.sessionKey] = storedSession(),
      );
      final adapter = FakeHttpAdapter(respond);
      container.read(apiClientProvider).httpClientAdapter = adapter;
      return (container: container, adapter: adapter);
    }

    test('the config call carries no token and waits for no refresh, even '
        'when a refresh would fail', () async {
      final app = signedIn(
        (request) => request.path == '/v1/config'
            ? FakeHttpAdapter.json(remoteConfigJson())
            : throw DioException.connectionError(
                requestOptions: request,
                reason: 'offline',
              ),
      );

      await withClock(
        Clock.fixed(authNow),
        () => app.container.read(forcedUpdateProvider.notifier).refresh(),
      );

      final request = app.adapter.requests.single;
      expect(request.path, '/v1/config');
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(request.headers['X-Device-Id'], testDeviceId);
      expect(app.container.read(authSessionProvider).state, isA<SignedIn>());
    });

    test('a 426 on a refresh shows the update and keeps the session', () async {
      final app = signedIn(
        (_) => FakeHttpAdapter.json({
          'code': 'app_version_unsupported',
        }, status: statusAppVersionUnsupported),
      );

      await withClock(Clock.fixed(authNow), () async {
        await expectLater(
          app.container.read(authApiProvider).me(),
          throwsA(isA<Exception>()),
        );
      });

      expect(app.adapter.requests.single.path, '/v1/auth/refresh');
      expect(app.container.read(forcedUpdateProvider), isTrue);
      expect(app.container.read(authSessionProvider).state, isA<SignedIn>());
    });
  });
}

/// Another call than the config one that a guest may make (a public one,
/// as the sign-in calls are): a guest's other calls never leave the phone
/// (`GuestAllowListInterceptor`).
final _publicCall = Options(extra: const {authSkipExtra: true});
