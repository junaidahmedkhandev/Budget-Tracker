import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Removes anything personal from a crash report before it leaves the phone
/// (ADR-0003, CLAUDE.md: never tokens, passwords, amounts, notes, payees or
/// custom names). What remains is the exception type, the stack trace, the
/// device and app context, and our stable error codes.
///
/// Exception messages are dropped because Dart builds them from runtime
/// values, which can be any of the above. An [ErrorWithCode] (for example a
/// [DomainRuleException]) keeps only its code.
SentryEvent scrubEvent(SentryEvent event, Hint hint) {
  event
    ..user = null
    ..request = null
    ..serverName = null
    ..message = null;
  for (final exception in event.exceptions ?? const <SentryException>[]) {
    final throwable = exception.throwable;
    exception.value = throwable is ErrorWithCode ? throwable.code : null;
  }
  event.breadcrumbs = [
    for (final crumb in event.breadcrumbs ?? const <Breadcrumb>[])
      ?scrubBreadcrumb(crumb, hint),
  ];
  return event;
}

/// Keeps a breadcrumb's category, type, level and time. HTTP breadcrumbs keep
/// the method, status code and the URL without its query, its fragment (an
/// email link's token travels there, 2C plan §2.1) or its user info, and with
/// every ID in its path (a session's, for example) replaced by `:id`.
/// Console output is dropped entirely.
Breadcrumb? scrubBreadcrumb(Breadcrumb? breadcrumb, Hint hint) {
  if (breadcrumb == null || breadcrumb.category == 'console') {
    return null;
  }
  final data = breadcrumb.data;
  if (breadcrumb.category == 'http' && data != null) {
    final url = Uri.tryParse('${data['url'] ?? ''}');
    breadcrumb.data = {
      if (data['method'] != null) 'method': data['method'],
      if (data['status_code'] != null) 'status_code': data['status_code'],
      if (url != null && url.hasScheme) 'url': _scrubUrl(url),
    };
  } else {
    breadcrumb.data = null;
  }
  breadcrumb.message = null;
  return breadcrumb;
}

String _scrubUrl(Uri url) => Uri(
  scheme: url.scheme,
  host: url.host,
  port: url.hasPort ? url.port : null,
  pathSegments: [
    for (final segment in url.pathSegments)
      if (_id.hasMatch(segment)) ':id' else segment,
  ],
).toString();

/// A UUID, or any long run of digits.
final _id = RegExp(
  '^([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{12}|[0-9]{6,})$',
);
