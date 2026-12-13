import 'dart:async';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/config/app_config.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The More tab: Settings (Account, from 2C), the language and crash-report
/// settings; the complete Settings screen arrives in Phase 6 (F33).
class MoreScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = ref.watch(appLocaleProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.navMore)),
      body: ListView(
        children: [
          SettingsTile(
            key: const Key('more.settings'),
            icon: LucideIcons.settings,
            title: l10n.settingsTitle,
            onTap: () => unawaited(context.push(Routes.settings)),
          ),
          SettingsTile(
            key: const Key('more.language'),
            icon: LucideIcons.languages,
            title: l10n.settingsLanguage,
            subtitle: _languageName(l10n, locale),
            onTap: () => _chooseLanguage(context, ref, locale),
          ),
          SettingsSwitchTile(
            key: const Key('more.crashReports'),
            icon: LucideIcons.bug,
            title: l10n.settingsCrashReports,
            subtitle: l10n.settingsCrashReportsDetail,
            value: ref.watch(crashReportingProvider),
            onChanged: (enabled) => ref
                .read(crashReportingProvider.notifier)
                .setEnabled(enabled: enabled),
          ),
          // Dev builds only; not user-facing, so not localized.
          if (ref.watch(appConfigProvider).flavor == Flavor.dev)
            SettingsTile(
              key: const Key('more.gallery'),
              icon: LucideIcons.layout_grid,
              title: 'Component gallery',
              onTap: () => unawaited(context.push(Routes.gallery)),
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

  static String _languageName(AppLocalizations l10n, Locale locale) =>
      locale == AppLocales.urdu ? l10n.languageUrdu : l10n.languageEnglish;
}
