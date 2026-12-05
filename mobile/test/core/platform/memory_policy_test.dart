import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/platform/memory_policy.dart';
import 'package:material_ui/material_ui.dart';

/// A 1×1 transparent PNG.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(applyDefaultMemoryLimits);

  test('low-RAM phones and phones with 2 GB or less get 12 MB of images', () {
    const mb = 1 << 20;
    expect(imageCacheBytesFor(isLowRamDevice: true, totalRamMb: 4096), 12 * mb);
    expect(
      imageCacheBytesFor(isLowRamDevice: false, totalRamMb: 1024),
      12 * mb,
    );
    expect(
      imageCacheBytesFor(isLowRamDevice: false, totalRamMb: 2048),
      12 * mb,
    );
    expect(
      imageCacheBytesFor(isLowRamDevice: false, totalRamMb: 3072),
      24 * mb,
    );
  });

  test('the device check lowers the image cache on a 1 GB phone', () async {
    applyDefaultMemoryLimits();
    expect(PaintingBinding.instance.imageCache.maximumSizeBytes, 24 << 20);

    await applyDeviceMemoryLimits(
      read: () async => (isLowRamDevice: true, totalRamMb: 1024),
    );

    expect(PaintingBinding.instance.imageCache.maximumSizeBytes, 12 << 20);
  });

  test('without device information the default stays', () async {
    applyDefaultMemoryLimits();

    await applyDeviceMemoryLimits(read: () async => null);

    expect(PaintingBinding.instance.imageCache.maximumSizeBytes, 24 << 20);
  });

  testWidgets('memory pressure empties the image cache', (tester) async {
    await tester.pumpWidget(Image.memory(_png));
    await tester.runAsync(
      () =>
          precacheImage(MemoryImage(_png), tester.element(find.byType(Image))),
    );
    await tester.pump();
    final cache = PaintingBinding.instance.imageCache;
    expect(cache.currentSize + cache.liveImageCount, greaterThan(0));

    MemoryPressureObserver().didHaveMemoryPressure();

    expect(cache.currentSize, 0);
    expect(cache.liveImageCount, 0);
  });
}
