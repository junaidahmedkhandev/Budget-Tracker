import 'package:kitaab/core/errors/domain_rule_exception.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// The password length rule as the app shows it live (PLAN §10.2, 2A review
/// item 2; `contracts/test-vectors/auth/password_policy.json` without the
/// common-list cases, which only the server checks). The text is
/// NFKC-normalized only to count it, in code points; nothing is trimmed, and
/// the raw text is what the app sends (the server normalizes it again).
abstract final class PasswordRule {
  static const minLength = 10;
  static const maxLength = 128;

  /// More raw UTF-16 units than this can't normalize to [maxLength] code
  /// points, so it's refused before normalizing, as the server does.
  static const int maxRawLength = 4 * maxLength;

  static const tooShort = 'password_too_short';
  static const tooLong = 'password_too_long';
  static const invalid = 'password_invalid';

  /// The normalized length of [password] in code points, or a
  /// [DomainRuleException] with [tooShort], [tooLong] or [invalid].
  static int check(String password) {
    if (password.length > maxRawLength) {
      throw const DomainRuleException(tooLong, 'The password is too long.');
    }
    if (password.runes.any((rune) => rune >= 0xD800 && rune <= 0xDFFF)) {
      // A lone surrogate isn't valid Unicode, so it can't be normalized.
      throw const DomainRuleException(invalid, 'The password is not text.');
    }
    final length = unorm.nfkc(password).runes.length;
    if (length < minLength) {
      throw const DomainRuleException(tooShort, 'The password is too short.');
    }
    if (length > maxLength) {
      throw const DomainRuleException(tooLong, 'The password is too long.');
    }
    return length;
  }

  /// The length the rule counts, for the live hint while typing: NFKC code
  /// points, or the raw code points of a text that can't be normalized
  /// (which [check] refuses anyway).
  static int count(String password) {
    if (password.length > maxRawLength ||
        password.runes.any((rune) => rune >= 0xD800 && rune <= 0xDFFF)) {
      return password.runes.length;
    }
    return unorm.nfkc(password).runes.length;
  }

  /// The rule's code for [password], or null when it's acceptable.
  static String? problem(String password) {
    try {
      check(password);
      return null;
    } on DomainRuleException catch (error) {
      return error.code;
    }
  }
}
