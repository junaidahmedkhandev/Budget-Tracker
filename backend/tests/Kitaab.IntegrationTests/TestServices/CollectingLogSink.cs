using Serilog.Core;
using Serilog.Events;
using Serilog.Formatting.Compact;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// Collects Serilog events. Placed behind the same wrapper as the console sink, it sees exactly what the
/// console writes; <see cref="Json"/> formats them with the console's formatter.
/// </summary>
internal sealed class CollectingLogSink : ILogEventSink
{
    private readonly List<LogEvent> _events = [];

    public void Clear()
    {
        lock (_events)
        {
            _events.Clear();
        }
    }

    public IReadOnlyList<LogEvent> Events
    {
        get
        {
            lock (_events)
            {
                return [.. _events];
            }
        }
    }

    public void Emit(LogEvent logEvent)
    {
        lock (_events)
        {
            _events.Add(logEvent);
        }
    }

    /// <summary>The events as the console writes them (compact JSON, rendered messages).</summary>
    public string Json()
    {
        using var writer = new StringWriter();
        var formatter = new RenderedCompactJsonFormatter();
        foreach (var logEvent in Events)
        {
            formatter.Format(logEvent, writer);
        }

        return writer.ToString();
    }

    public async Task<LogEvent> WaitForAsync(Func<LogEvent, bool> match, TimeSpan timeout)
    {
        var deadline = DateTime.UtcNow + timeout;
        while (DateTime.UtcNow < deadline)
        {
            if (Events.FirstOrDefault(match) is { } found)
            {
                return found;
            }

            await Task.Delay(20, TestContext.Current.CancellationToken);
        }

        throw new TimeoutException("The expected log event never came.");
    }
}
