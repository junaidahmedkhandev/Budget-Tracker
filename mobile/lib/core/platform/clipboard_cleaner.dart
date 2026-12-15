import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'clipboard_cleaner.g.dart';

/// The app's own platform channel (`MainActivity.kt`).
const kitaabPlatformChannel = MethodChannel('kitaab/platform');

/// Empties the clipboard after a pasted email link was used (2C plan §2.1,
/// owner's addition b): the link's token mustn't stay there for other apps.
class ClipboardCleaner {
  const new();

  /// On Android, `ClipboardManager.clearPrimaryClip()` (API 28+), or an
  /// empty clip below that. Elsewhere, or if the channel fails, the clip is
  /// replaced with empty text. Never throws: clearing is best effort.
  Future<void> clear() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await kitaabPlatformChannel.invokeMethod<void>('clearClipboard');
        return;
      } on PlatformException {
        // Falls back below.
      } on MissingPluginException {
        // The same.
      }
    }
    try {
      await Clipboard.setData(const ClipboardData(text: ''));
    } on PlatformException {
      // Nothing more can be done.
    }
  }
}

@Riverpod(keepAlive: true)
ClipboardCleaner clipboardCleaner(Ref ref) => const ClipboardCleaner();
