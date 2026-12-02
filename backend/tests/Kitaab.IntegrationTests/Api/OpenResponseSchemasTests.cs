using System.Net;
using System.Text.Json;
using Kitaab.Api.Hosting;
using Microsoft.OpenApi;

namespace Kitaab.IntegrationTests.Api;

/// <summary>
/// Response schemas stay open so the server can add fields without breaking older apps; request schemas
/// stay closed because the API rejects unknown fields (PLAN §10.1).
/// </summary>
public sealed class OpenResponseSchemasTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Fact]
    public async Task The_served_document_leaves_response_schemas_open()
    {
        using var client = factory.CreateClient();
        var response = await client.GetAsync(new Uri("/openapi/v1.json", UriKind.Relative), TestContext.Current.CancellationToken);

        response.StatusCode.ShouldBe(HttpStatusCode.OK);
        using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        var schemas = document.RootElement.GetProperty("components").GetProperty("schemas");
        foreach (var name in new[] { "RemoteConfigDto", "NoticeDto", "MaintenanceDto", "LocalizedText" })
        {
            schemas.GetProperty(name).TryGetProperty("additionalProperties", out _).ShouldBeFalse(name);
        }
    }

    [Fact]
    public void Only_schemas_reached_from_responses_alone_are_opened()
    {
        var document = new OpenApiDocument
        {
            Components = new OpenApiComponents
            {
                Schemas = new Dictionary<string, IOpenApiSchema>
                {
                    ["Request"] = Closed(("shared", Ref("Shared"))),
                    ["Shared"] = Closed(),
                    ["Response"] = Closed(("shared", Ref("Shared")), ("items", new OpenApiSchema { Type = JsonSchemaType.Array, Items = Ref("Nested") })),
                    ["Nested"] = Closed(),
                    ["Unused"] = Closed(),
                },
            },
        };
        document.Paths = new OpenApiPaths
        {
            ["/things"] = new OpenApiPathItem
            {
                Operations = new Dictionary<HttpMethod, OpenApiOperation>
                {
                    [HttpMethod.Post] = new()
                    {
                        RequestBody = new OpenApiRequestBody
                        {
                            Content = new Dictionary<string, OpenApiMediaType> { ["application/json"] = new() { Schema = Ref("Request") } },
                        },
                        Responses = new OpenApiResponses
                        {
                            ["200"] = new OpenApiResponse
                            {
                                Content = new Dictionary<string, OpenApiMediaType> { ["application/json"] = new() { Schema = Ref("Response") } },
                            },
                        },
                    },
                },
            },
        };

        OpenResponseSchemas.Apply(document);

        var schemas = document.Components.Schemas!;
        schemas["Response"].AdditionalPropertiesAllowed.ShouldBeTrue();
        schemas["Nested"].AdditionalPropertiesAllowed.ShouldBeTrue();
        schemas["Request"].AdditionalPropertiesAllowed.ShouldBeFalse();
        schemas["Shared"].AdditionalPropertiesAllowed.ShouldBeFalse("used in a request too");
        schemas["Unused"].AdditionalPropertiesAllowed.ShouldBeFalse();

        static OpenApiSchemaReference Ref(string id) => new(id);
    }

    private static OpenApiSchema Closed(params (string Name, IOpenApiSchema Schema)[] properties) => new()
    {
        Type = JsonSchemaType.Object,
        AdditionalPropertiesAllowed = false,
        Properties = properties.ToDictionary(p => p.Name, p => p.Schema),
    };
}
