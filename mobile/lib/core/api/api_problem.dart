import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';

/// A failed API call, reduced to what the app may show and report: the
/// stable `code` (PLAN §10.5), the HTTP status, the field codes of a
/// `validation_failed`, `Retry-After` and the correlation ID. Nothing from
/// the request (a password, a token, an email) is ever kept, and
/// [toString] prints the code only, so logs and crash reports stay clean.
final class ApiProblem implements Exception, ErrorWithCode {
  const new(
    this.code, {
    this.status,
    this.fieldErrors = const {},
    this.retryAfter,
    this.correlationId,
  });

  /// Reads a failed Dio call. A ProblemDetails body gives its `code`; a
  /// response without one gets a code from its status; no response at all
  /// (offline, a timeout, a reset connection) is [networkUnavailable].
  factory fromDio(DioException error) {
    if (error.error case final ApiProblem problem) {
      return problem;
    }
    final response = error.response;
    if (response == null) {
      return error.type == DioExceptionType.cancel
          ? const ApiProblem(requestCancelled)
          : const ApiProblem(networkUnavailable);
    }
    final status = response.statusCode;
    final body = _bodyOf(response.data);
    final code = body?['code'];
    return ApiProblem(
      code is String && code.isNotEmpty ? code : _codeForStatus(status),
      status: status,
      fieldErrors: _fieldErrorsOf(body?['errors']),
      retryAfter: _retryAfterOf(response.headers.value('retry-after')),
      correlationId: switch (body?['correlationId']) {
        final String id when id.isNotEmpty => id,
        _ => null,
      },
    );
  }

  /// No response: offline, the server unreachable, a timeout. App-only.
  static const networkUnavailable = 'network_unavailable';

  /// The call was cancelled by the app. App-only.
  static const requestCancelled = 'request_cancelled';

  /// A response the app can't read. App-only.
  static const unexpectedResponse = 'unexpected_response';

  /// Google sign-in can't run on this device or build (no client ID, or
  /// Credential Manager unavailable or misconfigured). App-only.
  static const googleUnavailable = 'google_unavailable';

  /// Google sign-in on the device failed for another reason (interrupted, or
  /// no Google account to choose). App-only.
  static const googleFailed = 'google_failed';

  /// The server is under maintenance (503, PLAN §10.5): the app shows its
  /// maintenance banner.
  static const serviceMaintenance = 'service_maintenance';

  @override
  final String code;
  final int? status;

  /// `errors` of a `validation_failed`: field name to its codes.
  final Map<String, List<String>> fieldErrors;
  final Duration? retryAfter;

  /// The server's request ID, shown with the generic message (PLAN §10.5).
  final String? correlationId;

  bool get isNetwork => code == networkUnavailable;

  /// The first code for [field], if the server gave one.
  String? fieldCode(String field) {
    final codes = fieldErrors[field];
    return codes == null || codes.isEmpty ? null : codes.first;
  }

  @override
  String toString() => 'ApiProblem($code)';

  static Map<String, Object?>? _bodyOf(Object? data) {
    if (data is Map<String, Object?>) {
      return data;
    }
    if (data is String && data.isNotEmpty) {
      try {
        final decoded = jsonDecode(data);
        return decoded is Map<String, Object?> ? decoded : null;
      } on FormatException {
        return null;
      }
    }
    return null;
  }

  static String _codeForStatus(int? status) => switch (status) {
    426 => 'app_version_unsupported',
    429 => 'rate_limited',
    final int s when s >= 500 => 'internal_error',
    _ => unexpectedResponse,
  };

  static Map<String, List<String>> _fieldErrorsOf(Object? errors) {
    if (errors is! Map<String, Object?>) {
      return const {};
    }
    return {
      for (final MapEntry(:key, :value) in errors.entries)
        if (value is List<Object?>) key: [...value.whereType<String>()],
    };
  }

  static Duration? _retryAfterOf(String? header) {
    final seconds = int.tryParse(header?.trim() ?? '');
    return seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
  }
}
