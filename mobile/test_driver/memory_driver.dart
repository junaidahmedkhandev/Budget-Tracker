import 'dart:async';
import 'dart:math';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/integration_test_driver.dart';

/// `flutter drive` entry point for the memory scenario (PLAN §3.4,
/// ADR-0027). It does what `integration_test.dart` does, and also samples
/// the app's Dart heap through the VM service every 250 ms while the
/// scenario runs: `getIsolateGroupMemoryUsage` for the app's isolate group,
/// which also holds the database isolate. The peaks are added to the report
/// as `dartHeap` (bytes), next to the test's own `reportData`.
///
/// Nothing runs inside the app for this: the sampling happens here, on the
/// host, over the same VM service DevTools uses.
Future<void> main() async {
  final driver = await FlutterDriver.connect();
  final service = driver.serviceClient;
  final groupId = driver.appIsolate.isolateGroupId!;

  var samples = 0;
  var peakUsed = 0;
  var peakCapacity = 0;
  var peakExternal = 0;
  var sampling = false;
  Future<void> sample() async {
    if (sampling) {
      return;
    }
    sampling = true;
    try {
      final usage = await service.getIsolateGroupMemoryUsage(groupId);
      samples++;
      peakUsed = max(peakUsed, usage.heapUsage ?? 0);
      peakCapacity = max(peakCapacity, usage.heapCapacity ?? 0);
      peakExternal = max(peakExternal, usage.externalUsage ?? 0);
    } on Object {
      // The app is starting or closing; the next sample counts.
    } finally {
      sampling = false;
    }
  }

  final timer = Timer.periodic(
    const Duration(milliseconds: 250),
    (_) => unawaited(sample()),
  );

  await integrationDriver(
    writeResponseOnFailure: true,
    responseDataCallback: (data) async {
      timer.cancel();
      await writeResponseData({
        ...?data,
        'dartHeap': {
          'samples': samples,
          'peakUsedBytes': peakUsed,
          'peakCapacityBytes': peakCapacity,
          'peakExternalBytes': peakExternal,
        },
      });
    },
  );
}
