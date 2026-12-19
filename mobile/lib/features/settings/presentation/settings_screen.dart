import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/analytics/analytics_consent.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/auth/auth_session.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/choices.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/core/l10n/money_labels.dart';
import 'package:kitaab/core/money/money_format.dart';
import 'package:kitaab/core/settings/currencies.dart';
import 'package:kitaab/core/settings/user_settings_providers.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';
import 'package:kitaab/features/account/application/account_profile.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:kitaab/features/onboarding/application/onboarding.dart';
import 'package:material_ui/material_ui.dart';

/// The minimal Settings screen (owner's answer 5): Account, so "Settings,
/// then Account" in the emails matches the app, the data set aside, the
/// language and crash reports (2C plan item 6), the number format and "Help
/// improve the app" (2D). The complete Settings screen
/// comes in Phase 6 (F33).
class SettingsScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final auth = ref.watch(authStatusProvider);
    final profile = ref.watch(accountProfileProvider);
    final locale = ref.watch(appLocaleProvider);
    final grouping =
        ref.watch(userSettingsControllerProvider)?.numberGrouping ??
        DigitGrouping.international;
    // Shown only while something is set aside; a failed listing hides it.
    final setAside = ref.watch(setAsideFilesProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        children: [
          SettingsTile(
            key: const Key('settings.account'),
            icon: LucideIcons.user_round,
            title: l10n.settingsAccount,
            subtitle: switch (auth) {
              SignedIn() when profile != null => ltrIsolate(profile.email),
              SignedIn() || AuthLoading() => null,
              SignedOut() => l10n.accountNotSignedIn,
            },
            onTap: () => unawaited(context.push(Routes.account)),
          ),
          if (setAside.isNotEmpty)
            SettingsTile(
              key: const Key('settings.setAside'),
              icon: LucideIcons.archive,
              title: l10n.setAsideTitle,
              onTap: () => unawaited(context.push(Routes.setAsideData)),
            ),
          SettingsTile(
            key: const Key('settings.language'),
            icon: LucideIcons.languages,
            title: l10n.settingsLanguage,
            subtitle: _languageName(l10n, locale),
            onTap: () => _chooseLanguage(context, ref, locale),
          ),
          SettingsTile(
            key: const Key('settings.numberFormat'),
            icon: LucideIcons.hash,
            title: l10n.numberFormatTitle,
            subtitle: numberGroupingName(l10n, grouping),
            onTap: () => unawaited(_chooseGrouping(context, ref, grouping)),
          ),
          SettingsSwitchTile(
            key: const Key('settings.shareUsage'),
            icon: LucideIcons.chart_column,
            title: l10n.onboardingConsentTitle,
            subtitle: l10n.settingsShareUsage,
            value: ref.watch(analyticsConsentProvider),
            onChanged: (granted) => unawaited(
              ref
                  .read(analyticsConsentProvider.notifier)
                  .choose(granted: granted),
            ),
          ),
          SettingsSwitchTile(
            key: const Key('settings.crashReports'),
            icon: LucideIcons.bug,
            title: l10n.settingsCrashReports,
            subtitle: l10n.settingsCrashReportsDetail,
            value: ref.watch(crashReportingProvider),
            onChanged: (enabled) => ref
                .read(crashReportingProvider.notifier)
                .setEnabled(enabled: enabled),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseLanguage(
    BuildContext context,
    WidgetRef ref,
    Locale current,
  ) async {
    final l10n = context.l10n;
    final chosen = await showDialog<Locale>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.settingsLanguage),
        children: [
          for (final locale in AppLocales.supported)
            SimpleDialogOption(
              key: Key('language.${locale.languageCode}'),
              onPressed: () => Navigator.of(context).pop(locale),
              child: Row(
                children: [
                  Expanded(child: Text(_languageName(l10n, locale))),
                  if (locale == current) const Icon(LucideIcons.check),
                ],
              ),
            ),
        ],
      ),
    );
    if (chosen != null) {
      ref.read(appLocaleProvider.notifier).select(chosen);
    }
  }

  Future<void> _chooseGrouping(
    BuildContext context,
    WidgetRef ref,
    DigitGrouping current,
  ) async {
    final l10n = context.l10n;
    final currency = (await ref.read(currencyTableProvider.future))
        .get(ref.read(chosenCurrencyProvider));
    if (!context.mounted) {
      return;
    }
    final chosen = await showDialog<DigitGrouping>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.numberFormatTitle),
        children: [
          for (final grouping in [
            DigitGrouping.southAsian,
            DigitGrouping.international,
          ])
            ChoiceTile(
              key: Key('grouping.${grouping.name}'),
              title: numberGroupingName(l10n, grouping),
              subtitle: numberFormatSample(context, currency, grouping),
              selected: grouping == current,
              onTap: () => Navigator.of(context).pop(grouping),
            ),
        ],
      ),
    );
    if (chosen != null && chosen != current) {
      await ref
          .read(userSettingsControllerProvider.notifier)
          .setNumberGrouping(chosen);
    }
  }

  static String _languageName(AppLocalizations l10n, Locale locale) =>
      locale == AppLocales.urdu ? l10n.languageUrdu : l10n.languageEnglish;
}
