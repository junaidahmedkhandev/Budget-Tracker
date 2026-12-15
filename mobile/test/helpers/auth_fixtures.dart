import 'dart:async';

import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/api/generated/api.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/auth/stored_session.dart';

/// The test clock's "now" for the auth tests.
final authNow = DateTime.utc(2026, 12, 13, 10);

const testUserId = '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b';
const testDeviceId = '6f1c2d3e-4b5a-4c6d-8e7f-9a0b1c2d3e4f';

/// A sign-in answer as the server sends it, with tokens numbered [n].
Map<String, Object?> tokenPairJson({
  int n = 1,
  Duration accessLife = const Duration(minutes: 15),
  Duration refreshLife = const Duration(days: 365),
  DateTime? now,
  String userId = testUserId,
  String email = 'someone@example.com',
}) {
  final at = now ?? authNow;
  return {
    'accessToken': 'access-token-$n',
    'accessTokenExpiresAt': at.add(accessLife).toIso8601String(),
    'refreshToken': 'refresh-token-$n',
    'refreshTokenExpiresAt': at.add(refreshLife).toIso8601String(),
    'user': {'id': userId, 'email': email, 'emailVerified': false},
  };
}

TokenPair tokenPair({
  int n = 1,
  Duration accessLife = const Duration(minutes: 15),
  Duration refreshLife = const Duration(days: 365),
  DateTime? now,
}) => TokenPair.fromJson(
  tokenPairJson(
    n: n,
    accessLife: accessLife,
    refreshLife: refreshLife,
    now: now,
  ),
);

/// A stored session whose refresh token is `refresh-token-[n]`.
String storedSession({int n = 1, Duration life = const Duration(days: 365)}) =>
    StoredSession(
      userId: testUserId,
      refreshToken: 'refresh-token-$n',
      refreshTokenExpiresAt: authNow.add(life),
    ).encode();

/// A refresh endpoint that answers from a queue of results: a [TokenPair]
/// or an [ApiProblem] to throw. It records every request.
class FakeTransport implements SessionTransport {
  final answers = <Object>[];
  final requests = <RefreshRequest>[];

  /// When set, each refresh waits for it (to hold refreshes in flight).
  Completer<void>? gate;

  /// Called at the start of each refresh, before it answers.
  void Function()? onRefresh;

  @override
  Future<TokenPair> refresh(RefreshRequest request) async {
    requests.add(request);
    onRefresh?.call();
    await gate?.future;
    if (answers.isEmpty) {
      throw StateError('No refresh answer queued');
    }
    final answer = answers.removeAt(0);
    if (answer is ApiProblem) {
      throw answer;
    }
    return answer as TokenPair;
  }
}

/// A sign-in request with a test device.
LoginRequest loginRequest({
  String email = 'someone@example.com',
  String password = 'correct horse battery',
}) => LoginRequest(
  email: email,
  password: password,
  device: const DeviceRequest(
    deviceId: testDeviceId,
    deviceName: 'Redmi Note 11',
    platform: 'android',
    appVersion: '1.4.0',
  ),
);
