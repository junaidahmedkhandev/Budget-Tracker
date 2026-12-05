using System.Text;

namespace Kitaab.Infrastructure.Observability;

/// <summary>
/// An exception as logs, traces and crash reports may keep it: each type and its stack trace, for every
/// inner exception and every exception inside an <see cref="AggregateException"/>, and never a message.
/// Messages are built from runtime values (emails, tokens, amounts, notes, payees), and no pattern can
/// catch them all, so they're dropped rather than scrubbed (Phase 1 review, item 3).
/// </summary>
public static class ExceptionText
{
    private const int MaxDepth = 16;

    public static string Describe(Exception exception)
    {
        ArgumentNullException.ThrowIfNull(exception);
        var text = new StringBuilder();
        Append(text, exception, 0);
        return text.ToString();
    }

    private static void Append(StringBuilder text, Exception exception, int depth)
    {
        text.Append(exception.GetType().FullName);
        if (exception.StackTrace is { } stackTrace)
        {
            text.Append('\n').Append(stackTrace);
        }

        if (depth >= MaxDepth)
        {
            return;
        }

        IEnumerable<Exception> inner = exception switch
        {
            AggregateException aggregate => aggregate.InnerExceptions,
            { InnerException: { } single } => [single],
            _ => [],
        };
        foreach (var child in inner)
        {
            text.Append("\n ---> ");
            Append(text, child, depth + 1);
            text.Append("\n   --- End of inner exception stack trace ---");
        }
    }
}
