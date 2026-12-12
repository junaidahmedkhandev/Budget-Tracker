namespace Kitaab.Application.Identity.Contracts;

/// <summary>
/// One module's part of purging a deleted account (F37, the 2B2 plan). Later phases (books, attachments,
/// exports) implement it to delete what they hold for the user. It runs inside the purge's transaction for that
/// account, after the identity rows are cleaned and before the user row goes; an exception rolls back only this
/// account, which is tried again on the next run. It must take no lock on an address (IAddressLocks): the purge
/// already holds the account's row lock.
/// </summary>
public interface IAccountPurgeStep
{
    Task PurgeAsync(Guid userId, CancellationToken cancellationToken);
}
