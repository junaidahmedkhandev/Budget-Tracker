using System.Net.Http.Json;
using System.Text.Json.Serialization;
using DotNet.Testcontainers.Builders;
using DotNet.Testcontainers.Containers;

namespace Kitaab.IntegrationTests.TestServices;

/// <summary>
/// Mailpit, local email (PLAN §16.1): the compose image, started on first use and shared by the test run.
/// SMTP on 1025 without authentication, and its HTTP API on 8025 to read what arrived. The JSON names are
/// Mailpit's Go field names (internal/storage/structs.go; checked in Phase 2).
/// </summary>
public sealed class MailServer : IAsyncLifetime
{
    private const ushort SmtpPort = 1025;
    private const ushort HttpPort = 8025;

    private readonly SemaphoreSlim _startLock = new(1, 1);
    private IContainer? _container;
    private HttpClient? _http;

    public async Task<(string Host, int Port)> GetSmtpAsync(CancellationToken cancellationToken)
    {
        var container = await StartAsync(cancellationToken);
        return (container.Hostname, container.GetMappedPublicPort(SmtpPort));
    }

    /// <summary>Messages sent to <paramref name="address"/>, newest first.</summary>
    public async Task<IReadOnlyList<MailSummary>> ToAsync(string address, CancellationToken cancellationToken)
    {
        await StartAsync(cancellationToken);
        var list = await _http!.GetFromJsonAsync<MailList>("/api/v1/messages?limit=500", cancellationToken)
            ?? throw new InvalidOperationException("Mailpit returned no list.");
        return [.. list.Messages.Where(m => m.To.Any(to => string.Equals(to.Address, address, StringComparison.OrdinalIgnoreCase)))];
    }

    /// <summary>Waits until <paramref name="count"/> messages have reached <paramref name="address"/>.</summary>
    public async Task<IReadOnlyList<MailSummary>> WaitForAsync(string address, int count, CancellationToken cancellationToken, TimeSpan? timeout = null)
    {
        var deadline = DateTime.UtcNow + (timeout ?? TimeSpan.FromSeconds(30));
        while (true)
        {
            var messages = await ToAsync(address, cancellationToken);
            if (messages.Count >= count || DateTime.UtcNow > deadline)
            {
                return messages;
            }

            await Task.Delay(250, cancellationToken);
        }
    }

    public async Task<MailMessage> GetAsync(string id, CancellationToken cancellationToken)
    {
        await StartAsync(cancellationToken);
        return await _http!.GetFromJsonAsync<MailMessage>($"/api/v1/message/{id}", cancellationToken)
            ?? throw new InvalidOperationException("Mailpit returned no message.");
    }

    public async Task<IReadOnlyDictionary<string, string[]>> HeadersAsync(string id, CancellationToken cancellationToken)
    {
        await StartAsync(cancellationToken);
        var headers = await _http!.GetFromJsonAsync<Dictionary<string, string[]>>($"/api/v1/message/{id}/headers", cancellationToken)
            ?? throw new InvalidOperationException("Mailpit returned no headers.");

        // Header names are case-insensitive, and Mailpit may canonicalize them (X-Pm-Tracklinks).
        return new Dictionary<string, string[]>(headers, StringComparer.OrdinalIgnoreCase);
    }

    public ValueTask InitializeAsync() => ValueTask.CompletedTask;

    public async ValueTask DisposeAsync()
    {
        _http?.Dispose();
        if (_container is not null)
        {
            await _container.DisposeAsync();
        }

        _startLock.Dispose();
    }

    private async Task<IContainer> StartAsync(CancellationToken cancellationToken)
    {
        DockerGate.RequireDocker();
        await _startLock.WaitAsync(cancellationToken);
        try
        {
            if (_container is null)
            {
                var container = new ContainerBuilder(ComposeImages.For("mailpit"))
                    .WithPortBinding(SmtpPort, assignRandomHostPort: true)
                    .WithPortBinding(HttpPort, assignRandomHostPort: true)
                    .WithWaitStrategy(Wait.ForUnixContainer()
                        .UntilHttpRequestIsSucceeded(request => request.ForPort(HttpPort).ForPath("/api/v1/messages")))
                    .Build();
                try
                {
                    await container.StartAsync(cancellationToken);
                }
                catch
                {
                    await container.DisposeAsync();
                    throw;
                }

                _http = new HttpClient { BaseAddress = new Uri($"http://{container.Hostname}:{container.GetMappedPublicPort(HttpPort)}") };
                _container = container;
            }

            return _container;
        }
        finally
        {
            _startLock.Release();
        }
    }

    private sealed record MailList([property: JsonPropertyName("messages")] List<MailSummary> Messages);
}

public sealed record MailAddress(string Name, string Address);

public sealed record MailSummary(string ID, IReadOnlyList<MailAddress> To, string Subject, DateTimeOffset Created);

public sealed record MailMessage(string ID, IReadOnlyList<MailAddress> To, string Subject, string Text, string HTML);
