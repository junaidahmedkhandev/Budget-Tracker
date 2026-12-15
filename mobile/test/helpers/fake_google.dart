import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/google_id_tokens.dart';

/// Google's chooser in widget tests: no plugin, no real token.
final class FakeGoogleIdTokens implements GoogleIdTokens {
  new({this.available = true});

  @override
  final bool available;

  /// The ID token the next [pick] returns; null as if the chooser was closed.
  String? next = googleIdToken;

  /// Thrown by the next [pick] instead, when set.
  ApiProblem? failure;

  int picks = 0;
  int signOuts = 0;

  static const googleIdToken = 'google-id-token-secret';

  @override
  Future<String?> pick() async {
    picks++;
    if (failure case final problem?) {
      throw problem;
    }
    return next;
  }

  @override
  Future<void> signOut() async => signOuts++;
}
