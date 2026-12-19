import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Android major version, `13` for "13" or `8` for "8.1.0" (PLAN §14.2's
/// `os_major`), or null when it can't be read or isn't Android.
Future<int?> readOsMajor() async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return null;
  }
  try {
    final android = await DeviceInfoPlugin().androidInfo;
    return osMajorFrom(android.version.release);
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

/// The leading number of an Android version string, or null.
int? osMajorFrom(String release) {
  final digits = RegExp(r'^\d+').stringMatch(release.trim());
  return digits == null ? null : int.parse(digits);
}
