using System.Diagnostics.CodeAnalysis;
using System.Globalization;

namespace Kitaab.Application.Admin.RemoteConfig;

/// <summary>An app version, MAJOR.MINOR.PATCH with ASCII digits (the X-App-Version header and remote config).</summary>
public readonly record struct AppVersion(int Major, int Minor, int Patch) : IComparable<AppVersion>
{
    private const int MaxPartLength = 6;

    public static AppVersion Zero { get; } = new(0, 0, 0);

    public static bool TryParse([NotNullWhen(true)] string? text, out AppVersion version)
    {
        version = Zero;
        var parts = text?.Split('.');
        if (parts is not { Length: 3 } || !parts.All(IsNumber))
        {
            return false;
        }

        version = new AppVersion(Number(parts[0]), Number(parts[1]), Number(parts[2]));
        return true;
    }

    public static AppVersion Parse(string text) =>
        TryParse(text, out var version) ? version : throw new FormatException($"'{text}' is not a MAJOR.MINOR.PATCH version.");

    public static bool operator <(AppVersion left, AppVersion right) => left.CompareTo(right) < 0;

    public static bool operator >(AppVersion left, AppVersion right) => left.CompareTo(right) > 0;

    public static bool operator <=(AppVersion left, AppVersion right) => left.CompareTo(right) <= 0;

    public static bool operator >=(AppVersion left, AppVersion right) => left.CompareTo(right) >= 0;

    public int CompareTo(AppVersion other) =>
        Major != other.Major ? Major.CompareTo(other.Major)
        : Minor != other.Minor ? Minor.CompareTo(other.Minor)
        : Patch.CompareTo(other.Patch);

    public override string ToString() => string.Create(CultureInfo.InvariantCulture, $"{Major}.{Minor}.{Patch}");

    private static bool IsNumber(string part) => part.Length is > 0 and <= MaxPartLength && part.All(char.IsAsciiDigit);

    private static int Number(string part) => int.Parse(part, NumberStyles.None, CultureInfo.InvariantCulture);
}
