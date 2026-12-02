namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// The image of a service in infra/docker-compose.yml. The tests start exactly the images that local
/// development uses, and Dependabot updates them in one place.
/// </summary>
internal static class ComposeImages
{
    private const string ImageKey = "    image: ";

    public static string For(string service)
    {
        var header = $"  {service}:";
        var inService = false;
        foreach (var line in File.ReadAllLines(RepositoryPaths.Get("infra", "docker-compose.yml")))
        {
            if (line.Length > 2 && line.StartsWith("  ", StringComparison.Ordinal) && line[2] != ' ')
            {
                // A key two spaces in starts the next service.
                inService = line.TrimEnd() == header;
            }
            else if (inService && line.StartsWith(ImageKey, StringComparison.Ordinal))
            {
                return line[ImageKey.Length..].Trim();
            }
        }

        throw new InvalidOperationException($"infra/docker-compose.yml has no image for the '{service}' service.");
    }
}
