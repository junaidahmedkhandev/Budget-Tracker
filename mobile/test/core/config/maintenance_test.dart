import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/config/maintenance.dart';
import 'package:kitaab/core/settings/local_settings.dart';

import '../../helpers/test_app.dart';

/// The maintenance banner's state (owner, 2D answer 5): the config's
/// `maintenance.active`, or a `503 service_maintenance` from any call until
/// the next config.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const message = {'en': 'Back at 3 pm.', 'ur': 'تین بجے واپس۔'};
  final publicCall = Options(extra: const {authSkipExtra: true});

  ResponseBody problem(String code) =>
      FakeHttpAdapter.json({'status': 503, 'code': code}, status: 503);

  /// A container whose API answers [respond], with [cached] as the config
  /// from the last start.
  ProviderContainer start(
    ResponseBody Function(RequestOptions request) respond, {
    String? cached,
  }) {
    final container = createTestContainer(
      settings: {SettingsKeys.remoteConfig: ?cached},
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
      respond,
    );
    return container;
  }

  Future<void> call(ProviderContainer container) async {
    try {
      await container
          .read(apiClientProvider)
          .get<Object?>('/v1/anything', options: publicCall);
    } on DioException {
      // The answer under test is the failure.
    }
  }

  test('off without a config, and with one that says so', () {
    expect(start((_) => problem('x')).read(maintenanceProvider), isNull);
    expect(
      start(
        (_) => problem('x'),
        cached: cachedConfigSetting(),
      ).read(maintenanceProvider),
      isNull,
    );
  });

  test('on from the first frame when the cached config says so, with its '
      'message', () {
    final container = start(
      (_) => problem('x'),
      cached: cachedConfigSetting(
        maintenance: {'active': true, 'message': message},
      ),
    );

    final notice = container.read(maintenanceProvider)!;
    expect(notice.message!.en, 'Back at 3 pm.');
    expect(notice.message!.ur, 'تین بجے واپس۔');
  });

  test('a 503 service_maintenance from any call turns it on, without a '
      'message', () async {
    final container = start((_) => problem('service_maintenance'));

    await call(container);

    final notice = container.read(maintenanceProvider);
    expect(notice, isNotNull);
    expect(notice!.message, isNull);
  });

  test('other 503s and other failures leave it off', () async {
    for (final answer in [
      problem('config_unavailable'),
      problem('auth_provider_unavailable'),
      FakeHttpAdapter.empty(503),
      FakeHttpAdapter.json({'code': 'service_maintenance'}, status: 500),
    ]) {
      final container = start((_) => answer);
      await call(container);
      expect(container.read(maintenanceProvider), isNull);
    }
  });

  test('a 503 keeps the config message that is already showing', () async {
    final container = start(
      (_) => problem('service_maintenance'),
      cached: cachedConfigSetting(
        maintenance: {'active': true, 'message': message},
      ),
    );

    await call(container);

    expect(container.read(maintenanceProvider)!.message!.en, 'Back at 3 pm.');
  });

  group('after a 503, the next config decides', () {
    for (final (name, answer, cached) in [
      (
        '200, off',
        (RequestOptions request) => request.path == '/v1/config'
            ? FakeHttpAdapter.json(remoteConfigJson())
            : problem('service_maintenance'),
        null,
      ),
      (
        '304 of a config that is off',
        (RequestOptions request) => request.path == '/v1/config'
            ? FakeHttpAdapter.empty(304)
            : problem('service_maintenance'),
        cachedConfigSetting(),
      ),
    ]) {
      test(name, () async {
        final container = start(answer, cached: cached);
        await call(container);
        expect(container.read(maintenanceProvider), isNotNull);

        await container.read(forcedUpdateProvider.notifier).refresh();

        expect(container.read(maintenanceProvider), isNull);
      });
    }

    test('200, on: its message shows', () async {
      final container = start(
        (request) => request.path == '/v1/config'
            ? FakeHttpAdapter.json(
                remoteConfigJson(
                  maintenance: {'active': true, 'message': message},
                ),
              )
            : problem('service_maintenance'),
      );
      await call(container);

      await container.read(forcedUpdateProvider.notifier).refresh();

      expect(container.read(maintenanceProvider)!.message!.ur, 'تین بجے واپس۔');
    });
  });
}
