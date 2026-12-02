namespace Kitaab.Domain.SharedKernel.Errors;

/// <summary>Stable error codes for shared-kernel rules (listed in contracts/test-vectors/README.md).</summary>
public static class DomainErrorCodes
{
    public const string MoneyOutOfRange = "money_out_of_range";
    public const string UnknownCurrency = "unknown_currency";
    public const string CurrencyMismatch = "currency_mismatch";
    public const string InvalidRate = "invalid_rate";
    public const string InvalidWeights = "invalid_weights";
    public const string InvalidDate = "invalid_date";
    public const string InvalidOffset = "invalid_offset";
    public const string InvalidStartDay = "invalid_start_day";
    public const string EmptyName = "empty_name";
}
