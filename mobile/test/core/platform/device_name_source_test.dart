import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/auth/device_name.dart';
import 'package:kitaab/core/platform/device_name_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.fluttercommunity.plus/device_info');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'a failing plugin gives empty parts, so the platform name is used',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'failed'),
      );

      final parts = await readDeviceNameParts();

      expect(parts, (userName: null, manufacturer: '', model: ''));
      expect(
        DeviceName.choose(
          userName: parts.userName,
          manufacturer: parts.manufacturer,
          model: parts.model,
          fallback: 'android',
        ),
        'android',
      );
    },
  );

  test('a missing plugin gives empty parts too', () async {
    // No reply at all, as when the plugin isn't registered.
    messenger.setMockMessageHandler(channel.name, (message) async => null);
    addTearDown(() => messenger.setMockMessageHandler(channel.name, null));

    final parts = await readDeviceNameParts();

    expect(parts, (userName: null, manufacturer: '', model: ''));
  });

  test('elsewhere, the platform name only', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    expect(await readDeviceNameParts(), (
      userName: null,
      manufacturer: '',
      model: 'iOS',
    ));
  });
}
