import 'dart:async';

import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_api.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/auth/device_name.dart';
import 'package:kitaab/core/auth/google_id_tokens.dart';
import 'package:kitaab/core/platform/device_name_source.dart';

/// The re-auth purposes (ADR-0028), as the API names them.
enum ReauthPurpose {
  changePassword('change_password'),
  changeEmail('change_email'),
  linkGoogle('link_google'),
  unlinkGoogle('unlink_google'),
  deleteAccount('delete_account');

  new(this.apiName);

  final String apiName;
}

/// How a sign-in was made, for PLAN §14.3's `sign_in_completed` and
/// `sign_up_completed`.
enum SignInMethod { email, google }

/// Told after every successful sign-in: its [method], and whether it
/// [created] the account (a Google sign-in that made one, or Create
/// account's own sign-in).
typedef SignedInListener = void Function({
  required SignInMethod method,
  required bool created,
});

/// Signing up, in and out on this device (2C plan §2–§3). The screens call
/// this; it keeps no password, and a re-auth token only for the one call
/// it's for.
class AuthService {
  new({
    required this.api,
    required this.session,
    required this.appVersion,
    required this.platform,
    required this.language,
    this.readDeviceName = readDeviceNameParts,
    this.logoutTimeout = const Duration(seconds: 5),
    this.googleSignOutTimeout = const Duration(seconds: 5),
    this.google = const NoGoogleIdTokens(),
    this.onSignedIn,
  });

  final AuthApi api;
  final AuthSession session;

  /// Told to forget the chosen Google account on sign-out.
  final GoogleIdTokens google;
  final String appVersion;
  final String platform;

  /// The UI language, `en` or `ur`: a new account's email language.
  final String Function() language;
  final Future<DeviceNameParts> Function() readDeviceName;

  /// How long sign-out waits for the server before signing out locally.
  final Duration logoutTimeout;

  /// How long sign-out waits for Google to forget the chosen account. It runs
  /// on every sign-out (a Google sign-in from before the app started counts),
  /// and this device is already signed out by then.
  final Duration googleSignOutTimeout;

  /// Told after each successful sign-in, once the session has started.
  final SignedInListener? onSignedIn;

  static const _deviceNameInvalid = 'device_name_invalid';

  /// `POST /v1/auth/register`: always 202, whether or not the address had an
  /// account (no enumeration, PLAN §10.2).
  Future<void> register({required String email, required String password}) =>
      api.register(
        RegisterRequest(email: email, password: password, locale: language()),
      );

  /// `POST /v1/auth/login`, then the session starts on this device.
  /// [afterSignUp] is Create account's own sign-in, counted as a sign-up
  /// (the screen can't tell whether the address already had an account,
  /// PLAN §10.2).
  Future<TokenPair> signIn({
    required String email,
    required String password,
    bool afterSignUp = false,
  }) async {
    final pair = await _withDevice(
      (device) => api.login(
        LoginRequest(email: email, password: password, device: device),
      ),
    );
    onSignedIn?.call(method: SignInMethod.email, created: afterSignUp);
    return pair;
  }

  /// `POST /v1/auth/google` with an ID token from Google: signs in to the
  /// account linked to that Google account, or links or creates one (PLAN
  /// §10.2's rule, decided by the server).
  Future<TokenPair> signInWithGoogle(String idToken) async {
    final pair = await _withDevice(
      (device) => api.signInWithGoogle(
        GoogleSignInRequest(
          idToken: idToken,
          device: device,
          locale: language(),
        ),
      ),
    );
    onSignedIn?.call(method: SignInMethod.google, created: pair.isNewAccount);
    return pair;
  }

  /// A one-call re-auth token for [purpose] (ADR-0028). It's returned, never
  /// kept: the caller sends it once in `X-Reauth-Token`.
  Future<String> reauthWithPassword(
    ReauthPurpose purpose,
    String password,
  ) async {
    final result = await api.reauth(
      ReauthRequest(
        purpose: purpose.apiName,
        password: password,
        googleIdToken: null,
      ),
    );
    return result.reauthToken;
  }

  /// The same with the account's own Google account, for every purpose but
  /// [ReauthPurpose.linkGoogle] (the server's rule). Another Google account
  /// is refused with `auth_invalid_credentials`.
  Future<String> reauthWithGoogle(ReauthPurpose purpose, String idToken) async {
    final result = await api.reauth(
      ReauthRequest(
        purpose: purpose.apiName,
        password: null,
        googleIdToken: idToken,
      ),
    );
    return result.reauthToken;
  }

  /// Tells the server, if it answers within [logoutTimeout], then signs out
  /// here whatever happened: offline, the refresh token is deleted and the
  /// server's session expires on its own. Then Google is told to forget the
  /// account chosen here, waiting at most [googleSignOutTimeout]: a plugin that
  /// is slow or never answers can't hold up signing out.
  Future<void> signOut() async {
    await session.load();
    if (session.state is SignedIn) {
      try {
        await api.logout().timeout(logoutTimeout);
      } on ApiProblem {
        // Signed out locally all the same.
      } on TimeoutException {
        // The same.
      }
    }
    await session.signOut();
    try {
      await google.signOut().timeout(googleSignOutTimeout);
    } on TimeoutException {
      // Signed out here already; Google forgets it later, or never.
    }
  }

  /// Sends the sign-in with this device's details and starts the session.
  /// A name the server still refuses (a code point .NET doesn't know yet) is
  /// replaced by the ASCII-only model, once.
  Future<TokenPair> _withDevice(
    Future<TokenPair> Function(DeviceRequest device) call,
  ) async {
    await session.load();
    final parts = await readDeviceName();
    final name = DeviceName.choose(
      userName: parts.userName,
      manufacturer: parts.manufacturer,
      model: parts.model,
      fallback: platform,
    );
    TokenPair pair;
    try {
      pair = await call(_device(name));
    } on ApiProblem catch (problem) {
      final refused = problem.fieldErrors.values.any(
        (codes) => codes.contains(_deviceNameInvalid),
      );
      if (!refused) {
        rethrow;
      }
      pair = await call(
        _device(DeviceName.asciiOnly(parts.model, fallback: platform)),
      );
    }
    await session.start(pair);
    return pair;
  }

  DeviceRequest _device(String name) => DeviceRequest(
    deviceId: session.deviceId,
    deviceName: name,
    platform: platform,
    appVersion: appVersion,
  );
}
