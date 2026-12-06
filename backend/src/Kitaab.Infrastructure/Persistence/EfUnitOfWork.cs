using Kitaab.Application.Abstractions;
using Microsoft.EntityFrameworkCore.Storage;

namespace Kitaab.Infrastructure.Persistence;

/// <summary>
/// Runs after a unit of work commits. The outbox registers one so new messages are dispatched right
/// away, never before their transaction is durable.
/// </summary>
public interface IAfterCommit
{
    void Run();
}

/// <summary>One database transaction per command (PLAN §3.3), over the request's DbContext.</summary>
internal sealed class EfUnitOfWork(KitaabDbContext db, IEnumerable<IAfterCommit> afterCommit) : IUnitOfWork
{
    public async Task<IUnitOfWorkTransaction> BeginAsync(CancellationToken cancellationToken)
    {
        var transaction = await db.Database.BeginTransactionAsync(cancellationToken).ConfigureAwait(false);
        return new Transaction(db, transaction, afterCommit);
    }

    private sealed class Transaction(
        KitaabDbContext db,
        IDbContextTransaction transaction,
        IEnumerable<IAfterCommit> afterCommit) : IUnitOfWorkTransaction
    {
        private bool _committed;

        public async Task CommitAsync(CancellationToken cancellationToken)
        {
            await db.SaveChangesAsync(cancellationToken).ConfigureAwait(false);
            await transaction.CommitAsync(cancellationToken).ConfigureAwait(false);
            _committed = true;
            foreach (var hook in afterCommit)
            {
                hook.Run();
            }
        }

        public async ValueTask DisposeAsync()
        {
            if (!_committed)
            {
                // Rolled back: forget the pending changes so nothing later saves them by accident.
                db.ChangeTracker.Clear();
            }

            await transaction.DisposeAsync().ConfigureAwait(false);
        }
    }
}
