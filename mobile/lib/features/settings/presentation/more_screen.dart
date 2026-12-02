import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/crash/crash_reporting.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// The More tab. Phase 1 has the language and crash-report settings; the
/// complete Settings screen arrives in Phase 6 (F33).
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
          ListTile(
            key: const Key('more.language'),
            leading: const Icon(Icons.language),
            title: Text(l10n.settingsLanguage),
            subtitle: Text(_languageName(l10n, locale)),
            onTap: () => _chooseLanguage(context, ref, locale),
          ),
          SwitchListTile(
            key: const Key('more.crashReports'),
            secondary: const Icon(Icons.bug_report_outlined),
            title: Text(l10n.settingsCrashReports),
            subtitle: Text(l10n.settingsCrashReportsDetail),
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
                  if (locale == current) const Icon(Icons.check),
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
