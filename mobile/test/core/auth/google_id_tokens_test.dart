import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kitaab/core/api/api_problem.dart';
import 'package:kitaab/core/auth/google_id_tokens.dart';

/// The plugin as `PluginGoogleIdTokens` uses it: `initialize` once, then
/// `authenticate`, and `signOut`.
final class _FakePlugin extends Fake implements GoogleSignIn {
  final List<String?> initializedWith = [];
  int signOuts = 0;
  Exception? initializeError;
  Exception? signOutError;

  /// The next `authenticate`'s ID token, unless [nextError] is set.
  String? next = 'id-token-1';
  Exception? nextError;

  @override
  Future<void> initialize({
    String? clientId,
    String? serverClientId,
    String? nonce,
    String? hostedDomain,
  }) async {
    initializedWith.add(serverClientId);
    if (initializeError case final error?) {
      initializeError = null;
      throw error;
    }
  }

  @override
  Future<GoogleSignInAccount> authenticate({
    List<String> scopeHint = const [],
  }) async {
    if (nextError case final error?) {
      throw error;
    }
    return _FakeAccount(next);
  }

  @override
  Future<void> signOut() async {
    signOuts++;
    if (signOutError case final error?) {
      throw error;
    }
  }
}

final class _FakeAccount extends Fake implements GoogleSignInAccount {
  new(this._idToken);

  final String? _idToken;

  @override
  GoogleSignInAuthentication get authentication =>
      GoogleSignInAuthentication(idToken: _idToken);
}

void main() {
  const webClientId = '123-abc.apps.googleusercontent.com';
  late _FakePlugin plugin;
  late PluginGoogleIdTokens tokens;

  setUp(() {
    plugin = _FakePlugin();
    tokens = PluginGoogleIdTokens(webClientId, plugin: plugin);
  });

  Matcher problem(String code) =>
      isA<ApiProblem>().having((p) => p.code, 'code', code);

  test('initializes the plugin once, with the web client ID', () async {
    expect(tokens.available, isTrue);
    expect(await tokens.pick(), 'id-token-1');
    plugin.next = 'id-token-2';
    expect(await tokens.pick(), 'id-token-2');

    expect(plugin.initializedWith, [webClientId]);
  });

  test('closing the chooser is null, not a failure', () async {
    plugin.nextError = const GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
    );

    expect(await tokens.pick(), isNull);
  });

  for (final code in [
    GoogleSignInExceptionCode.clientConfigurationError,
    GoogleSignInExceptionCode.providerConfigurationError,
    GoogleSignInExceptionCode.uiUnavailable,
  ]) {
    test('${code.name} means Google sign-in is unavailable', () async {
      plugin.nextError = GoogleSignInException(code: code);

      await expectLater(
        tokens.pick(),
        throwsA(problem(ApiProblem.googleUnavailable)),
      );
    });
  }

  for (final code in [
    GoogleSignInExceptionCode.unknownError,
    GoogleSignInExceptionCode.interrupted,
    GoogleSignInExceptionCode.userMismatch,
  ]) {
    test('${code.name} is a failed Google sign-in', () async {
      plugin.nextError = GoogleSignInException(code: code);

      await expectLater(
        tokens.pick(),
        throwsA(problem(ApiProblem.googleFailed)),
      );
    });
  }

  test('a platform error is a failed Google sign-in', () async {
    plugin.nextError = PlatformException(code: 'sign_in_failed');

    await expectLater(tokens.pick(), throwsA(problem(ApiProblem.googleFailed)));
  });

  for (final token in [null, '']) {
    test('an account without an ID token ("$token") is a failure', () async {
      plugin.next = token;

      await expectLater(
        tokens.pick(),
        throwsA(problem(ApiProblem.googleFailed)),
      );
    });
  }

  test("the failure keeps only its code, never the plugin's description", () {
    plugin.nextError = const GoogleSignInException(
      code: GoogleSignInExceptionCode.unknownError,
      description: 'No credential available: someone@gmail.com',
      details: 'someone@gmail.com',
    );

    expect(
      tokens.pick,
      throwsA(
        isA<ApiProblem>().having(
          (p) => p.toString(),
          'toString',
          'ApiProblem(google_failed)',
        ),
      ),
    );
  });

  test('a failed initialize is tried again on the next pick', () async {
    plugin.initializeError = PlatformException(code: 'init');

    await expectLater(tokens.pick(), throwsA(problem(ApiProblem.googleFailed)));
    expect(await tokens.pick(), 'id-token-1');
    expect(plugin.initializedWith, [webClientId, webClientId]);
  });

  // Changed on purpose (owner, push 5 review): sign-out used to skip a
  // plugin this run hadn't set up, so a Google sign-in from before the app
  // started was never forgotten.
  test('sign-out sets the plugin up once if this run has not, then tells '
      'it, and never throws', () async {
    await tokens.signOut();
    expect(plugin.initializedWith, [webClientId]);
    expect(plugin.signOuts, 1);

    plugin.signOutError = PlatformException(code: 'sign_out');
    await tokens.signOut();
    expect(plugin.signOuts, 2);
    expect(plugin.initializedWith, [webClientId]);
  });

  test('a pick after sign-out does not set the plugin up again', () async {
    await tokens.signOut();
    expect(await tokens.pick(), 'id-token-1');

    expect(plugin.initializedWith, [webClientId]);
  });

  test('a set-up that fails during sign-out does not throw, and the next '
      'pick tries it again', () async {
    plugin.initializeError = Exception('initialize');
    await tokens.signOut();
    expect(plugin.signOuts, 0);

    expect(await tokens.pick(), 'id-token-1');
    expect(plugin.initializedWith, [webClientId, webClientId]);
  });

  test('a build without a client ID has no Google sign-in', () async {
    const none = NoGoogleIdTokens();

    expect(none.available, isFalse);
    await expectLater(
      none.pick(),
      throwsA(problem(ApiProblem.googleUnavailable)),
    );
    await none.signOut();
  });
}
