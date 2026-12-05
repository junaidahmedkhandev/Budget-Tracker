using System.Collections;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Logging;

namespace Kitaab.Infrastructure.Observability;

/// <summary>
/// Wraps the logger factory so no log template argument carries an exception's text. EF Core, for
/// example, logs SaveChangesFailed and QueryIterationFailed with the exception also as an argument
/// (<c>{error}</c>), and PostgreSQL's messages can contain input values. Serilog turns an argument it
/// doesn't recognise into its <c>ToString()</c> as it captures it, so by the time an enricher or sink
/// runs, the exception is already text that no rule can tell apart. This replaces each exception
/// argument (also inside a collection of exceptions) with <see cref="ExceptionText.Describe"/> before
/// Serilog sees it. The event's own exception is handled by <see cref="ExceptionScrubbingSink"/>.
/// </summary>
public sealed partial class ExceptionArgumentScrubbingLoggerFactory(ILoggerFactory inner) : ILoggerFactory
{
    public ILogger CreateLogger(string categoryName) => new ScrubbingLogger(inner.CreateLogger(categoryName));

    public void AddProvider(ILoggerProvider provider) => inner.AddProvider(provider);

    public void Dispose() => inner.Dispose();

    /// <summary>The state with every exception argument described; null when there was none.</summary>
    internal static ScrubbedState? Scrub(object? state)
    {
        if (state is not IReadOnlyList<KeyValuePair<string, object?>> values || !values.Any(v => IsExceptional(v.Value)))
        {
            return null;
        }

        return new ScrubbedState([.. values.Select(v => new KeyValuePair<string, object?>(v.Key, Describe(v.Value)))]);
    }

    private static bool IsExceptional(object? value) =>
        value is Exception or IEnumerable<Exception>;

    private static object? Describe(object? value) => value switch
    {
        Exception exception => ExceptionText.Describe(exception),
        IEnumerable<Exception> exceptions => exceptions.Select(ExceptionText.Describe).ToArray(),
        _ => value,
    };

    private sealed class ScrubbingLogger(ILogger inner) : ILogger
    {
        public IDisposable? BeginScope<TState>(TState state)
            where TState : notnull =>
            Scrub(state) is { } scrubbed ? inner.BeginScope(scrubbed) : inner.BeginScope(state);

        public bool IsEnabled(LogLevel logLevel) => inner.IsEnabled(logLevel);

        public void Log<TState>(
            LogLevel logLevel,
            EventId eventId,
            TState state,
            Exception? exception,
            Func<TState, Exception?, string> formatter)
        {
            if (Scrub(state) is { } scrubbed)
            {
                inner.Log(logLevel, eventId, scrubbed, exception, static (s, _) => s.ToString());
            }
            else
            {
                inner.Log(logLevel, eventId, state, exception, formatter);
            }
        }
    }

    /// <summary>
    /// Structured log state as Microsoft.Extensions.Logging passes it: the arguments by name, and the
    /// template under <c>{OriginalFormat}</c>, which Serilog renders from.
    /// </summary>
    internal sealed partial class ScrubbedState(IReadOnlyList<KeyValuePair<string, object?>> values)
        : IReadOnlyList<KeyValuePair<string, object?>>
    {
        private const string OriginalFormat = "{OriginalFormat}";

        public int Count => values.Count;

        public KeyValuePair<string, object?> this[int index] => values[index];

        public IEnumerator<KeyValuePair<string, object?>> GetEnumerator() => values.GetEnumerator();

        IEnumerator IEnumerable.GetEnumerator() => GetEnumerator();

        /// <summary>The template with the arguments in order, for loggers that ask for the text.</summary>
        public override string ToString()
        {
            var template = values.FirstOrDefault(v => v.Key == OriginalFormat).Value as string ?? string.Empty;
            var arguments = values.Where(v => v.Key != OriginalFormat).Select(v => v.Value).ToArray();
            var next = 0;
            return Placeholder().Replace(template, match => next < arguments.Length ? $"{arguments[next++]}" : match.Value);
        }

        [GeneratedRegex(@"\{[^{}]+\}")]
        private static partial Regex Placeholder();
    }
}
