using Kitaab.Application.Identity;
using Kitaab.Infrastructure.Persistence;
using Kitaab.Infrastructure.Persistence.Identity;
using Microsoft.EntityFrameworkCore;

namespace Kitaab.Infrastructure.Identity;

/// <summary>identity.email_change_requests and identity.email_changes (PLAN §7, ADR-0029).</summary>
internal sealed class EfEmailChangeStore(KitaabDbContext db) : IEmailChangeStore
{
    public async Task<EmailChangeRequest?> FindRequestAsync(Guid userId, CancellationToken cancellationToken)
    {
        var row = await db.EmailChangeRequests.AsNoTracking().FirstOrDefaultAsync(r => r.UserId == userId, cancellationToken).ConfigureAwait(false);
        return row is null ? null : new EmailChangeRequest(row.Id, row.UserId, row.NewEmail, row.NewNormalizedEmail, row.CreatedAt, row.ExpiresAt);
    }

    public async Task ReplaceRequestAsync(EmailChangeRequest request, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(request);

        // The older request goes first (one per account: ux_email_change_requests_user); the caller holds the
        // account's row lock, so two requests for one account can't interleave.
        await DeleteRequestAsync(request.UserId, cancellationToken).ConfigureAwait(false);
        db.EmailChangeRequests.Add(new EmailChangeRequestEntity
        {
            Id = request.Id,
            UserId = request.UserId,
            NewEmail = request.NewEmail,
            NewNormalizedEmail = request.NewNormalizedEmail,
            CreatedAt = request.CreatedAt,
            ExpiresAt = request.ExpiresAt,
        });
    }

    public Task DeleteRequestAsync(Guid userId, CancellationToken cancellationToken) =>
        db.EmailChangeRequests.Where(r => r.UserId == userId).ExecuteDeleteAsync(cancellationToken);

    public void AddChange(EmailChangeRecord change)
    {
        ArgumentNullException.ThrowIfNull(change);
        db.EmailChanges.Add(new EmailChangeEntity
        {
            Id = change.Id,
            UserId = change.UserId,
            OldEmail = change.OldEmail,
            OldNormalizedEmail = change.OldNormalizedEmail,
            RevertStamp = change.RevertStamp,
            ChangedAt = change.ChangedAt,
            ExpiresAt = change.ExpiresAt,
        });
    }

    public async Task<EmailChangeRecord?> FindChangeAsync(Guid changeId, CancellationToken cancellationToken)
    {
        var row = await db.EmailChanges.AsNoTracking().FirstOrDefaultAsync(c => c.Id == changeId, cancellationToken).ConfigureAwait(false);
        return row is null ? null : ToRecord(row);
    }

    public async Task<IReadOnlyList<EmailChangeRecord>> ListChangesAsync(Guid userId, CancellationToken cancellationToken) =>
        [.. (await db.EmailChanges.AsNoTracking().Where(c => c.UserId == userId).ToListAsync(cancellationToken).ConfigureAwait(false)).Select(ToRecord)];

    public Task DeleteChangesAsync(Guid userId, CancellationToken cancellationToken) =>
        db.EmailChanges.Where(c => c.UserId == userId).ExecuteDeleteAsync(cancellationToken);

    private static EmailChangeRecord ToRecord(EmailChangeEntity c) =>
        new(c.Id, c.UserId, c.OldEmail, c.OldNormalizedEmail, c.RevertStamp, c.ChangedAt, c.ExpiresAt);
}
