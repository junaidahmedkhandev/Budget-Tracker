import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/api/api_client.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/config/forced_update.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/features/notices/application/remote_notices.dart';

import '../../helpers/test_app.dart';

/// The remote config's notices on Home (owner, 2D answer 5): dismissible
/// except `critical`, dismissed IDs kept and pruned.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;

  setUp(() => database = AppDatabase(NativeDatabase.memory()));
  tearDown(() => database.close());

  final notices = [
    noticeJson('n-info'),
    noticeJson('n-warning', severity: 'warning'),
    noticeJson('n-critical', severity: 'critical'),
    noticeJson('n-new-kind', severity: 'urgent'),
  ];

  /// A start with [notices] cached, as the last start left them in the
  /// database, and the API answering [fresh] as the next config.
  Future<ProviderContainer> start({
    List<Map<String, Object?>>? cached,
    List<Map<String, Object?>>? fresh,
  }) async {
    final store = LocalSettingsStore(database);
    if (cached != null) {
      await store.write(
        SettingsKeys.remoteConfig,
        cachedConfigSetting(notices: cached),
      );
    }
    final container = createTestContainer(
      database: database,
      settings: await store.readAll(),
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider).httpClientAdapter = FakeHttpAdapter(
      (_) => FakeHttpAdapter.json(remoteConfigJson(notices: fresh ?? [])),
    );
    return container;
  }

  List<String> shown(ProviderContainer container) => [
    for (final notice in container.read(remoteNoticesProvider)) notice.id,
  ];

  Future<Object?> stored() async =>
      switch ((await LocalSettingsStore(database)
          .readAll())[SettingsKeys.noticesDismissed]) {
        null => null,
        final json => jsonDecode(json),
      };

  test('none without a config', () async {
    expect(shown(await start()), isEmpty);
  });

  test('every notice shows, in the config order', () async {
    expect(shown(await start(cached: notices)), [
      'n-info',
      'n-warning',
      'n-critical',
      'n-new-kind',
    ]);
  });

  test('severities: an unknown one is info; only critical stays', () {
    NoticeSeverity of(String severity) => NoticeSeverity.of(
      NoticeDto.fromJson(noticeJson('x', severity: severity)),
    );
    expect(of('info'), NoticeSeverity.info);
    expect(of('warning'), NoticeSeverity.warning);
    expect(of('critical'), NoticeSeverity.critical);
    expect(of('urgent'), NoticeSeverity.info);
    expect(NoticeSeverity.critical.dismissible, isFalse);
    expect(NoticeSeverity.warning.dismissible, isTrue);
  });

  test('dismissing hides a notice and keeps its ID, also for the next '
      'start', () async {
    final container = await start(cached: notices);

    await container.read(remoteNoticesProvider.notifier).dismiss('n-warning');
    await container.read(remoteNoticesProvider.notifier).dismiss('n-new-kind');

    expect(shown(container), ['n-info', 'n-critical']);
    expect(await stored(), ['n-new-kind', 'n-warning']);
    expect(shown(await start(cached: notices)), ['n-info', 'n-critical']);
  });

  test('a critical notice cannot be dismissed', () async {
    final container = await start(cached: notices);

    await container.read(remoteNoticesProvider.notifier).dismiss('n-critical');

    expect(shown(container), contains('n-critical'));
    expect(await stored(), isNull);
  });

  test('a critical notice shows even if its ID was dismissed before', () async {
    await LocalSettingsStore(database)
        .write(SettingsKeys.noticesDismissed, jsonEncode(['n-critical']));

    expect(shown(await start(cached: notices)), contains('n-critical'));
  });

  test('an unknown ID is ignored', () async {
    final container = await start(cached: notices);

    await container.read(remoteNoticesProvider.notifier).dismiss('n-gone');

    expect(shown(container), hasLength(4));
    expect(await stored(), isNull);
  });

  test('dismissed IDs the next config no longer sends are pruned', () async {
    final container = await start(
      cached: notices,
      fresh: [noticeJson('n-info'), noticeJson('n-later')],
    );
    final remote = container.read(remoteNoticesProvider.notifier);
    await remote.dismiss('n-info');
    await remote.dismiss('n-warning');

    await container.read(forcedUpdateProvider.notifier).refresh();
    await pumpEventQueue();

    expect(shown(container), ['n-later']);
    expect(await stored(), ['n-info']);
  });

  test('the last pruned ID removes the setting', () async {
    final container = await start(cached: notices);
    await container.read(remoteNoticesProvider.notifier).dismiss('n-info');

    await container.read(forcedUpdateProvider.notifier).refresh();
    await pumpEventQueue();

    expect(shown(container), isEmpty);
    expect(await stored(), isNull);
  });

  test('a damaged setting shows the notices again', () async {
    await LocalSettingsStore(database)
        .write(SettingsKeys.noticesDismissed, '{not json');

    expect(shown(await start(cached: notices)), hasLength(4));
  });
}
