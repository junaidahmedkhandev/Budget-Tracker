import 'package:flutter/foundation.dart';

/// Installs the app's last-resort error handlers (PLAN §3.4 Errors). They
/// only log locally, and only in debug builds. When crash reporting runs,
/// Sentry wraps these handlers and sends a scrubbed report first; turning it
/// off restores them. Install before crash reporting starts.
void installErrorHandlers() {
  FlutterError.onError = (details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };
  PlatformDispatcher.instance.onError = (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('Uncaught error: $error\n$stackTrace');
    }
    // Handled: an uncaught async error must not end the app's process.
    return true;
  };
}
