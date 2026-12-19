import 'dart:async';
import 'dart:convert';

import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'entitlements.g.dart';

/// The free plan, as the server defines it in v1: no feature keys, no
/// quotas (owner, 2B plan Q5). A guest has it on the device, never fetched.
const freePlan = EntitlementsDto(plan: 'free', features: {}, quotas: {});

/// What this user may use (F36; PLAN §19 Phase 2 item 8).
///
/// - A guest has [freePlan]; nothing is fetched.
/// - Signed in, `GET /v1/entitlements` is fetched when the app starts (after
///   the remote config) and after each sign-in. The answer is cached with the
///   account's ID in `account.entitlements`, so it holds offline; another
///   account's cache is ignored.
/// - At sign-out and account deletion the cache is removed.
@Riverpod(keepAlive: true)
class Entitlements extends _$Entitlements {
  /// Whether the database may hold a cache, so a sign-out removes it only
  /// then.
  var _cached = false;

  @override
  EntitlementsDto build() {
    final stored = ref.read(
      initialSettingsProvider,
    )[SettingsKeys.accountEntitlements];
    _cached = stored != null;
    ref.listen(authStatusProvider, _onAuthChange);
    final auth = ref.read(authStatusProvider);
    if (auth is! SignedIn) {
      if (auth is SignedOut && _cached) {
        // Left by a sign-out that didn't finish removing it.
        unawaited(_forget());
      }
      return freePlan;
    }
    unawaited(Future.microtask(_refreshQuietly));
    return _decode(stored, userId: auth.userId) ?? freePlan;
  }

  /// Fetches the entitlements again. Throws the [ApiProblem] of a failed
  /// call; an answer that arrives after a sign-out or for another session is
  /// dropped.
  Future<void> refresh() async {
    final session = ref.read(authSessionProvider);
    await session.load();
    final auth = session.state;
    if (auth is! SignedIn) {
      return;
    }
    final generation = session.generation;
    final fresh = await ref.read(authApiProvider).entitlements();
    if (session.state is! SignedIn || session.generation != generation) {
      return;
    }
    state = fresh;
    _cached = true;
    await ref
        .read(localSettingsStoreProvider)
        .write(
          SettingsKeys.accountEntitlements,
          jsonEncode({'userId': auth.userId, 'entitlements': fresh.toJson()}),
        );
  }

  void _onAuthChange(AuthState? previous, AuthState next) {
    switch (next) {
      case SignedOut():
        state = freePlan;
        if (_cached) {
          _cached = false;
          unawaited(_forget());
        }
      case SignedIn(:final userId):
        if (previous is! SignedIn || previous.userId != userId) {
          state = freePlan;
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
      // Offline or refused: the cached answer (or the free plan) stays, and
      // the next start or sign-in asks again.
    }
  }

  Future<void> _forget() => ref
      .read(localSettingsStoreProvider)
      .remove(SettingsKeys.accountEntitlements);

  static EntitlementsDto? _decode(String? stored, {required String userId}) {
    if (stored == null) {
      return null;
    }
    try {
      final json = jsonDecode(stored) as Map<String, Object?>;
      if (json['userId'] != userId) {
        return null;
      }
      return EntitlementsDto.fromJson(
        json['entitlements']! as Map<String, Object?>,
      );
    } on Object {
      // Damaged or older: fetched again.
      return null;
    }
  }
}
