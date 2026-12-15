import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the device name is made from (2C plan §2.2): the name the user gave
/// the phone, where the platform has one, and its maker and model.
typedef DeviceNameParts = ({
  String? userName,
  String manufacturer,
  String model,
});

/// Reads [DeviceNameParts]. On Android, `userName` is Settings.Global
/// DEVICE_NAME through device_info_plus 13.3.0 (empty when unset, which is
/// read as none). Elsewhere, only the platform's name. When the plugin
/// fails, every part is empty, so the name falls back to the platform's
/// (a sign-in never fails for the name alone).
Future<DeviceNameParts> readDeviceNameParts() async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return (
      userName: null,
      manufacturer: '',
      model: defaultTargetPlatform.name,
    );
  }
  final AndroidDeviceInfo android;
  try {
    android = await DeviceInfoPlugin().androidInfo;
  } on PlatformException {
    return (userName: null, manufacturer: '', model: '');
  } on MissingPluginException {
    return (userName: null, manufacturer: '', model: '');
  }
  return (
    userName: android.name.isEmpty ? null : android.name,
    manufacturer: android.manufacturer,
    model: android.model,
  );
}
