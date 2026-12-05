using System.Diagnostics;
using Kitaab.Infrastructure.Observability;
using OpenTelemetry;
using OpenTelemetry.Trace;

namespace Kitaab.Api.Hosting;

/// <summary>
/// Traces keep an exception's type and stack trace, never its message (Phase 1 review, item 3).
/// <see cref="Activity.AddException"/> (used by Npgsql) fills in <c>exception.message</c> unless a tag
/// with that name is already there, so a process-wide listener sets it to empty, and the stack trace to
/// <see cref="ExceptionText"/>, before .NET does. A processor clears the text of an Error status.
/// ASP.NET Core and HttpClient instrumentation keep <c>RecordException</c> off (ObservabilitySetup).
/// </summary>
public static class TraceExceptionScrubbing
{
    private const string MessageTag = "exception.message";
    private const string StackTraceTag = "exception.stacktrace";
    private const string TypeTag = "exception.type";

    private static readonly Lazy<ActivityListener> Listener = new(() =>
    {
        var listener = new ActivityListener
        {
            ShouldListenTo = _ => true,
            ExceptionRecorder = Record,
        };
        ActivitySource.AddActivityListener(listener);
        return listener;
    });

    /// <summary>Adds the status processor; call it before any exporter, so it runs first.</summary>
    public static TracerProviderBuilder AddKitaabExceptionScrubbing(this TracerProviderBuilder tracing)
    {
        ArgumentNullException.ThrowIfNull(tracing);
        _ = Listener.Value;
        return tracing.AddProcessor(new ErrorStatusScrubbingProcessor());
    }

    private static void Record(Activity activity, Exception exception, ref TagList tags)
    {
        Set(ref tags, MessageTag, string.Empty);
        Set(ref tags, StackTraceTag, ExceptionText.Describe(exception));
        Set(ref tags, TypeTag, exception.GetType().FullName);
    }

    private static void Set(ref TagList tags, string key, object? value)
    {
        for (var i = 0; i < tags.Count; i++)
        {
            if (string.Equals(tags[i].Key, key, StringComparison.Ordinal))
            {
                tags[i] = new KeyValuePair<string, object?>(key, value);
                return;
            }
        }

        tags.Add(key, value);
    }

    /// <summary>An Error status keeps its code; its description (often the exception message) is dropped.</summary>
    private sealed class ErrorStatusScrubbingProcessor : BaseProcessor<Activity>
    {
        public override void OnEnd(Activity data)
        {
            if (data.StatusDescription is not null)
            {
                data.SetStatus(data.Status);
            }

            if (data.GetTagItem("otel.status_description") is not null)
            {
                data.SetTag("otel.status_description", null);
            }
        }
    }
}
