import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/platform/os_version.dart';

/// PLAN §14.2's `os_major`: only the leading number of Android's version.
void main() {
  test('the leading number of the Android version', () {
    expect(osMajorFrom('13'), 13);
    expect(osMajorFrom('8.1.0'), 8);
    expect(osMajorFrom(' 14 '), 14);
    expect(osMajorFrom('15-beta'), 15);
  });

  test('null when there is no leading number', () {
    expect(osMajorFrom(''), isNull);
    expect(osMajorFrom('Baklava'), isNull);
    expect(osMajorFrom('v13'), isNull);
  });

  test('null off Android', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(await readOsMajor(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
