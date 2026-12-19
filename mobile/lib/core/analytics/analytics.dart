import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:kitaab/core/analytics/analytics_event.dart';
import 'package:kitaab/core/analytics/analytics_queue.dart';
import 'package:kitaab/core/analytics/posthog_transport.dart';
import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:kitaab/core/time/local_date.dart';
import 'package:uuid/uuid.dart';

/// What PLAN §14.2's common properties need from the app when an event is
/// queued.
typedef AnalyticsContext = ({String lang, bool isGuest});

/// Product analytics (PLAN §14, ADR-0004's amendment). The app reports what
/// happened through this class's methods; each builds its typed event, and
/// nothing else can make one.
///
/// **Nothing happens without consent.** Until [start] (the user said yes),
/// every method returns at once: nothing is queued, no install ID exists and
/// no transport (so no Dio instance) is built. Without a project key in the
/// build, [start] does nothing either.
///
/// While running, events wait in [AnalyticsQueue] and are sent in batches of
/// at most [batchSize]: when [flushAt] are waiting, every [flushInterval]
/// while the app is in the foreground, and when it goes to the background.
/// A failure that passes keeps the batch and waits (30 s, doubling to 10
/// minutes, or longer when the server says so), resending the same request
/// ID; a refused batch is dropped. [stop] deletes the install ID and every
/// waiting event, and a send in flight is then ignored.
class Analytics {
  new({
    required this.projectKey,
    required this.appVersion,
    required this._settings,
    required this._queue,
    required AnalyticsTransport Function() transport,
    required this._context,
    required this._readOsMajor,
    Random? random,
    this.flushInterval = const Duration(seconds: 30),
    this.flushAt = 20,
    this.batchSize = 50,
    this.maxAttempts = 10,
    this.watchLifecycle = true,
  }) : _makeTransport = transport,
       _random = random ?? Random();

  /// Null when the build has none: analytics never starts.
  final String? projectKey;
  final String appVersion;
  final Duration flushInterval;
  final int flushAt;
  final int batchSize;

  /// After this many tries, a batch PostHog keeps asking to retry is dropped.
  final int maxAttempts;

  /// Listens to the app going to the background and back (off in tests that
  /// have no widgets binding).
  final bool watchLifecycle;

  final LocalSettingsStore _settings;
  final AnalyticsQueue _queue;
  final AnalyticsTransport Function() _makeTransport;
  final AnalyticsContext Function() _context;
  final Future<int?> Function() _readOsMajor;
  final Random _random;

  static const _uuid = Uuid();
  static const _firstBackoff = Duration(seconds: 30);
  static const _maxBackoff = Duration(minutes: 10);
  static const _maxDaysSinceInstall = 365;

  /// Start and stop run one after the other, never interleaved.
  Future<void> _serial = Future.value();

  /// Bumped by every start and stop: work begun before it is dropped.
  int _generation = 0;
  bool _running = false;
  String? _installId;
  LocalDate? _installDate;
  int? _osMajor;
  AnalyticsTransport? _transport;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  Future<void>? _flushing;
  _Pending? _pending;
  int _failures = 0;
  DateTime? _notBefore;

  /// How the latest sign-in in this run of the app was made, for
  /// `onboarding_completed.auth_method`. Kept in memory only.
  SignInMethod? _lastSignInMethod;
  bool _forcedUpdateSeen = false;
  bool _forcedUpdateSent = false;

  bool get isRunning => _running;

  /// At app start (PLAN §3.4, after crash reporting and the session): starts
  /// when the user consented, with `app_opened` as the cold start. Otherwise
  /// it deletes an install ID left behind by a stop that didn't finish.
  Future<void> launch({required bool consented}) async {
    if (consented) {
      await start();
      await _capture(const AppOpenedEvent(coldStart: true));
    } else if ((await _settings.readAll()).containsKey(
      SettingsKeys.installId,
    )) {
      await stop();
    }
  }

