using Serilog;
using Serilog.Configuration;
using Serilog.Core;
using Serilog.Events;

namespace Kitaab.Infrastructure.Observability;

/// <summary>
/// Wraps the log sinks (console and OTLP) so no exception message reaches them: each event is passed on
/// without its exception, with <c>exception.type</c> and <c>exception.stacktrace</c>
/// (<see cref="ExceptionText"/>) in its place. Disposing it disposes the wrapped sink, so the OTLP batch
/// is flushed.
/// </summary>
public sealed class ExceptionScrubbingSink(ILogEventSink inner) : ILogEventSink, IDisposable, IAsyncDisposable
{
    public const string TypeProperty = "exception.type";
    public const string StackTraceProperty = "exception.stacktrace";

    public void Emit(LogEvent logEvent)
    {
        ArgumentNullException.ThrowIfNull(logEvent);
        if (logEvent.Exception is not { } exception)
        {
            inner.Emit(logEvent);
            return;
        }

        var properties = logEvent.Properties
            .Select(p => new LogEventProperty(p.Key, p.Value))
            .Append(new LogEventProperty(TypeProperty, new ScalarValue(exception.GetType().FullName)))
            .Append(new LogEventProperty(StackTraceProperty, new ScalarValue(ExceptionText.Describe(exception))));
        inner.Emit(new LogEvent(
            logEvent.Timestamp,
            logEvent.Level,
            exception: null,
            logEvent.MessageTemplate,
            properties,
            logEvent.TraceId ?? default,
            logEvent.SpanId ?? default));
    }

    public void Dispose() => (inner as IDisposable)?.Dispose();

    public ValueTask DisposeAsync()
    {
        if (inner is IAsyncDisposable asyncDisposable)
        {
            return asyncDisposable.DisposeAsync();
        }

        Dispose();
        return ValueTask.CompletedTask;
    }
}

public static class ExceptionScrubbingSinkExtensions
{
    /// <summary>Every sink configured in <paramref name="sinks"/> receives events without exception messages.</summary>
    public static LoggerConfiguration Scrubbed(this LoggerSinkConfiguration writeTo, Action<LoggerSinkConfiguration> sinks)
    {
        ArgumentNullException.ThrowIfNull(writeTo);
        return writeTo.Sink(LoggerSinkConfiguration.Wrap(sink => new ExceptionScrubbingSink(sink), sinks));
    }
}
