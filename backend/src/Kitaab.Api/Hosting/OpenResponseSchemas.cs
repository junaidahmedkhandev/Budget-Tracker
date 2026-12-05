using Microsoft.OpenApi;

namespace Kitaab.Api.Hosting;

/// <summary>
/// Marks component schemas that appear only in responses as open (no <c>additionalProperties: false</c>).
/// </summary>
/// <remarks>
/// The API rejects unknown fields in requests, so .NET marks every schema closed. That's right for
/// requests, but a response schema must stay open: the server will add fields over time, and an older
/// app that rejected unknown fields would stop parsing, for example, <c>/v1/config</c>, the response
/// that tells it to update. The app's generated DTOs follow these flags (PLAN §10.1, SPEC §18 D6).
/// Schemas used in any request stay closed.
/// </remarks>
public static class OpenResponseSchemas
{
    public static void Apply(OpenApiDocument document)
    {
        var components = document.Components?.Schemas;
        if (components is null)
        {
            return;
        }

        var inRequests = new HashSet<string>(StringComparer.Ordinal);
        var inResponses = new HashSet<string>(StringComparer.Ordinal);
        foreach (var path in document.Paths.Values)
        {
            foreach (var operation in ValuesOf(path.Operations))
            {
                foreach (var parameter in operation.Parameters ?? [])
                {
                    Collect(parameter.Schema, components, inRequests);
                }

                foreach (var media in ValuesOf(operation.RequestBody?.Content))
                {
                    Collect(media.Schema, components, inRequests);
                }

                foreach (var response in ValuesOf(operation.Responses))
                {
                    foreach (var media in ValuesOf(response.Content))
                    {
                        Collect(media.Schema, components, inResponses);
                    }
                }
            }
        }

        foreach (var name in inResponses.Except(inRequests))
        {
            if (components[name] is OpenApiSchema schema)
            {
                schema.AdditionalPropertiesAllowed = true;
            }
        }
    }

    /// <summary>Adds every component schema reachable from <paramref name="schema"/> to <paramref name="seen"/>.</summary>
    private static void Collect(IOpenApiSchema? schema, IDictionary<string, IOpenApiSchema> components, HashSet<string> seen)
    {
        if (schema is null)
        {
            return;
        }

        if (schema is OpenApiSchemaReference reference)
        {
            var id = reference.Reference.Id;
            if (id is null || !seen.Add(id) || !components.TryGetValue(id, out var target))
            {
                return;
            }

            schema = target;
        }

        foreach (var property in ValuesOf(schema.Properties))
        {
            Collect(property, components, seen);
        }

        Collect(schema.Items, components, seen);
        Collect(schema.AdditionalProperties, components, seen);
        foreach (var part in (schema.AllOf ?? []).Concat(schema.OneOf ?? []).Concat(schema.AnyOf ?? []))
        {
            Collect(part, components, seen);
        }
    }

    private static IEnumerable<TValue> ValuesOf<TKey, TValue>(IDictionary<TKey, TValue>? dictionary) =>
        dictionary is null ? [] : dictionary.Values;
}
