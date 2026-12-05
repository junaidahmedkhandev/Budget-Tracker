using Sentry;

namespace Kitaab.Infrastructure.Observability;

/// <summary>
/// The Sentry options shared by the API and its tests (PLAN §3.3, ADR-0003): no default PII, no
/// breadcrumbs, and every event and breadcrumb scrubbed before it leaves (<see cref="SentryEventScrubber"/>).
/// </summary>
public static class SentrySetup
{
    public static void Configure(SentryOptions options, string dsn, string environment)
    {
        ArgumentNullException.ThrowIfNull(options);
        options.Dsn = dsn;
        options.Environment = environment;
        options.SendDefaultPii = false;
        options.MaxBreadcrumbs = 0;
        options.SetBeforeSend((sentryEvent, _) => SentryEventScrubber.Scrub(sentryEvent));
        options.SetBeforeBreadcrumb((breadcrumb, _) => SentryEventScrubber.ScrubBreadcrumb(breadcrumb));
    }
}
