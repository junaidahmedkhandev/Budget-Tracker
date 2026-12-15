import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kitaab/core/api/api_problem.dart';

/// Google ID tokens on this device (2C plan §2, push 5): Sign in with Google
/// through Credential Manager on Android (`google_sign_in`).
///
/// A token goes back to the one call that sends it, and is never kept,
/// logged or turned into text: the plugin's `GoogleSignInAuthentication`
/// prints the token itself in `toString()`, so it's never formatted.
abstract interface class GoogleIdTokens {
  /// False when this build has no Google client ID: the Google buttons are
  /// hidden.
  bool get available;

  /// Asks the user to choose a Google account and returns its ID token, or
  /// null when the user closed the chooser. Any other failure throws an
  /// [ApiProblem] with an app-only code: [ApiProblem.googleUnavailable] or
  /// [ApiProblem.googleFailed].
  Future<String?> pick();

  /// Forgets the account chosen on this device, so the next [pick] asks
  /// again. Best effort: it never throws.
  Future<void> signOut();
}

/// A build without a Google client ID (staging and prod until Phase 4).
final class NoGoogleIdTokens implements GoogleIdTokens {
  const new();

  @override
  bool get available => false;

  @override
  Future<String?> pick() async =>
      throw const ApiProblem(ApiProblem.googleUnavailable);

  @override
  Future<void> signOut() async {}
}

/// The plugin, set up once with our web client ID ([serverClientId]: the
/// token's `aud`, PLAN §10.2) on first use.
final class PluginGoogleIdTokens implements GoogleIdTokens {
  new(this.serverClientId, {GoogleSignIn? plugin})
    : _plugin = plugin ?? GoogleSignIn.instance;

  final String serverClientId;
  final GoogleSignIn _plugin;
  Future<void>? _initialized;

  @override
  bool get available => true;

  @override
  Future<String?> pick() async {
    try {
      await _initialize();
      final account = await _plugin.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const ApiProblem(ApiProblem.googleFailed);
      }
      return idToken;
    } on GoogleSignInException catch (error) {
      _hint(error.code.name);
      return switch (error.code) {
        GoogleSignInExceptionCode.canceled => null,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError ||
        GoogleSignInExceptionCode.uiUnavailable => throw const ApiProblem(
          ApiProblem.googleUnavailable,
        ),
        _ => throw const ApiProblem(ApiProblem.googleFailed),
      };
    } on PlatformException catch (error) {
      _hint(error.code);
      throw const ApiProblem(ApiProblem.googleFailed);
    }
  }

  /// Sets the plugin up first if this run hasn't yet: a Google sign-in made
  /// before the app last started must be forgotten too (owner, push 5
  /// review). `AuthService.signOut` limits how long it waits for this.
  @override
  Future<void> signOut() async {
    try {
      await _initialize();
      await _plugin.signOut();
    } on Object {
      // Nothing to forget, or the plugin can't: the next pick still asks.
    }
  }

  /// `initialize` must run exactly once and finish before any other call
  /// (the plugin's rule). A failed one is tried again on the next call.
  Future<void> _initialize() => _initialized ??= () async {
    try {
      await _plugin.initialize(serverClientId: serverClientId);
    } on Object {
      _initialized = null;
      rethrow;
    }
  }();

  /// Credential Manager reports a wrong package or SHA-1 as "canceled" too
  /// (2C plan, R3): debug builds print the failure's code, never its
  /// description (it can name the account).
  static void _hint(String code) {
    if (kDebugMode) {
      debugPrint('Google sign-in ended: $code');
    }
  }
}
