namespace Kitaab.Domain.SharedKernel.Errors;

/// <summary>
/// A broken domain rule. <see cref="Code"/> is stable and machine-readable; the shared test vectors and
/// the API's ProblemDetails use the same codes. The message is for developers only: it never reaches a
/// client, a log or a crash report.
/// </summary>
public sealed class DomainRuleException(string code, string message) : Exception(message)
{
    public string Code { get; } = code;

    /// <summary>The request field the rule is about (camelCase, as in the API), when there is one.</summary>
    public string? Field { get; init; }
}
