namespace Kitaab.Domain.SharedKernel.Errors;

/// <summary>
/// A broken domain rule. <see cref="Code"/> is stable and machine-readable; the shared test vectors and
/// the API's ProblemDetails use the same codes.
/// </summary>
public sealed class DomainRuleException(string code, string message) : Exception(message)
{
    public string Code { get; } = code;
}
