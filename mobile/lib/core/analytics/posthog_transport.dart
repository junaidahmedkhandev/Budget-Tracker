import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// One queued event, as it's sent.
typedef QueuedEvent = ({
  String uuid,
  String name,
  Map<String, Object?> properties,
  DateTime createdAt,
});

/// One request: the events, the install ID they belong to, and the
/// request's own ID and attempt number, kept the same across retries
/// (PostHog's capture v1 rules).
final class AnalyticsBatch {
  const new({
    required this.requestId,
    required this.attempt,
    required this.distinctId,
    required this.events,
    required this.sentAt,
  });

  final String requestId;
  final int attempt;
  final String distinctId;
  final List<QueuedEvent> events;
  final DateTime sentAt;
}

/// What became of a batch.
sealed class TransportOutcome {
  const new();
}

/// PostHog read the batch: each event's `result` by its uuid (`ok`,
/// `warning`, `drop`, `retry`, or a value added later, counted as stored).
final class Delivered extends TransportOutcome {
  const new(this.results);

  final Map<String, String> results;
}

/// Nothing was stored, for a reason that passes (offline, 404, 408, 429,
/// 5xx, or a 200 without results): send the same batch again later, not
/// before [retryAfter] when the server gave one.
final class RetryLater extends TransportOutcome {
  const new({this.retryAfter});

  final Duration? retryAfter;
}

/// The whole request was refused for good (400, 401, 402, 413, 415, …):
/// sending it again changes nothing.
final class Refused extends TransportOutcome {
  const new(this.status);

  final int status;
}

/// Sends a batch. The real one is [PostHogTransport]; tests use a fake, so
/// they never send a real event.
abstract interface class AnalyticsTransport {
  Future<TransportOutcome> send(AnalyticsBatch batch);

  void close();
}

/// PostHog Cloud EU's capture v1 API (ADR-0004's amendment, PLAN §14.1):
/// `POST https://eu.i.posthog.com/i/v1/analytics/events` with the public
/// project key as a Bearer token and a gzipped JSON body. Every event has
/// `options.process_person_profile: false`, so PostHog makes no person.
/// Nothing is logged but the status code.
final class PostHogTransport implements AnalyticsTransport {
  new({required this._projectKey, required String appVersion, Dio? dio})
    : _client = 'kitaab/$appVersion',
      _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: host,
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 30),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );

  /// The EU host (ADR-0004).
  static const host = 'https://eu.i.posthog.com';
  static const path = '/i/v1/analytics/events';

  final String _projectKey;
  final String _client;
  final Dio _dio;

  /// The request body before gzip: `created_at` and the `batch`.
  static Map<String, Object?> body(AnalyticsBatch batch) => {
    'created_at': _time(batch.sentAt),
    'batch': [
      for (final event in batch.events)
        {
          'event': event.name,
          'uuid': event.uuid,
          'distinct_id': batch.distinctId,
          'timestamp': _time(event.createdAt),
          'properties': event.properties,
          'options': const {'process_person_profile': false},
        },
    ],
  };

  @override
  Future<TransportOutcome> send(AnalyticsBatch batch) async {
    final bytes = Uint8List.fromList(
      gzip.encode(utf8.encode(jsonEncode(body(batch)))),
    );
    final Response<Object?> response;
    try {
      response = await _dio.post<Object?>(
        path,
        data: bytes,
        options: Options(
          headers: {
            'Authorization': 'Bearer $_projectKey',
            Headers.contentTypeHeader: Headers.jsonContentType,
            'Content-Encoding': 'gzip',
            'User-Agent': _client,
            'PostHog-Sdk-Info': _client,
            'PostHog-Request-Id': batch.requestId,
            'PostHog-Attempt': '${batch.attempt}',
            'PostHog-Request-Timestamp': _time(batch.sentAt),
          },
          responseType: ResponseType.json,
          validateStatus: (_) => true,
        ),
      );
    } on DioException {
      return const RetryLater();
    }
    return outcome(response.statusCode ?? 0, response.data, response.headers);
  }

  /// Reads an answer (capture v1's "Responses" and "Retries").
  static TransportOutcome outcome(int status, Object? data, Headers headers) {
    if (status == 200) {
      final results = data is Map ? data['results'] : null;
      if (results is! Map) {
        return const RetryLater();
      }
      return Delivered({
        for (final MapEntry(:key, :value) in results.entries)
          if (key is String)
            key.toLowerCase(): value is Map && value['result'] is String
                ? value['result'] as String
                : 'ok',
      });
    }
    if (status == 404 || status == 408 || status == 429 || status >= 500) {
      final seconds = int.tryParse(headers.value('retry-after') ?? '');
      return RetryLater(
        retryAfter: seconds == null ? null : Duration(seconds: seconds),
      );
    }
    return Refused(status);
  }

  @override
  void close() => _dio.close(force: true);

  /// RFC 3339 in UTC with milliseconds, as capture v1 asks.
  static String _time(DateTime time) => time.toUtc().toIso8601String();
}
