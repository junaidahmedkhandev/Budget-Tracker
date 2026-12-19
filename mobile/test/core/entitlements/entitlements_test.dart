import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/entitlements/entitlements.dart';
import 'package:kitaab/core/settings/local_settings.dart';

import '../../helpers/auth_fixtures.dart';
import '../../helpers/map_auth_secret_store.dart';
import '../../helpers/test_app.dart';

/// Entitlements on the device (PLAN §19 Phase 2 item 8; 2D plan §5): the
/// free plan for a guest, fetched when signed in, cached per account and
/// removed at sign-out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late List<RequestOptions> requests;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    requests = [];
  });
  tearDown(() => database.close());

  Map<String, Object?> plan(String name, {int quota = 5}) => {
    'plan': name,
    'features': {'export_xlsx': true},
    'quotas': {'books': quota},
  };

  /// A start (signed in when [signedIn]) whose API answers
  /// `/v1/entitlements` with [answer], or a 503.
  Future<ProviderContainer> start({
    bool signedIn = true,
    Map<String, Object?>? answer,
  }) async {
    final store = MapAuthSecretStore();
    if (signedIn) {
      store.values[AuthSession.sessionKey] = storedSession();
    }
    final container = createTestContainer(
      database: database,
      authStore: store,
      settings: await LocalSettingsStore(database).readAll(),
    );
    addTearDown(container.dispose);
    var refreshes = 0;
    container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter((
      request,
    ) {
      requests.add(request);
      return switch (request.path) {
        '/v1/auth/refresh' => FakeHttpAdapter.json(
          tokenPairJson(n: ++refreshes, now: DateTime.now().toUtc()),
        ),
        '/v1/entitlements' when answer != null => FakeHttpAdapter.json(answer),
        _ => FakeHttpAdapter.json({'code': 'internal_error'}, status: 503),
      };
    });
    await container.read(authSessionProvider).load();
    return container;
  }

  /// Builds the provider, as startup step 5 does, and lets its fetch end.
  Future<EntitlementsDto> settled(ProviderContainer container) async {
    container.read(entitlementsProvider);
    await pumpEventQueue(times: 50);
    final value = container.read(entitlementsProvider);
    return value;
  }

  Future<Map<String, Object?>?> cache() async =>
      switch ((await LocalSettingsStore(database)
          .readAll())[SettingsKeys.accountEntitlements]) {
        null => null,
        final json => jsonDecode(json) as Map<String, Object?>,
      };

  List<String> calls() => [
    for (final request in requests)
      if (request.path == '/v1/entitlements') request.path,
  ];

  test('a guest has the free plan, and nothing is fetched', () async {
    final container = await start(signedIn: false, answer: plan('plus'));

    final value = await settled(container);

    expect(value.plan, 'free');
    expect(value.quotas, isEmpty);
    expect(calls(), isEmpty);
    expect(await cache(), isNull);
  });

  test('signed in, they are fetched and cached with the account', () async {
    final container = await start(answer: plan('plus'));

    final value = await settled(container);

    expect(value.plan, 'plus');
    expect(value.quotas, {'books': 5});
    expect(calls(), hasLength(1));
    expect(await cache(), {'userId': testUserId, 'entitlements': plan('plus')});
  });

  test('offline, the cache from the last start holds', () async {
    await settled(await start(answer: plan('plus', quota: 7)));

    final value = await settled(await start());

    expect(value.plan, 'plus');
    expect(value.quotas, {'books': 7});
  });

  test("another account's cache is ignored", () async {
    await LocalSettingsStore(database).write(
      SettingsKeys.accountEntitlements,
      jsonEncode({'userId': 'someone-else', 'entitlements': plan('plus')}),
    );

    expect((await settled(await start())).plan, 'free');
  });

  test('a damaged cache counts as none', () async {
    await LocalSettingsStore(database)
        .write(SettingsKeys.accountEntitlements, '{"userId":');

    expect((await settled(await start())).plan, 'free');
  });

  test('sign-out removes the cache and goes back to the free plan', () async {
    final container = await start(answer: plan('plus'));
    await settled(container);

    await container.read(authSessionProvider).signOut();
    await pumpEventQueue(times: 50);

    expect(container.read(entitlementsProvider).plan, 'free');
    expect(await cache(), isNull);
  });

  test('account deletion does too', () async {
    final container = await start(answer: plan('plus'));
    await settled(container);

    await container
        .read(authSessionProvider)
        .signOut(SignOutReason.accountDeleted);
    await pumpEventQueue(times: 50);

    expect(container.read(entitlementsProvider).plan, 'free');
    expect(await cache(), isNull);
  });

  test('a cache a signed-out start finds is removed', () async {
    await LocalSettingsStore(database).write(
      SettingsKeys.accountEntitlements,
      jsonEncode({'userId': testUserId, 'entitlements': plan('plus')}),
    );

    await settled(await start(signedIn: false));

    expect(await cache(), isNull);
  });

  test('a sign-in fetches them', () async {
    final container = await start(signedIn: false, answer: plan('plus'));
    await settled(container);

    await container
        .read(authSessionProvider)
        .start(tokenPair(now: DateTime.now().toUtc()));
    await pumpEventQueue(times: 50);

    expect(container.read(entitlementsProvider).plan, 'plus');
    expect(calls(), hasLength(1));
  });

  test('an answer that arrives after a sign-out is dropped', () async {
    final container = await start(answer: plan('plus'));
    container.read(entitlementsProvider);
    // Signed out before the fetch's answer is read.
    await container.read(authSessionProvider).signOut();
    await pumpEventQueue(times: 50);

    expect(container.read(entitlementsProvider).plan, 'free');
    expect(await cache(), isNull);
  });
}
