import 'dart:async';
import 'dart:convert';

import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'account_profile.g.dart';

/// The signed-in account (`GET /v1/me`), or null when signed out or not
/// loaded yet (2C plan §2, §3).
///
/// - The answer is cached in the encrypted database, so Settings › Account
///   works offline; the cache is removed at sign-out, and ignored when it's
///   another account's.
/// - It's fetched again when the app starts signed in, when a session
///   starts, and when a screen asks.
/// - A language change while signed in is sent with `PATCH /v1/me`, so the
///   account's emails follow it; offline, it's kept and sent with the next
///   refresh.
@Riverpod(keepAlive: true)
class AccountProfile extends _$AccountProfile {
  String? _pendingLocale;

  /// Whether the database may hold a cached answer, so a sign-out clears it
  /// only then (a signed-out start writes nothing).
  var _cached = false;

  @override
  MeDto? build() {
    final settings = ref.read(initialSettingsProvider);
    _pendingLocale = settings[SettingsKeys.accountLocalePending];
    _cached = settings.containsKey(SettingsKeys.accountProfile);
    ref
      ..listen(authStatusProvider, _onAuthChange)
      ..listen(appLocaleProvider, (previous, next) {
        if (previous != null && previous != next) {
          unawaited(_sendLocale(next.languageCode));
        }
      });
    final cached = _decode(settings[SettingsKeys.accountProfile]);
    final auth = ref.read(authStatusProvider);
    if (auth is SignedIn) {
      // Signed in from the start: the cache may be missing or old.
      unawaited(Future.microtask(_refreshQuietly));
    }
    if (auth is SignedOut ||
        (auth is SignedIn && cached != null && cached.id != auth.userId)) {
      return null;
    }
    return cached;
  }

  /// Fetches the account again. Throws the [ApiProblem] of a failed call; an
  /// answer that arrives after a sign-out is dropped.
  Future<void> refresh() async {
    final session = ref.read(authSessionProvider);
    await session.load();
    if (session.state is! SignedIn) {
      return;
    }
    final generation = session.generation;
    final me = await ref.read(authApiProvider).me();
    if (session.state is! SignedIn || session.generation != generation) {
      return;
    }
    state = me;
    _cached = true;
    await _store.write(SettingsKeys.accountProfile, jsonEncode(me.toJson()));
    final pending = _pendingLocale;
    if (pending != null && pending != me.locale) {
      await _sendLocale(pending);
    } else if (pending != null) {
      await _clearPendingLocale();
    }
  }

  void _onAuthChange(AuthState? previous, AuthState next) {
    switch (next) {
      case SignedOut():
        final stored = state != null || _pendingLocale != null || _cached;
        if (state != null) {
          state = null;
        }
        _pendingLocale = null;
        _cached = false;
        if (stored) {
          unawaited(_forget());
        }
      case SignedIn(:final userId):
        if (state != null && state!.id != userId) {
          state = null;
        }
        if (previous is! SignedIn || previous.userId != userId) {
          unawaited(_refreshQuietly());
        }
      case AuthLoading():
        break;
    }
  }

  Future<void> _refreshQuietly() async {
    try {
      await refresh();
    } on ApiProblem {
      // Offline or refused: the cached answer stays, and a screen asks again.
    }
  }

  Future<void> _sendLocale(String locale) async {
    if (ref.read(authSessionProvider).state is! SignedIn) {
      return;
    }
    try {
      await ref.read(authApiProvider).updateMe(UpdateMeRequest(locale: locale));
      await _clearPendingLocale();
    } on ApiProblem {
      _pendingLocale = locale;
      await _store.write(SettingsKeys.accountLocalePending, locale);
    }
  }

  Future<void> _clearPendingLocale() async {
    _pendingLocale = null;
    await _store.remove(SettingsKeys.accountLocalePending);
  }

  Future<void> _forget() async {
    await _store.remove(SettingsKeys.accountProfile);
    await _store.remove(SettingsKeys.accountLocalePending);
  }

  LocalSettingsStore get _store => ref.read(localSettingsStoreProvider);

  static MeDto? _decode(String? json) {
    if (json == null) {
      return null;
    }
    try {
      return MeDto.fromJson(jsonDecode(json) as Map<String, Object?>);
    } on Object {
      // A damaged or older cache: fetched again when signed in.
      return null;
    }
  }
}
