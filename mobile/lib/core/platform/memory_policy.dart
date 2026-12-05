import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// The memory budget for 1–2 GB phones (PLAN §3.4, ADR-0026).
abstract final class MemoryBudget {
  static const int imageCacheBytes = 24 << 20;
  static const int lowRamImageCacheBytes = 12 << 20;

  /// Phones with this much RAM or less get the low-RAM limits.
  static const lowRamThresholdMb = 2048;

  /// The memory scenario's alarm for peak RSS, 265 MiB (checked inside the
  /// app; ADR-0027). A regression alarm on a profile build, not what users
  /// use: it was 241 MiB at 720x1600 when set, plus about 10%.
  static const int scenarioMaxRssBytes = 265 << 20;
}

/// The image cache size for a phone (PLAN §3.4).
int imageCacheBytesFor({
  required bool isLowRamDevice,
  required int totalRamMb,
}) => isLowRamDevice || totalRamMb <= MemoryBudget.lowRamThresholdMb
    ? MemoryBudget.lowRamImageCacheBytes
    : MemoryBudget.imageCacheBytes;

/// Sets the image cache to the normal budget before the first frame; the
/// device check after it may lower it.
void applyDefaultMemoryLimits() {
  PaintingBinding.instance.imageCache.maximumSizeBytes =
      MemoryBudget.imageCacheBytes;
}

/// What the memory limits depend on.
typedef DeviceMemory = ({bool isLowRamDevice, int totalRamMb});

/// Reads [DeviceMemory] on Android (`ActivityManager`, through
/// device_info_plus); null elsewhere.
Future<DeviceMemory?> readDeviceMemory() async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return null;
  }
  final android = await DeviceInfoPlugin().androidInfo;
  return (
    isLowRamDevice: android.isLowRamDevice,
    totalRamMb: android.physicalRamSize,
  );
}

/// Lowers the limits on a low-RAM phone (after the first frame).
Future<void> applyDeviceMemoryLimits({
  Future<DeviceMemory?> Function() read = readDeviceMemory,
}) async {
  final memory = await read();
  if (memory == null) {
    return;
  }
  PaintingBinding.instance.imageCache.maximumSizeBytes = imageCacheBytesFor(
    isLowRamDevice: memory.isLowRamDevice,
    totalRamMb: memory.totalRamMb,
  );
}

/// Frees what can be rebuilt when Android reports memory pressure
/// (`onTrimMemory`): decoded images now; cached report results from Phase 6.
class MemoryPressureObserver with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  }
}
