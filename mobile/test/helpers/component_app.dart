import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Pumps [child] in the Sukoon theme, in English or Urdu, at [textScale] times
/// the default text size.
Future<void> pumpComponent(
  WidgetTester tester,
  Widget child, {
  bool urdu = false,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  final locale = urdu ? AppLocales.urdu : AppLocales.english;
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      locale: locale,
      supportedLocales: AppLocales.supported,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: buildAppTheme(
        brightness: brightness,
        languageCode: locale.languageCode,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}
