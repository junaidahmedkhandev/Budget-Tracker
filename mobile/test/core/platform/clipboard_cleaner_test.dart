import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/platform/clipboard_cleaner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> platformCalls;
  late List<MethodCall> appCalls;

  void mockClipboard() =>
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        platformCalls.add(call);
        return null;
      });

  setUp(() {
    platformCalls = [];
    appCalls = [];
    mockClipboard();
  });

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(SystemChannels.platform, null)
      ..setMockMethodCallHandler(kitaabPlatformChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('on Android, asks the app channel to clear the clip', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(kitaabPlatformChannel, (call) async {
      appCalls.add(call);
      return null;
    });

    await const ClipboardCleaner().clear();

    expect(appCalls.map((c) => c.method), ['clearClipboard']);
    expect(platformCalls, isEmpty);
  });

  test('falls back to an empty clip when the channel fails', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(kitaabPlatformChannel, (call) async {
      appCalls.add(call);
      throw PlatformException(code: 'failed');
    });

    await const ClipboardCleaner().clear();

    expect(appCalls, hasLength(1));
    expect(platformCalls.single.method, 'Clipboard.setData');
    expect(platformCalls.single.arguments, {'text': ''});
  });

  test('falls back when the channel is missing', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await const ClipboardCleaner().clear();

    expect(platformCalls.single.method, 'Clipboard.setData');
  });

  test('elsewhere, writes an empty clip', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messenger.setMockMethodCallHandler(kitaabPlatformChannel, (call) async {
      appCalls.add(call);
      return null;
    });

    await const ClipboardCleaner().clear();

    expect(appCalls, isEmpty);
    expect(platformCalls.single.arguments, {'text': ''});
  });

  test('never throws, even when the clipboard refuses', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      throw PlatformException(code: 'refused');
    });

    await expectLater(const ClipboardCleaner().clear(), completes);
  });
}
