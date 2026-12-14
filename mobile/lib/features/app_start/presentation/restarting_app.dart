import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Shown for the moment the app restarts on restored data (2C plan §2.3):
/// the running app is gone and its database closed, and nothing from it is
/// used here, so it follows the phone's language, as the error screen does.
class RestartingApp extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final language = AppLocales.fromDevice(
      WidgetsBinding.instance.platformDispatcher.locale,
    ).languageCode;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => context.l10n.appName,
      supportedLocales: AppLocales.supported,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: buildAppTheme(
        brightness: Brightness.light,
        languageCode: language,
      ),
      darkTheme: buildAppTheme(
        brightness: Brightness.dark,
        languageCode: language,
      ),
      home: const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}
