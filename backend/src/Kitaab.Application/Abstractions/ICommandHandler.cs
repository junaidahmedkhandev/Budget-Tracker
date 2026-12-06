namespace Kitaab.Application.Abstractions;

/// <summary>
/// Handles one command (PLAN §3.3: plain handler classes, registered by convention; no mediator
/// library). Endpoints call handlers and contain no business logic.
/// </summary>
public interface ICommandHandler<in TCommand, TResult>
{
    Task<TResult> HandleAsync(TCommand command, CancellationToken cancellationToken);
}

/// <summary>The result of a command that returns nothing.</summary>
public readonly record struct Done;
