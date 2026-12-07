namespace Kitaab.Application.Entitlements.Contracts;

/// <summary>
/// What Identity needs from Entitlements: every new account gets the default plan, in the transaction that
/// creates it (registration and Google sign-up).
/// </summary>
public interface IDefaultPlanAssignment
{
    void AssignDefault(Guid userId, DateTimeOffset at);
}
