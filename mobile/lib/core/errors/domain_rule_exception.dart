/// Stable error codes for the shared-kernel rules. They match the C# codes and
/// the codes listed in contracts/test-vectors/README.md.
abstract final class DomainErrorCodes {
  static const moneyOutOfRange = 'money_out_of_range';
  static const unknownCurrency = 'unknown_currency';
  static const currencyMismatch = 'currency_mismatch';
  static const invalidRate = 'invalid_rate';
  static const invalidWeights = 'invalid_weights';
  static const invalidDate = 'invalid_date';
  static const invalidOffset = 'invalid_offset';
  static const invalidStartDay = 'invalid_start_day';
  static const emptyName = 'empty_name';
}

/// An error with a stable, machine-readable [code] and no personal data in it.
/// Crash reports keep the code and drop every message (`scrubEvent`).
abstract interface class ErrorWithCode {
  String get code;
}

/// A broken domain rule, identified by a stable [code] from
/// [DomainErrorCodes]. The [message] is for developers and logs only; the UI
/// maps [code] to a localized text.
final class DomainRuleException implements Exception, ErrorWithCode {
  const new(this.code, this.message);

  @override
  final String code;
  final String message;

  @override
  String toString() => 'DomainRuleException($code): $message';
}
