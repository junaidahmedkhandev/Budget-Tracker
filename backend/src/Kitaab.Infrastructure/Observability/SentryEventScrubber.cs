using Sentry;

namespace Kitaab.Infrastructure.Observability;

/// <summary>
/// Sentry's BeforeSend hook (PLAN §3.3, ADR-0003). SendDefaultPii is already off; this removes anything
/// left that could identify a user or carry financial data. Only the method and path of a request stay.
/// </summary>
public static class SentryEventScrubber
{
    public static SentryEvent Scrub(SentryEvent sentryEvent)
    {
        ArgumentNullException.ThrowIfNull(sentryEvent);

        var user = sentryEvent.User;
        user.Id = null;
        user.Username = null;
        user.Email = null;
        user.IpAddress = null;
        user.Other.Clear();

        var request = sentryEvent.Request;
        request.Data = null;
        request.Cookies = null;
        request.QueryString = null;
        request.Headers.Clear();
        request.Env.Clear();
        if (request.Url is { } url)
        {
            var query = url.IndexOfAny(['?', '#']);
            request.Url = query < 0 ? url : url[..query];
        }

        foreach (var key in sentryEvent.Extra.Keys.Where(SensitiveData.IsDeniedName).ToArray())
        {
            sentryEvent.SetExtra(key, SensitiveData.Redacted);
        }

        foreach (var key in sentryEvent.Tags.Keys.Where(SensitiveData.IsDeniedName).ToArray())
        {
            sentryEvent.UnsetTag(key);
        }

        if (sentryEvent.Message is { } message)
        {
            message.Params = null;
            if (message.Formatted is { } formatted)
            {
                message.Formatted = SensitiveData.ScrubText(formatted);
            }
        }

        // Exception messages, the mechanism's description and the exception's Data never leave; the type
        // and the stack trace stay (Phase 1 review, item 3).
        foreach (var exception in sentryEvent.SentryExceptions ?? [])
        {
            exception.Value = null;
            if (exception.Mechanism is { } mechanism)
            {
                mechanism.Description = null;
                mechanism.Data.Clear();
            }
        }

        return sentryEvent;
    }

    /// <summary>
    /// Keeps a breadcrumb's type, category and level; drops its message and data. The copy is made as the
    /// breadcrumb is recorded, so its time is the same to within the call.
    /// </summary>
    public static Breadcrumb ScrubBreadcrumb(Breadcrumb breadcrumb)
    {
        ArgumentNullException.ThrowIfNull(breadcrumb);
        return new Breadcrumb(string.Empty, breadcrumb.Type ?? string.Empty, null, breadcrumb.Category, breadcrumb.Level);
    }
}