  /// The user said yes: a new install ID if there's none, then sending can
  /// begin.
  Future<void> start() => _serialize(() async {
    final key = projectKey;
    if (key == null || _running) {
      return;
    }
    _generation++;
    final saved = await _settings.readAll();
    var id = saved[SettingsKeys.installId];
    if (id == null) {
      id = _uuid.v4();
      await _settings.write(SettingsKeys.installId, id);
    }
    _installId = id;
    _installDate = LocalDate.tryParse(saved[SettingsKeys.installDate] ?? '');
    _osMajor = await _readOsMajor();
    _transport = _makeTransport();
    _running = true;
    _startTimer();
    if (watchLifecycle) {
      _lifecycle = AppLifecycleListener(onHide: _hidden, onShow: _shown);
    }
    if (_forcedUpdateSeen) {
      unawaited(forcedUpdateShown());
    }
  });

  /// The user said no, or turned it off: the install ID and every waiting
  /// event are deleted, and nothing is sent any more. Turning it on again
  /// makes a new ID.
  Future<void> stop() => _serialize(() async {
    _generation++;
    _running = false;
    _shutDown();
    _installId = null;
    await _settings.remove(SettingsKeys.installId);
    await _queue.clear();
  });

  /// The provider is going away: stops the timer and the listener, keeps the
  /// data.
  void dispose() {
    _generation++;
    _running = false;
    _shutDown();
  }

  /// `onboarding_completed`, after the user consented in onboarding's last
  /// step. A signed-in user's method is known when the sign-in happened in
  /// this run of the app.
  Future<void> onboardingCompleted({
    required bool signedIn,
    required Set<OnboardingStepName> skipped,
    required Duration duration,
  }) => _capture(
    OnboardingCompletedEvent(
      mode: signedIn ? OnboardingMode.account : OnboardingMode.guest,
      authMethod: signedIn ? _lastSignInMethod : null,
      skippedSteps: skipped,
      duration: duration,
    ),
  );

  /// A successful sign-in: `sign_up_completed` when it [created] the account
  /// (`from_guest` when this install had finished onboarding signed out),
  /// otherwise `sign_in_completed`. Before consent (a sign-in during
  /// onboarding, PLAN §14.1) only the method is kept, for
  /// [onboardingCompleted].
  Future<void> signedIn({
    required SignInMethod method,
    required bool created,
  }) async {
    _lastSignInMethod = method;
    if (!_running) {
      return;
    }
    if (created) {
      final saved = await _settings.readAll();
      await _capture(
        SignUpCompletedEvent(
          method: method,
          fromGuest: saved.containsKey(SettingsKeys.onboardingCompletedAt),
        ),
      );
    } else {
      await _capture(SignInCompletedEvent(method: method));
    }
  }

  Future<void> languageChanged(String languageCode) =>
      _capture(SettingsChangedEvent.language(languageCode));

  Future<void> numberGroupingChanged(DigitGrouping grouping) =>
      _capture(SettingsChangedEvent.numberGrouping(grouping));

  Future<void> crashReportingChanged({required bool enabled}) =>
      _capture(SettingsChangedEvent.crashReporting(enabled: enabled));

  /// The forced-update screen is showing. Sent once per app session, also
  /// when analytics starts after the screen appeared.
  Future<void> forcedUpdateShown() async {
    _forcedUpdateSeen = true;
    if (!_running || _forcedUpdateSent) {
      return;
    }
    _forcedUpdateSent = true;
    await _capture(const ForcedUpdateShownEvent());
  }

  /// Sends what's waiting, batch after batch, until the queue is empty or a
  /// batch fails. One flush at a time.
  Future<void> flush() =>
      _flushing ??= _flushAll().whenComplete(() => _flushing = null);

  Future<void> _capture(AnalyticsEvent event) async {
    if (!_running) {
      return;
    }
    final generation = _generation;
    final now = clock.now();
    final context = _context();
    final event0 = (
      uuid: _uuid.v7(),
      name: event.name,
      properties: <String, Object?>{
        'app_version': appVersion,
        'os_major': ?_osMajor,
        'lang': context.lang,
        'is_guest': context.isGuest,
        'days_since_install': _daysSinceInstall(now),
        ...event.properties,
        r'$geoip_disable': true,
      },
      createdAt: now.toUtc(),
    );
    await _queue.add(event0);
    if (generation != _generation) {
      // Stopped meanwhile: the queue was emptied before this event arrived.
      await _queue.remove([event0.uuid]);
      return;
    }
    if (await _queue.count() >= flushAt) {
      unawaited(flush());
    }
  }

