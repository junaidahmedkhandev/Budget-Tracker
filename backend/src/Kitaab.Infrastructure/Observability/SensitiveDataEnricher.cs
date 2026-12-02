using Serilog.Core;
using Serilog.Events;

namespace Kitaab.Infrastructure.Observability;

/// <summary>
/// Runs on every log event after destructuring: drops properties and nested keys on the denylist and
/// scrubs emails and tokens out of string values (PLAN §3.3, §15).
/// </summary>
public sealed class SensitiveDataEnricher : ILogEventEnricher
{
    public void Enrich(LogEvent logEvent, ILogEventPropertyFactory propertyFactory)
    {
        ArgumentNullException.ThrowIfNull(logEvent);

        foreach (var property in logEvent.Properties.ToArray())
        {
            if (SensitiveData.IsDeniedName(property.Key))
            {
                logEvent.RemovePropertyIfPresent(property.Key);
                continue;
            }

            var cleaned = Clean(property.Value);
            if (!ReferenceEquals(cleaned, property.Value))
            {
                logEvent.AddOrUpdateProperty(new LogEventProperty(property.Key, cleaned));
            }
        }
    }

    private static LogEventPropertyValue Clean(LogEventPropertyValue value) => value switch
    {
        ScalarValue { Value: string text } => CleanText(value, text),
        StructureValue structure => new StructureValue(
            structure.Properties
                .Where(p => !SensitiveData.IsDeniedName(p.Name))
                .Select(p => new LogEventProperty(p.Name, Clean(p.Value))),
            structure.TypeTag),
        DictionaryValue dictionary => new DictionaryValue(
            dictionary.Elements
                .Where(e => e.Key.Value is not string key || !SensitiveData.IsDeniedName(key))
                .Select(e => new KeyValuePair<ScalarValue, LogEventPropertyValue>(e.Key, Clean(e.Value)))),
        SequenceValue sequence => new SequenceValue(sequence.Elements.Select(Clean)),
        _ => value,
    };

    private static LogEventPropertyValue CleanText(LogEventPropertyValue original, string text)
    {
        var scrubbed = SensitiveData.ScrubText(text);
        return string.Equals(scrubbed, text, StringComparison.Ordinal) ? original : new ScalarValue(scrubbed);
    }
}
