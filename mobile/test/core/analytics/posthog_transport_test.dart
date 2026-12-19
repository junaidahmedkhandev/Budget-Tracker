import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/analytics/posthog_transport.dart';

/// The transport against PostHog's documented capture v1 contract
/// (posthog.com/docs/api/capture-v1, read 2026-12-19): the request it builds
/// and how it reads each answer. Nothing leaves the test: Dio's adapter is a
/// fake.
void main() {
  final sentAt = DateTime.utc(2026, 12, 19, 9, 30, 0, 250);
  final batch = AnalyticsBatch(
    requestId: '1b4e28ba-2fa1-4d3b-a3f5-ef19b5a7633b',
    attempt: 2,
    distinctId: '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b',
    sentAt: sentAt,
    events: [
      (
        uuid: '01940000-0000-7000-8000-000000000001',
        name: 'app_opened',
        properties: {'cold_start': true, r'$geoip_disable': true},
        createdAt: DateTime.utc(2026, 12, 19, 9, 29),
      ),
    ],
  );

  ({PostHogTransport transport, _CapturingAdapter adapter}) build(
    ResponseBody Function() respond,
  ) {
    final adapter = _CapturingAdapter(respond);
    final dio = Dio(BaseOptions(baseUrl: PostHogTransport.host))
      ..httpClientAdapter = adapter;
    return (
      transport: PostHogTransport(
        projectKey: 'phc_test',
        appVersion: '0.1.0',
        dio: dio,
      ),
      adapter: adapter,
    );
  }

  ResponseBody json(Object body, {int status = 200}) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  test('posts the gzipped batch to the EU capture v1 endpoint', () async {
    final (:transport, :adapter) = build(
      () => json({
        'results': {
          '01940000-0000-7000-8000-000000000001': {'result': 'ok'},
        },
      }),
    );

    await transport.send(batch);

    final request = adapter.request!;
    expect(
      request.uri.toString(),
      'https://eu.i.posthog.com/i/v1/analytics/events',
    );
    expect(request.method, 'POST');
    expect(request.headers['Authorization'], 'Bearer phc_test');
    expect(request.headers[Headers.contentTypeHeader], 'application/json');
    expect(request.headers['Content-Encoding'], 'gzip');
    expect(request.headers['User-Agent'], 'kitaab/0.1.0');
    expect(request.headers['PostHog-Sdk-Info'], 'kitaab/0.1.0');
    expect(request.headers['PostHog-Request-Id'], batch.requestId);
    expect(request.headers['PostHog-Attempt'], '2');
    expect(
      request.headers['PostHog-Request-Timestamp'],
      '2026-12-19T09:30:00.250Z',
    );

    final body = jsonDecode(utf8.decode(gzip.decode(adapter.body!)));
    expect(body, {
      'created_at': '2026-12-19T09:30:00.250Z',
      'batch': [
        {
          'event': 'app_opened',
          'uuid': '01940000-0000-7000-8000-000000000001',
          'distinct_id': '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b',
          'timestamp': '2026-12-19T09:29:00.000Z',
          'properties': {'cold_start': true, r'$geoip_disable': true},
          'options': {'process_person_profile': false},
        },
      ],
    });
  });

  test('a 200 gives each event its result, by lowercase uuid', () async {
    final (:transport, adapter: _) = build(
      () => json({
        'results': {
          '01940000-0000-7000-8000-00000000000A': {'result': 'retry'},
          '01940000-0000-7000-8000-000000000002': {
            'result': 'drop',
            'details': 'event_too_big',
          },
          '01940000-0000-7000-8000-000000000003': {'other': 1},
        },
      }),
    );

    final outcome = await transport.send(batch);

    expect(outcome, isA<Delivered>());
    expect((outcome as Delivered).results, {
      '01940000-0000-7000-8000-00000000000a': 'retry',
      '01940000-0000-7000-8000-000000000002': 'drop',
      '01940000-0000-7000-8000-000000000003': 'ok',
    });
  });

  test('a 200 without results is retried (as PostHog SDKs do)', () async {
    final (:transport, adapter: _) = build(() => json({'status': 'ok'}));

    expect(await transport.send(batch), isA<RetryLater>());
  });

  group('the answers to retry', () {
    for (final status in [404, 408, 429, 500, 502, 503, 504]) {
      test('$status', () async {
        final (:transport, adapter: _) = build(
          () => json({'error': 'x'}, status: status),
        );
        expect(await transport.send(batch), isA<RetryLater>());
      });
    }

    test("a 429's Retry-After is kept", () async {
      final (:transport, adapter: _) = build(
        () => ResponseBody.fromString(
          '',
          429,
          headers: {
            'retry-after': ['120'],
          },
        ),
      );
      final outcome = await transport.send(batch);
      expect((outcome as RetryLater).retryAfter, const Duration(seconds: 120));
    });

    test('no network', () async {
      final adapter = _CapturingAdapter(
        () => throw const SocketExceptionLike(),
      );
      final dio = Dio(BaseOptions(baseUrl: PostHogTransport.host))
        ..httpClientAdapter = adapter;
      final transport = PostHogTransport(
        projectKey: 'phc_test',
        appVersion: '0.1.0',
        dio: dio,
      );
      expect(await transport.send(batch), isA<RetryLater>());
    });
  });

  group('the answers that drop the batch', () {
    for (final status in [400, 401, 402, 413, 415]) {
      test('$status', () async {
        final (:transport, adapter: _) = build(
          () => json({'error': 'x'}, status: status),
        );
        final outcome = await transport.send(batch);
        expect(outcome, isA<Refused>());
        expect((outcome as Refused).status, status);
      });
    }
  });
}

/// Stands in for a socket error from the adapter.
final class SocketExceptionLike implements Exception {
  const new();
}

/// Records the request and its body, then answers.
class _CapturingAdapter implements HttpClientAdapter {
  new(this.respond);

  final ResponseBody Function() respond;
  RequestOptions? request;
  Uint8List? body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    final chunks = await requestStream?.toList() ?? const [];
    body = Uint8List.fromList([for (final c in chunks) ...c]);
    return respond();
  }

  @override
  void close({bool force = false}) {}
}
