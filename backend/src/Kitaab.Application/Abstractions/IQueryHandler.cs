namespace Kitaab.Application.Abstractions;

/// <summary>
/// Handles one query (PLAN §3.3: plain handler classes, registered by convention; no mediator library).
/// Endpoints call handlers and contain no business logic.
/// </summary>
public interface IQueryHandler<in TQuery, TResult>
{
    Task<TResult> HandleAsync(TQuery query, CancellationToken cancellationToken);
}
