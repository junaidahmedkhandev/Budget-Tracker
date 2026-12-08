using Kitaab.Application.Identity;
using Microsoft.Extensions.DependencyInjection;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// The thrown exception of a scrubbing test: its message holds the password being hashed, as a runtime
/// message could, so a message that reached Sentry would fail the secrets check.
/// </summary>
public sealed class ScrubbingProbeException(string message) : Exception(message);

/// <summary>
/// Wraps the API's password hashing. Once <see cref="Armed"/>, the next hash throws an unhandled
/// <see cref="ScrubbingProbeException"/> (a 500 and a Sentry event); until then it hashes as usual.
/// </summary>
public sealed class ThrowingPasswordHashing(IPasswordHashing inner) : IPasswordHashing
{
    public bool Armed { get; set; }

    /// <summary>
    /// Replaces the registered <see cref="IPasswordHashing"/> with a wrapper of it (a singleton, like the
    /// original); the test gets it back with <see cref="Of"/>.
    /// </summary>
    public static void Decorate(IServiceCollection services)
    {
        ArgumentNullException.ThrowIfNull(services);
        var original = services.Last(d => d.ServiceType == typeof(IPasswordHashing));
        services.Remove(original);
        services.AddSingleton<IPasswordHashing>(provider => new ThrowingPasswordHashing(
            original.ImplementationFactory is { } factory
                ? (IPasswordHashing)factory(provider)
                : (IPasswordHashing)(original.ImplementationInstance ?? ActivatorUtilities.CreateInstance(provider, original.ImplementationType!))));
    }

    public static ThrowingPasswordHashing Of(IServiceProvider services) =>
        (ThrowingPasswordHashing)services.GetRequiredService<IPasswordHashing>();

    public Task<string> HashAsync(string normalizedPassword, CancellationToken cancellationToken)
    {
        if (Armed)
        {
            Armed = false;
            throw new ScrubbingProbeException($"Hashing failed for the password \"{normalizedPassword}\".");
        }

        return inner.HashAsync(normalizedPassword, cancellationToken);
    }

    public Task<IPasswordHashingSlot> AcquireAsync(CancellationToken cancellationToken) => inner.AcquireAsync(cancellationToken);
}
