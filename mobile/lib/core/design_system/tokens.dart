import 'package:material_ui/material_ui.dart';

/// Direction A, Sukoon (ADR-0025): the color tokens from PLAN §12.1, "A light"
/// and "A dark". Ratios against `surface` are re-checked by
/// test/core/design_system/contrast_test.dart.
@immutable
final class AppColors extends ThemeExtension<AppColors> {
  const new({
    required this.background,
    required this.surface,
    required this.surfaceContainer,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.income,
    required this.expense,
    required this.warning,
    required this.error,
  });

  static const light = AppColors(
    background: Color(0xFFFAFAF7),
    surface: Color(0xFFFFFFFF),
    surfaceContainer: Color(0xFFF1F3EF),
    onSurface: Color(0xFF1B1F1E),
    onSurfaceVariant: Color(0xFF4F5A57),
    outline: Color(0xFF6F7A77),
    primary: Color(0xFF0B6B5E),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFCDEBE4),
    onPrimaryContainer: Color(0xFF00201B),
    income: Color(0xFF1E7A3C),
    expense: Color(0xFFA8322D),
    warning: Color(0xFF8A5A00),
    error: Color(0xFFB3261E),
  );

  static const dark = AppColors(
    background: Color(0xFF0F1413),
    surface: Color(0xFF151B1A),
    surfaceContainer: Color(0xFF1C2321),
    onSurface: Color(0xFFE1E6E3),
    onSurfaceVariant: Color(0xFFA9B4B0),
    outline: Color(0xFF8A9591),
    primary: Color(0xFF6FD3C1),
    onPrimary: Color(0xFF00382F),
    primaryContainer: Color(0xFF0F4F45),
    onPrimaryContainer: Color(0xFFCDEBE4),
    income: Color(0xFF7BD68E),
    expense: Color(0xFFF2A7A0),
    warning: Color(0xFFF0C06A),
    error: Color(0xFFF2B8B5),
  );

  final Color background;
  final Color surface;
  final Color surfaceContainer;
  final Color onSurface;

  /// Muted text, and transfers (with a ⇄ icon).
  final Color onSurfaceVariant;
  final Color outline;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// Income: always with a + sign and an icon, never color alone.
  final Color income;

  /// Expense: always with a − sign and an icon, never color alone.
  final Color expense;
  final Color warning;
  final Color error;

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) => t < 0.5 ? this : other ?? this;
}

/// The 4-point spacing scale (PLAN §12.3).
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 40;
  static const double giant = 48;
  static const double max = 64;

  /// Side margin of every screen.
  static const double gutter = lg;

  /// Minimum list row height.
  static const double rowHeight = 56;

  /// Minimum touch target (both sides).
  static const double touchTarget = 48;
}

/// Corner radii (PLAN §12.3). Sukoon: cards md, sheets lg.
abstract final class AppRadius {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;

  static const card = BorderRadius.all(Radius.circular(md));
  static const sheet = BorderRadius.vertical(top: Radius.circular(lg));
}

/// Motion (PLAN §12.3). With the system's reduce-motion setting on,
/// transitions become instant cross-fades ([AppMotion.duration]).
abstract final class AppMotion {
  static const short = Duration(milliseconds: 120);
  static const medium = Duration(milliseconds: 220);
  static const long = Duration(milliseconds: 320);
  static const Curve standard = Cubic(0.2, 0, 0, 1);

  /// [base], or zero when the user asked for less motion.
  static Duration duration(BuildContext context, Duration base) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : base;
}
