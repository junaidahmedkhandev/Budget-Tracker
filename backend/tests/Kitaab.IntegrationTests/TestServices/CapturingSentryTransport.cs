using System.Text;
using Sentry.Extensibility;
using Sentry.Protocol.Envelopes;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>Sentry's transport for tests: keeps every envelope that carries an event, as JSON, and sends nothing.</summary>
internal sealed class CapturingSentryTransport : ITransport
{
    private readonly List<string> _envelopes = [];

    public IReadOnlyList<string> Envelopes
    {
        get
        {
            lock (_envelopes)
            {
                return [.. _envelopes];
            }
        }
    }

    public async Task SendEnvelopeAsync(Envelope envelope, CancellationToken cancellationToken = default)
    {
        // Sessions and client reports aren't events.
        if (!envelope.Items.Any(item => string.Equals(item.TryGetType(), "event", StringComparison.Ordinal)))
        {
            return;
        }

        using var stream = new MemoryStream();
        await envelope.SerializeAsync(stream, null, cancellationToken);
        lock (_envelopes)
        {
            _envelopes.Add(Encoding.UTF8.GetString(stream.ToArray()));
        }
    }
}
