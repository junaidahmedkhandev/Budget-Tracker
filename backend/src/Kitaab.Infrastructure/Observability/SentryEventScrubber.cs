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

        if (sentryEvent.Message?.Formatted is { } formatted)
        {
            sentryEvent.Message.Formatted = SensitiveData.ScrubText(formatted);
        }

        return sentryEvent;
    }
}
