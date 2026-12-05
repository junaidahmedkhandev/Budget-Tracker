import 'package:material_ui/material_ui.dart';

/// Font families (assets/fonts/README.md).
abstract final class AppFonts {
  static const latin = 'Inter';
  static const urdu = 'NotoNastaliqUrdu';

  /// For dense screens if the Nastaliq benchmark says so (ADR-0015).
  static const urduDense = 'NotoNaskhArabic';
}

/// The type scale (PLAN §12.2), in Latin or Urdu form. Urdu uses Nastaliq,
/// one point larger with about 1.9× the line height. Amounts always use
/// Inter with tabular figures, in both languages (Western digits).
@immutable
final class AppTextStyles extends ThemeExtension<AppTextStyles> {
  const new({
    required this.amountDisplay,
    required this.amountLarge,
    required this.amount,
    required this.headline,
    required this.title,
    required this.titleSmall,
    required this.body,
    required this.bodySmall,
    required this.label,
    required this.caption,
  });

  /// Inter for English, Nastaliq for Urdu.
  factory forLanguage(String languageCode) =>
      languageCode == 'ur' ? _urdu : _latin;

  static final _latin = AppTextStyles(
    amountDisplay: _amount(36, 44),
    amountLarge: _amount(28, 36),
    amount: _amount(16, 24),
    headline: _text(AppFonts.latin, 24, 32, 600),
    title: _text(AppFonts.latin, 20, 28, 600),
    titleSmall: _text(AppFonts.latin, 16, 24, 600),
    body: _text(AppFonts.latin, 16, 24, 400),
    bodySmall: _text(AppFonts.latin, 14, 20, 400),
    label: _text(AppFonts.latin, 14, 20, 500),
    caption: _text(AppFonts.latin, 12, 16, 400),
  );

  static final _urdu = AppTextStyles(
    amountDisplay: _amount(36, 44),
    amountLarge: _amount(28, 36),
    amount: _amount(16, 24),
    headline: _text(AppFonts.urdu, 24, 44, 600),
    title: _text(AppFonts.urdu, 20, 38, 600),
    titleSmall: _text(AppFonts.urdu, 17, 32, 600),
    body: _text(AppFonts.urdu, 17, 32, 400),
    bodySmall: _text(AppFonts.urdu, 15, 28, 400),
    label: _text(AppFonts.urdu, 15, 28, 500),
    caption: _text(AppFonts.urdu, 13, 24, 400),
  );

  /// Home total.
  final TextStyle amountDisplay;

  /// Entry screen.
  final TextStyle amountLarge;

  /// Amounts in rows and tiles.
  final TextStyle amount;
  final TextStyle headline;
  final TextStyle title;
  final TextStyle titleSmall;
  final TextStyle body;
  final TextStyle bodySmall;
  final TextStyle label;
  final TextStyle caption;

  static AppTextStyles of(BuildContext context) =>
      Theme.of(context).extension<AppTextStyles>()!;

  /// The matching Material text theme, so Material widgets use the scale.
  TextTheme toTextTheme() => TextTheme(
    headlineSmall: headline,
    titleLarge: title,
    titleMedium: titleSmall,
    titleSmall: label,
    bodyLarge: body,
    bodyMedium: bodySmall,
    bodySmall: caption,
    labelLarge: label,
    labelMedium: caption,
    labelSmall: caption,
  );

  @override
  AppTextStyles copyWith() => this;

  @override
  AppTextStyles lerp(AppTextStyles? other, double t) =>
      t < 0.5 ? this : other ?? this;

  static TextStyle _text(
    String family,
    double size,
    double lineHeight,
    int weight,
  ) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: const [AppFonts.latin, AppFonts.urdu],
    fontSize: size,
    height: lineHeight / size,
    fontWeight: FontWeight.values[weight ~/ 100 - 1],
    fontVariations: [FontVariation.weight(weight.toDouble())],
  );

  static TextStyle _amount(double size, double lineHeight) => _text(
    AppFonts.latin,
    size,
    lineHeight,
    600,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}
