import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// PLAN §14.1's "lint/grep rule in CI", as a test CI runs with `flutter
/// test`: events are built and sent only in `lib/core/analytics`. Anywhere
/// else in `lib/`, these fail:
/// - a `capture(` call;
/// - the transport (`PostHogTransport`, `AnalyticsTransport`,
///   `AnalyticsBatch`) or PostHog's host;
/// - constructing an event class, so no free-form event can be made.
///
/// The rest of the app reports what happened through `Analytics`' named
/// methods, which take typed values only.
void main() {
  const inside = 'lib/core/analytics/';

  final eventClasses = RegExp(r'final class (\w+) extends AnalyticsEvent')
      .allMatches(File('${inside}analytics_event.dart').readAsStringSync())
      .map((m) => m.group(1)!)
      .toList();

  final forbidden = <String, RegExp>{
    'capture(': RegExp(r'\b_?capture\('),
    'the transport': RegExp(
      r'\b(PostHogTransport|AnalyticsTransport|'
      r'AnalyticsBatch)\b',
    ),
    "PostHog's host": RegExp(r'posthog\.com'),
    'an event class': RegExp('\\b(${eventClasses.join('|')})\\b'),
  };

  List<File> dartFiles() =>
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();

  String path(File file) => file.path.replaceAll(r'\', '/');

  test('the event classes are found (the scan is not empty)', () {
    expect(eventClasses, contains('OnboardingCompletedEvent'));
    expect(eventClasses.length, greaterThanOrEqualTo(6));
  });

  test('every pattern matches inside lib/core/analytics', () {
    final insideText = dartFiles()
        .where((f) => path(f).startsWith(inside))
        .map((f) => f.readAsStringSync())
        .join('\n');
    for (final MapEntry(:key, :value) in forbidden.entries) {
      expect(value.hasMatch(insideText), isTrue, reason: key);
    }
  });

  test('nothing outside lib/core/analytics builds or sends an event', () {
    final found = <String>[];
    for (final file in dartFiles()) {
      final name = path(file);
      if (name.startsWith(inside)) {
        continue;
      }
      final lines = file.readAsLinesSync();
      for (final (index, line) in lines.indexed) {
        for (final MapEntry(:key, :value) in forbidden.entries) {
          if (value.hasMatch(line)) {
            found.add('$name:${index + 1}: $key');
          }
        }
      }
    }
    expect(found, isEmpty);
  });
}