  Future<void> _flushAll() async {
    while (_running) {
      final notBefore = _notBefore;
      if (notBefore != null && clock.now().isBefore(notBefore)) {
        return;
      }
      final generation = _generation;
      final pending = _pending;
      final List<QueuedEvent> events;
      final String requestId;
      final int attempt;
      if (pending != null) {
        events = await _queue.byUuids(pending.uuids);
        requestId = pending.requestId;
        attempt = pending.attempt + 1;
      } else {
        events = await _queue.oldest(batchSize);
        requestId = _uuid.v4();
        attempt = 1;
      }
      if (generation != _generation) {
        return;
      }
      if (events.isEmpty) {
        _pending = null;
        if (pending == null) {
          return;
        }
        continue;
      }
      final uuids = [for (final event in events) event.uuid];
      if (attempt > maxAttempts) {
        await _queue.remove(uuids);
        _settle();
        continue;
      }
      final outcome = await _transport!.send(
        AnalyticsBatch(
          requestId: requestId,
          attempt: attempt,
          distinctId: _installId!,
          events: events,
          sentAt: clock.now(),
        ),
      );
      if (generation != _generation) {
        return;
      }
      switch (outcome) {
        case Delivered(:final results):
          // An event without a result wasn't confirmed: it's sent again.
          final retry = [
            for (final uuid in uuids)
              if ((results[uuid.toLowerCase()] ?? 'retry') == 'retry') uuid,
          ];
          await _queue.remove(uuids.where((uuid) => !retry.contains(uuid)));
          if (retry.isEmpty) {
            _settle();
            continue;
          }
          _pending = _Pending(requestId, attempt, retry);
          _backOff(null);
          return;
        case RetryLater(:final retryAfter):
          _pending = _Pending(requestId, attempt, uuids);
          _backOff(retryAfter);
          return;
        case Refused(:final status):
          if (kDebugMode) {
            debugPrint('Analytics batch refused: $status');
          }
          await _queue.remove(uuids);
          _settle();
      }
    }
  }

  void _settle() {
    _pending = null;
    _failures = 0;
    _notBefore = null;
  }

  void _backOff(Duration? retryAfter) {
    _failures++;
    var wait = _firstBackoff * pow(2, _failures - 1);
    if (wait > _maxBackoff) {
      wait = _maxBackoff;
    }
    // Up to a quarter more, so many phones don't retry in step.
    wait += wait * (_random.nextDouble() / 4);
    if (retryAfter != null && retryAfter > wait) {
      wait = retryAfter;
    }
    _notBefore = clock.now().add(wait);
  }

  int _daysSinceInstall(DateTime now) {
    final installed = _installDate;
    if (installed == null) {
      return 0;
    }
    final today = DateTime.utc(now.year, now.month, now.day);
    final days = today
        .difference(
          DateTime.utc(installed.year, installed.month, installed.day),
        )
        .inDays;
    return days.clamp(0, _maxDaysSinceInstall);
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(flushInterval, (_) => unawaited(flush()));
  }

  /// To the background: send what's waiting, and stop the timer.
  void _hidden() {
    _timer?.cancel();
    _timer = null;
    unawaited(flush());
  }

  /// Back in the foreground.
  void _shown() {
    if (!_running) {
      return;
    }
    _startTimer();
    unawaited(_capture(const AppOpenedEvent(coldStart: false)));
  }

  void _shutDown() {
    _timer?.cancel();
    _timer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _transport?.close();
    _transport = null;
    _settle();
  }

  Future<void> _serialize(Future<void> Function() action) {
    final next = _serial.then((_) => action());
    _serial = next.catchError((Object _) {});
    return next;
  }
}

/// A batch that is waiting to be sent again: the same request ID, the next
/// attempt, and the events still to send.
final class _Pending {
  const new(this.requestId, this.attempt, this.uuids);

  final String requestId;
  final int attempt;
  final List<String> uuids;
}
