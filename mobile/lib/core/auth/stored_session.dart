import 'dart:convert';

import 'package:meta/meta.dart';

/// What survives an app restart of a signed-in session (2C plan §3): the
/// refresh token and when things expire. The access token is kept in memory
/// only. [toString] never prints a token.
@immutable
final class StoredSession {
  const new({
    required this.userId,
    required this.refreshToken,
    required this.refreshTokenExpiresAt,
  });

  /// Reads the stored form, or null if it's damaged.
  static StoredSession? tryParse(String stored) {
    try {
      final json = jsonDecode(stored);
      if (json is! Map<String, Object?>) {
        return null;
      }
      final userId = json['userId'];
      final refreshToken = json['refreshToken'];
      final expiresAt = DateTime.tryParse('${json['refreshTokenExpiresAt']}');
      if (userId is! String ||
          userId.isEmpty ||
          refreshToken is! String ||
          refreshToken.isEmpty ||
          expiresAt == null) {
        return null;
      }
      return StoredSession(
        userId: userId,
        refreshToken: refreshToken,
        refreshTokenExpiresAt: expiresAt.toUtc(),
      );
    } on FormatException {
      return null;
    }
  }

  final String userId;
  final String refreshToken;
  final DateTime refreshTokenExpiresAt;

  String encode() => jsonEncode({
    'userId': userId,
    'refreshToken': refreshToken,
    'refreshTokenExpiresAt': refreshTokenExpiresAt.toUtc().toIso8601String(),
  });

  @override
  String toString() => 'StoredSession(…)';
}
