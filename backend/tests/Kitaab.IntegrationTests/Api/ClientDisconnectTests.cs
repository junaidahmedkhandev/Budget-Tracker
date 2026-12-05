using System.Net;
using System.Text;
using Kitaab.Api.Problems;
using Kitaab.Application.Admin.RemoteConfig;
using Kitaab.Infrastructure.Observability;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Logging;
using Sentry;
using Sentry.Extensibility;
using Sentry.Protocol.Envelopes;
using Serilog.Core;
using Serilog.Events;

namespace Kitaab.IntegrationTests.Api;

/// <summary>Sentry is one SDK per process, so these tests never run alongside each other.</summary>
[CollectionDefinition(nameof(SentrySdkUsers), DisableParallelization = true)]
public sealed class SentrySdkUsers;

/// <summary>
/// A client that hangs up mid-request is normal traffic, not a server error (Phase 1 review, item 5): no
/// 500, no error log, no Sentry event. A cancellation the server caused itself still is a 500.
/// </summary>
[Collection(nameof(SentrySdkUsers))]
public sealed class ClientDisconnectTests
{
    private static readonly TimeSpan Wait = TimeSpan.FromSeconds(10);

    private readonly CollectingSink _logs = new();
    private readonly CapturingTransport _sentry = new();

    private static CancellationToken Cancel => TestContext.Current.CancellationToken;

    [Fact]
    public async Task A_client_that_disconnects_is_499_at_information_and_never_reaches_sentry()
    {
        var store = new WaitingStore();
        using var factory = Factory(store);
        var client = factory.CreateClient();
        using var hangUp = CancellationTokenSource.CreateLinkedTokenSource(Cancel);

        var request = client.GetAsync(new Uri("/v1/config?platform=android", UriKind.Relative), hangUp.Token);
        await store.Started.WaitAsync(Wait, Cancel);
        await hangUp.CancelAsync();
        await Should.ThrowAsync<OperationCanceledException>(() => request);

        var completed = await _logs.WaitForAsync(e => e.Properties.ContainsKey("StatusCode"), Wait);
        completed.Properties["StatusCode"].ToString().ShouldBe("499");
        completed.Level.ShouldBe(LogEventLevel.Information);
        _logs.Events.ShouldNotContain(e => e.Level >= LogEventLevel.Warning);
        await SentrySdk.FlushAsync(Wait);
        _sentry.Envelopes.ShouldBeEmpty();
    }

    [Fact]
    public async Task A_cancellation_the_server_caused_is_still_a_500_error_reported_to_sentry()
    {
        using var factory = Factory(new SelfCancellingStore());

        var response = await factory.CreateClient().GetAsync(new Uri("/v1/config?platform=android", UriKind.Relative), Cancel);

        response.StatusCode.ShouldBe(HttpStatusCode.InternalServerError);
        await _logs.WaitForAsync(e => e.Level == LogEventLevel.Error && e.Properties.ContainsKey("exception.type"), Wait);
        await SentrySdk.FlushAsync(Wait);
        var envelope = _sentry.Envelopes.ShouldHaveSingleItem();
        envelope.ShouldContain("System.OperationCanceledException");
        envelope.ShouldNotContain(SelfCancellingStore.Secret);
    }

    /// <summary>
    /// .NET's exception middleware answers a client abort itself (499) before any handler runs, which the
    /// tests above show. The handler keeps the same rule as a guard, and clears the exception feature,
    /// because Sentry reports a handled exception from that feature.
    /// </summary>
    [Fact]
    public async Task The_handler_itself_treats_a_client_abort_as_499_without_an_error_or_sentry_feature()
    {
        var abort = new OperationCanceledException();
        var context = new DefaultHttpContext { RequestAborted = new CancellationToken(canceled: true) };
        var feature = new ExceptionHandlerFeature { Error = abort, Path = "/v1/config" };
        context.Features.Set<IExceptionHandlerFeature>(feature);
        context.Features.Set<IExceptionHandlerPathFeature>(feature);
        var logger = new ListLogger();
        var problems = new RecordingProblemDetails();

        var handled = await new UnhandledExceptionHandler(problems, logger).TryHandleAsync(context, abort, Cancel);

        handled.ShouldBeTrue();
        context.Response.StatusCode.ShouldBe(StatusCodes.Status499ClientClosedRequest);
        logger.Levels.ShouldAllBe(level => level <= LogLevel.Information);
        problems.Writes.ShouldBe(0);
        context.Features.Get<IExceptionHandlerFeature>().ShouldBeNull();
        context.Features.Get<IExceptionHandlerPathFeature>().ShouldBeNull();
    }

