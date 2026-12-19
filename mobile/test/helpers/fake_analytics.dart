import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:kitaab/core/analytics/analytics_providers.dart';
import 'package:kitaab/core/analytics/posthog_transport.dart';
import 'package:kitaab/core/config/app_config.dart';

import 'test_app.dart';

/// A project key for tests: the shape of a real one, belonging to nothing.
/// The transport is always [FakeAnalyticsTransport], so nothing is sent.
const testPosthogKey = 'phc_testkeyfortestsonly0000000000000000000000';

/// Records every batch and answers from [answer] (by default every event
/// `ok`). Each batch is kept as it was handed over.
class FakeAnalyticsTransport implements AnalyticsTransport {
  new({this.answer});

  FutureOr<TransportOutcome> Function(AnalyticsBatch batch)? answer;

  final batches = <AnalyticsBatch>[];
  bool closed = false;

  /// Every event sent so far, oldest first.
  List<QueuedEvent> get events => [
    for (final batch in batches) ...batch.events,
  ];

  /// The events named [name].
  List<QueuedEvent> named(String name) =>
      events.where((e) => e.name == name).toList();

  @override
  Future<TransportOutcome> send(AnalyticsBatch batch) async {
    batches.add(batch);
    return await answer?.call(batch) ?? allOk(batch);
  }

  @override
  void close() => closed = true;

  static Delivered allOk(AnalyticsBatch batch) =>
      Delivered({for (final e in batch.events) e.uuid: 'ok'});
}

/// Counts the transports built: none may be built before consent.
class TransportFactorySpy {
  new(this.transport);

  final FakeAnalyticsTransport transport;
  final keys = <String>[];

  AnalyticsTransport build(String key) {
    keys.add(key);
    return transport;
  }
}

/// A build with a project key (pass it as `config:`). Without it tests have
/// no key, so analytics never starts.
final analyticsTestConfig = AppConfig(
  flavor: testAppConfig.flavor,
  apiBaseUrl: testAppConfig.apiBaseUrl,
  posthogProjectKey: testPosthogKey,
);

/// Overrides that send to [spy]'s fake transport, with Android 13 as the OS.
List<Override> analyticsOverrides(TransportFactorySpy spy) => [
  analyticsTransportFactoryProvider.overrideWithValue(spy.build),
  osMajorReaderProvider.overrideWithValue(() async => 13),
];
