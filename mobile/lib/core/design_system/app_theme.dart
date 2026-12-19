import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/core/design_system/typography.dart';
import 'package:material_ui/material_ui.dart';

/// The Sukoon theme (ADR-0025, PLAN §12) for a brightness and a language.
/// Light mode uses soft shadows; dark mode uses tonal surface steps.
ThemeData buildAppTheme({
  required Brightness brightness,
  required String languageCode,
}) {
  final colors = brightness == Brightness.dark
      ? AppColors.dark
      : AppColors.light;
  final text = AppTextStyles.forLanguage(languageCode);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: colors.primary,
    onPrimary: colors.onPrimary,
    primaryContainer: colors.primaryContainer,
    onPrimaryContainer: colors.onPrimaryContainer,
    secondary: colors.primary,
    onSecondary: colors.onPrimary,
    error: colors.error,
    onError: brightness == Brightness.dark
        ? const Color(0xFF601410)
        : const Color(0xFFFFFFFF),
    surface: colors.surface,
    onSurface: colors.onSurface,
    onSurfaceVariant: colors.onSurfaceVariant,
    surfaceContainer: colors.surfaceContainer,
    outline: colors.outline,
    outlineVariant: colors.surfaceContainer,
  );
  final textTheme = text.toTextTheme().apply(
    bodyColor: colors.onSurface,
    displayColor: colors.onSurface,
  );
  final isDark = brightness == Brightness.dark;

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.background,
    textTheme: textTheme,
    fontFamily: text.body.fontFamily,
    extensions: [colors, text],
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    // The back and close buttons use Lucide like every other icon (PLAN §12),
    // back pointing the way back in either direction.
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (context) => Icon(
        Directionality.of(context) == TextDirection.rtl
            ? LucideIcons.arrow_right
            : LucideIcons.arrow_left,
      ),
      closeButtonIconBuilder: (context) => const Icon(LucideIcons.x),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.background,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: text.title.copyWith(color: colors.onSurface),
    ),
    cardTheme: CardThemeData(
      color: isDark ? colors.surfaceContainer : colors.surface,
      elevation: isDark ? 0 : 1,
      shadowColor: const Color(0x1A000000),
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
      margin: EdgeInsetsDirectional.zero,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: isDark ? colors.surfaceContainer : colors.surface,
      indicatorColor: colors.primaryContainer,
      surfaceTintColor: Colors.transparent,
      // Material's default pairs the selected icon with secondaryContainer;
      // the indicator here is primaryContainer, so its icon is too.
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? colors.onPrimaryContainer
              : colors.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStatePropertyAll(
        text.caption.copyWith(color: colors.onSurface),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(AppSpacing.touchTarget, AppSpacing.touchTarget),
        textStyle: text.label,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(AppSpacing.touchTarget, AppSpacing.touchTarget),
        textStyle: text.label,
        side: BorderSide(color: colors.outline),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(AppSpacing.touchTarget, AppSpacing.touchTarget),
        textStyle: text.label,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainer,
      border: const OutlineInputBorder(borderRadius: AppRadius.card),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.card,
        borderSide: BorderSide(color: colors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.card,
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
      labelStyle: text.body.copyWith(color: colors.onSurfaceVariant),
      helperStyle: text.caption.copyWith(color: colors.onSurfaceVariant),
      errorStyle: text.caption.copyWith(color: colors.error),
    ),
    dividerTheme: DividerThemeData(color: colors.surfaceContainer, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: isDark ? colors.surfaceContainer : colors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
    ),
  );
}
