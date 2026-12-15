import 'dart:async';

import 'package:clock/clock.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_secret_store.dart';
import 'package:kitaab/core/auth/stored_session.dart';
import 'package:kitaab/core/db/database_key.dart';
import 'package:uuid/uuid.dart';

/// Whether this device is signed in, and why it isn't.
sealed class AuthState {
  const new();
}

/// Before the stored session was read (the first moments after start).
final class AuthLoading extends AuthState {
  const new();
}

final class SignedIn extends AuthState {
  const new(this.userId);

  final String userId;
}

final class SignedOut extends AuthState {
  const new([this.reason]);

  /// Null when nobody signed in on this device yet.
  final SignOutReason? reason;
}

enum SignOutReason {
  /// The user signed out.
  userSignedOut,

  /// The server ended the session: revoked, reused, expired or replaced.
  sessionEnded,

  /// The account was deleted (`auth_account_deactivated`).
  accountDeleted,
}

/// What the session needs from the server.
abstract interface class SessionTransport {
  Future<TokenPair> refresh(RefreshRequest request);
}

/// The signed-in session on this device (2C plan §3, ADR-0012).
///
/// - The device ID is a random UUID kept in secure storage, not in the
///   database: the refresh token is bound to it, so starting fresh must not
///   change it.
/// - The refresh token is kept in secure storage, the access token in memory
///   only. A new pair is saved before it's used, and the old refresh token
///   stays stored until then.
/// - One refresh at a time: every caller waits on the same one.
/// - A lost refresh answer is retried once at once with the same token; the
///   server gives the same successor within 60 s.
/// - A refused refresh (`auth_refresh_reuse_detected`, `auth_refresh_invalid`,
///   `auth_session_revoked`) or an expired one ends the session;
///   `auth_account_deactivated` ends it as deleted. Offline, 5xx and 429 keep
///   it: the user stays signed in offline.
class AuthSession {
  new({required this._store, required this._transport, this._onError});

  /// Secure storage names.
  static const deviceIdKey = 'auth.device_id';
  static const sessionKey = 'auth.session';

  /// The access token is refreshed when it has less than this left.
  static const refreshMargin = Duration(seconds: 60);

  /// Answers that end the session.
  static const _ended = {
    'auth_refresh_reuse_detected',
    'auth_refresh_invalid',
    'auth_session_revoked',
  };
  static const accountDeactivated = 'auth_account_deactivated';

  final AuthSecretStore _store;
  final SessionTransport _transport;
  final void Function(Object error, StackTrace stackTrace)? _onError;
  final _changes = StreamController<AuthState>.broadcast(sync: true);

  Future<void>? _loading;
  String? _deviceId;
  StoredSession? _session;
  String? _accessToken;
  DateTime? _accessTokenExpiresAt;
  AuthState _state = const AuthLoading();
  Future<void>? _refreshing;

  /// Changes whenever the session is replaced or ended, so an answer to an
  /// older one can't end a newer one.
  int _generation = 0;

  /// Changes with every new access token.
  int _accessVersion = 0;

  AuthState get state => _state;

  /// Every change of [state].
  Stream<AuthState> get changes => _changes.stream;

  /// The device ID, after [load].
  String get deviceId =>
      _deviceId ?? (throw StateError('AuthSession.load() has not finished'));

