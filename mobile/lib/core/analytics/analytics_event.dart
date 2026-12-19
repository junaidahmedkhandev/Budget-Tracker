import 'package:kitaab/core/auth/auth_service.dart';
import 'package:kitaab/core/money/money_format.dart';

/// One analytics event (PLAN §14.3): its name and its allowed properties,
/// already bucketed or capped. Only the events the app sends exist here;
/// each later one arrives with its feature. A test pins every event's
/// properties to §14.3's table.
///
/// Events are built only in `lib/core/analytics` (`Analytics`' methods), so
/// nothing else can send a free-form one.
sealed class AnalyticsEvent {
  const new();

  /// PostHog's event name.
  String get name;

  /// The event's own properties; PLAN §14.2's common ones are added when it's
  /// queued.
  Map<String, Object> get properties;
}

/// How onboarding ended (`onboarding_completed.mode`).
enum OnboardingMode { guest, account }

/// The onboarding steps a user can skip, as `skipped_steps` names them. The
/// consent step isn't one: it has no Skip (owner, 2D addition 2), so the type
/// can't hold it.
enum OnboardingStepName {
  language('language'),
  currency('currency'),
  numberFormat('number_format'),
  account('account');

  new(this.wireName);

  final String wireName;
}

/// `onboarding_completed`: sent after the user consents in onboarding.
final class OnboardingCompletedEvent extends AnalyticsEvent {
  new({
    required this.mode,
    required this.authMethod,
    required this.skippedSteps,
    required this.duration,
    this.startingAccounts = 0,
    this.budgetSet = false,
  });

  final OnboardingMode mode;

  /// Null for a guest (`none`), or when the sign-in happened before this run
  /// of the app (the method isn't kept): then the property is left out.
  final SignInMethod? authMethod;
  final Set<OnboardingStepName> skippedSteps;
  final Duration duration;
  final int startingAccounts;
  final bool budgetSet;

  static const maxDurationSeconds = 600;
  static const maxStartingAccounts = 10;

  @override
  String get name => 'onboarding_completed';

  @override
  Map<String, Object> get properties => {
    'mode': mode.name,
    if (mode == OnboardingMode.guest)
      'auth_method': 'none'
    else if (authMethod != null)
      'auth_method': authMethod!.name,
    'starting_accounts': startingAccounts.clamp(0, maxStartingAccounts),
    'budget_set': budgetSet,
    'skipped_steps': [
      for (final step in OnboardingStepName.values)
        if (skippedSteps.contains(step)) step.wireName,
    ],
    'duration_s': duration.inSeconds.clamp(0, maxDurationSeconds),
  };
}

/// `app_opened`: a cold start, or a return to the foreground.
final class AppOpenedEvent extends AnalyticsEvent {
  const new({required this.coldStart});

  final bool coldStart;

  @override
  String get name => 'app_opened';

  @override
  Map<String, Object> get properties => {'cold_start': coldStart};
}

/// `sign_up_completed`: a sign-in that created the account.
final class SignUpCompletedEvent extends AnalyticsEvent {
  const new({required this.method, required this.fromGuest});

  final SignInMethod method;

  /// The install was used signed out (onboarding finished) before this.
  final bool fromGuest;

  @override
  String get name => 'sign_up_completed';

  @override
  Map<String, Object> get properties => {
    'method': method.name,
    'from_guest': fromGuest,
  };
}

/// `sign_in_completed`: any other successful sign-in.
final class SignInCompletedEvent extends AnalyticsEvent {
  const new({required this.method});

  final SignInMethod method;

  @override
  String get name => 'sign_in_completed';

  @override
  Map<String, Object> get properties => {'method': method.name};
}

/// `settings_changed`: an enum setting changed. Its value is always one of
/// the setting's enum values, never free text, so the constructors take the
/// typed value.
final class SettingsChangedEvent extends AnalyticsEvent {
  const new _(this.setting, this.value);

  /// `language`: `en` or `ur`.
  factory language(String languageCode) {
    if (!_languages.contains(languageCode)) {
      throw ArgumentError.value(languageCode, 'languageCode', 'not en or ur');
    }
    return SettingsChangedEvent._('language', languageCode);
  }

  /// `number_grouping`: `south_asian` or `international`.
  factory numberGrouping(DigitGrouping grouping) =>
      SettingsChangedEvent._('number_grouping', switch (grouping) {
        DigitGrouping.southAsian => 'south_asian',
        DigitGrouping.international => 'international',
      });

  /// `crash_reporting`: `on` or `off`.
  factory crashReporting({required bool enabled}) =>
      SettingsChangedEvent._('crash_reporting', enabled ? 'on' : 'off');

  static const _languages = {'en', 'ur'};

  final String setting;
  final String value;

  @override
  String get name => 'settings_changed';

  @override
  Map<String, Object> get properties => {'setting': setting, 'value': value};
}

/// `forced_update_shown`: the forced-update screen, once per app session.
final class ForcedUpdateShownEvent extends AnalyticsEvent {
  const new();

  @override
  String get name => 'forced_update_shown';

  @override
  Map<String, Object> get properties => const {};
}