    private ApiFactory Factory(IRemoteConfigStore store) =>
        ApiFactory.WithServices(
            services =>
            {
                services.Replace(ServiceDescriptor.Scoped(_ => store));
                services.AddSingleton<ILogEventSink>(_logs);
            },
            webHost => webHost.UseSentry(sentry =>
            {
                SentrySetup.Configure(sentry, "https://public@sentry.invalid/1", "test");
                sentry.Transport = _sentry;
            }));

    private sealed class ListLogger : ILogger<UnhandledExceptionHandler>
    {
        public List<LogLevel> Levels { get; } = [];

        public IDisposable? BeginScope<TState>(TState state)
            where TState : notnull => null;

        public bool IsEnabled(LogLevel logLevel) => true;

        public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception, Func<TState, Exception?, string> formatter) =>
            Levels.Add(logLevel);
    }

    private sealed class RecordingProblemDetails : IProblemDetailsService
    {
        public int Writes { get; private set; }

        public ValueTask WriteAsync(ProblemDetailsContext context)
        {
            Writes++;
            return ValueTask.CompletedTask;
        }
    }

    private sealed class WaitingStore : IRemoteConfigStore
    {
        private readonly TaskCompletionSource _started = new(TaskCreationOptions.RunContinuationsAsynchronously);

        public Task Started => _started.Task;

        public async Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken)
        {
            _started.TrySetResult();
            await Task.Delay(Timeout.Infinite, cancellationToken);
            throw new InvalidOperationException("unreachable");
        }
    }

    private sealed class SelfCancellingStore : IRemoteConfigStore
    {
        public const string Secret = "timed out reading notes for ayesha.khan@example.com";

        public Task<RemoteConfigSnapshot> GetAsync(CancellationToken cancellationToken) =>
            throw new OperationCanceledException(Secret);
    }

    private sealed class CollectingSink : ILogEventSink
    {
        private readonly List<LogEvent> _events = [];

        public IReadOnlyList<LogEvent> Events
        {
            get
            {
                lock (_events)
                {
                    return [.. _events];
                }
            }
        }

        public void Emit(LogEvent logEvent)
        {
            lock (_events)
            {
                _events.Add(logEvent);
            }
        }

        public async Task<LogEvent> WaitForAsync(Func<LogEvent, bool> match, TimeSpan timeout)
        {
            var deadline = DateTime.UtcNow + timeout;
            while (DateTime.UtcNow < deadline)
            {
                if (Events.FirstOrDefault(match) is { } found)
                {
                    return found;
                }

                await Task.Delay(20, Cancel);
            }

            throw new TimeoutException("The expected log event never came.");
        }
    }

    private sealed class CapturingTransport : ITransport
    {
        private readonly List<string> _envelopes = [];

        public IReadOnlyList<string> Envelopes
        {
            get
            {
                lock (_envelopes)
                {
                    return [.. _envelopes];
                }
            }
        }

        public async Task SendEnvelopeAsync(Envelope envelope, CancellationToken cancellationToken = default)
        {
            // Sessions and client reports aren't events.
            if (!envelope.Items.Any(item => string.Equals(item.TryGetType(), "event", StringComparison.Ordinal)))
            {
                return;
            }

            using var stream = new MemoryStream();
            await envelope.SerializeAsync(stream, null, cancellationToken);
            lock (_envelopes)
            {
                _envelopes.Add(Encoding.UTF8.GetString(stream.ToArray()));
            }
        }
    }
}