  /// Reads the device ID and the stored session, once. Never throws: a
  /// device ID that can't be kept lives in memory for this run, and a
  /// session that can't be read counts as signed out.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    _deviceId = await _loadDeviceId();
    final stored = await _readSession();
    if (stored == null) {
      _set(const SignedOut());
    } else if (!stored.refreshTokenExpiresAt.isAfter(clock.now())) {
      await _delete(sessionKey);
      _set(const SignedOut(SignOutReason.sessionEnded));
    } else {
      _session = stored;
      _set(SignedIn(stored.userId));
    }
  }

  Future<String> _loadDeviceId() async {
    final stored = await _store.read(deviceIdKey);
    if (stored case SecretPresent(:final value) when _uuid.hasMatch(value)) {
      return value;
    }
    // Never stored, or damaged: a new ID. A session bound to a damaged ID
    // can't be refreshed any more, so it goes too.
    final id = const Uuid().v4();
    if (stored is! SecretAbsent) {
      await _delete(sessionKey);
    }
    try {
      await _store.write(deviceIdKey, id);
    } on SecretStoreFailed catch (error, stackTrace) {
      _report(error, stackTrace);
    }
    return id;
  }

  Future<StoredSession?> _readSession() async {
    switch (await _store.read(sessionKey)) {
      case SecretPresent(:final value):
        final session = StoredSession.tryParse(value);
        if (session == null) {
          await _delete(sessionKey);
        }
        return session;
      case SecretUnreadable():
        await _delete(sessionKey);
        return null;
      case SecretAbsent():
        return null;
    }
  }

  /// Starts the session from a sign-in's answer: saved first, then used.
  Future<void> start(TokenPair pair) async {
    await load();
    _generation++;
    _refreshing = null;
    await _adopt(pair);
    _set(SignedIn(pair.user.id));
  }

  /// The access token to send, refreshed first when it's close to expiry,
  /// with the session generation and access version it belongs to. Null
  /// when signed out. Throws an [ApiProblem] when a needed refresh fails.
  Future<({String token, int generation, int accessVersion})?>
  authorization() async {
    await load();
    if (_session == null) {
      return null;
    }
    if (!_accessIsFresh()) {
      await refresh();
    }
    final token = _accessToken;
    return token == null || _session == null
        ? null
        : (
            token: token,
            generation: _generation,
            accessVersion: _accessVersion,
          );
  }

  /// Refreshes the session, or joins the refresh already running. With
  /// [rejectedVersion] (an access token the server refused), nothing is done
  /// if a newer access token already exists.
  Future<void> refresh({int? rejectedVersion}) async {
    await load();
    if (rejectedVersion != null &&
        rejectedVersion != _accessVersion &&
        _accessToken != null) {
      return;
    }
    if (rejectedVersion != null && rejectedVersion == _accessVersion) {
      // The server refused it before its time (a clock difference, a new
      // signing key): don't use it again.
      _accessToken = null;
    }
    final running = _refreshing;
    if (running != null) {
      await running;
      return;
    }
    final refresh = _refresh();
    _refreshing = refresh;
    try {
      await refresh;
    } finally {
      if (identical(_refreshing, refresh)) {
        _refreshing = null;
      }
    }
  }

  Future<void> _refresh() async {
    final session = _session;
    if (session == null) {
      throw const ApiProblem('auth_token_missing', status: 401);
    }
    final generation = _generation;
    if (!session.refreshTokenExpiresAt.isAfter(clock.now())) {
      await _end(SignOutReason.sessionEnded);
      throw const ApiProblem('auth_refresh_invalid', status: 401);
    }
    final request = RefreshRequest(
      refreshToken: session.refreshToken,
      deviceId: deviceId,
    );
    TokenPair pair;
    try {
      try {
        pair = await _transport.refresh(request);
      } on ApiProblem catch (problem) {
        if (!problem.isNetwork) {
          rethrow;
        }
        // The answer may have been lost on the way back: the same token
        // again gets the same successor (the 60 s grace, ADR-0012).
        pair = await _transport.refresh(request);
      }
    } on ApiProblem catch (problem) {
      if (generation == _generation) {
        if (problem.code == accountDeactivated) {
          await _end(SignOutReason.accountDeleted);
        } else if (_ended.contains(problem.code)) {
          await _end(SignOutReason.sessionEnded);
        }
      }
      rethrow;
    }
    if (generation != _generation) {
      // Signed out, or signed in again, while it ran.
      return;
    }
    await _adopt(pair);
  }

  /// Ends the session a request was sent with, after the server refused it
  /// with [code]. Returns whether it ended.
  Future<bool> endFor(int generation, String code) async {
    if (generation != _generation || _session == null) {
      return false;
    }
    if (code == accountDeactivated) {
      await _end(SignOutReason.accountDeleted);
      return true;
    }
    if (_ended.contains(code)) {
      await _end(SignOutReason.sessionEnded);
      return true;
    }
    return false;
  }

  /// Signs out on this device. The caller tells the server first, if it can
  /// (`POST /v1/auth/logout`); this works offline too, since the refresh
  /// token is deleted and the server's session expires.
  Future<void> signOut([
    SignOutReason reason = SignOutReason.userSignedOut,
  ]) async {
    await load();
    await _end(reason);
  }

  /// Saves [pair] (the session survives a restart), then uses it. A store
  /// that refuses is reported, and the pair is used for this run anyway: the
  /// refresh token it replaced was already rotated on the server.
  Future<void> _adopt(TokenPair pair) async {
    final session = StoredSession(
      userId: pair.user.id,
      refreshToken: pair.refreshToken,
      refreshTokenExpiresAt: pair.refreshTokenExpiresAt,
    );
    try {
      await _store.write(sessionKey, session.encode());
    } on SecretStoreFailed catch (error, stackTrace) {
      _report(error, stackTrace);
    }
    _session = session;
    _accessToken = pair.accessToken;
    _accessTokenExpiresAt = pair.accessTokenExpiresAt;
    _accessVersion++;
  }

  Future<void> _end(SignOutReason reason) async {
    _generation++;
    _session = null;
    _accessToken = null;
    _accessTokenExpiresAt = null;
    _accessVersion++;
    await _delete(sessionKey);
    _set(SignedOut(reason));
  }

  bool _accessIsFresh() {
    final expiresAt = _accessTokenExpiresAt;
    return _accessToken != null &&
        expiresAt != null &&
        expiresAt.isAfter(clock.now().add(refreshMargin));
  }

  Future<void> _delete(String name) async {
    try {
      await _store.delete(name);
    } on SecretStoreFailed catch (error, stackTrace) {
      _report(error, stackTrace);
    }
  }

  void _set(AuthState state) {
    _state = state;
    _changes.add(state);
  }

  void _report(Object error, StackTrace stackTrace) =>
      _onError?.call(error, stackTrace);

  /// The current session generation: compare it before and after an awaited
  /// call to drop an answer that belongs to a session since replaced or ended.
  int get generation => _generation;

  Future<void> dispose() => _changes.close();

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
}
