namespace Kitaab.Application.Abstractions;

/// <summary>
/// One database transaction per command. Every change a handler makes through the stores, including
/// outbox and audit rows, is saved together by <see cref="IUnitOfWorkTransaction.CommitAsync"/>, or not
/// at all. Row locks taken by a store (<c>FOR UPDATE</c>) are held until then.
/// </summary>
public interface IUnitOfWork
{
    Task<IUnitOfWorkTransaction> BeginAsync(CancellationToken cancellationToken);
}

public interface IUnitOfWorkTransaction : IAsyncDisposable
{
    /// <summary>
    /// Saves every pending change and commits. Work that must follow the commit (dispatching new
    /// outbox messages) runs after it, never before.
    /// </summary>
    Task CommitAsync(CancellationToken cancellationToken);
}
