import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 2.x contrast ratio between two opaque colors.
double contrast(Color a, Color b) {
  double luminance(Color c) {
    double channel(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) +
        0.7152 * channel(c.g) +
        0.0722 * channel(c.b);
  }

  final la = luminance(a);
  final lb = luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Re-checks the contrast pairs of direction A (PLAN §12.1, §19 Phase 1
/// item 8): text 4.5:1, outlines 3:1, and the ratios PLAN documents.
void main() {
  for (final (name, colors) in [
    ('light', AppColors.light),
    ('dark', AppColors.dark),
  ]) {
    group('A $name', () {
      test('text on surface reaches 4.5:1', () {
        for (final (token, color) in [
          ('onSurface', colors.onSurface),
          ('onSurfaceVariant', colors.onSurfaceVariant),
          ('primary', colors.primary),
          ('income', colors.income),
          ('expense', colors.expense),
          ('warning', colors.warning),
          ('error', colors.error),
        ]) {
          expect(
            contrast(color, colors.surface),
            greaterThanOrEqualTo(4.5),
            reason: token,
          );
        }
      });

      test('text on background and containers reaches 4.5:1', () {
        expect(contrast(colors.onSurface, colors.background), greaterThan(4.5));
        expect(contrast(colors.onPrimary, colors.primary), greaterThan(4.5));
        expect(
          contrast(colors.onPrimaryContainer, colors.primaryContainer),
          greaterThan(4.5),
        );
        for (final color in [colors.income, colors.expense]) {
          expect(
            contrast(color, colors.surfaceContainer),
            greaterThanOrEqualTo(4.5),
          );
        }
      });

      test('the outline reaches 3:1', () {
        expect(contrast(colors.outline, colors.surface), greaterThan(3));
      });
    });
  }

  test('the ratios match PLAN §12.1', () {
    const light = AppColors.light;
    const dark = AppColors.dark;
    final documented = <(String, double, double)>[
      ('light onSurface', contrast(light.onSurface, light.surface), 16.7),
      (
        'light onSurfaceVariant',
        contrast(light.onSurfaceVariant, light.surface),
        7.2,
      ),
      ('light outline', contrast(light.outline, light.surface), 4.4),
      ('light primary', contrast(light.primary, light.surface), 6.4),
      (
        'light onPrimaryContainer',
        contrast(light.onPrimaryContainer, light.primaryContainer),
        13.6,
      ),
      ('light income', contrast(light.income, light.surface), 5.4),
      ('light expense', contrast(light.expense, light.surface), 6.7),
      ('light warning', contrast(light.warning, light.surface), 5.9),
      ('light error', contrast(light.error, light.surface), 6.5),
      ('dark onSurface', contrast(dark.onSurface, dark.surface), 13.8),
      (
        'dark onSurfaceVariant',
        contrast(dark.onSurfaceVariant, dark.surface),
        8.2,
      ),
      ('dark outline', contrast(dark.outline, dark.surface), 5.6),
      ('dark primary', contrast(dark.primary, dark.surface), 9.8),
      ('dark onPrimary', contrast(dark.onPrimary, dark.primary), 7.3),
      (
        'dark onPrimaryContainer',
        contrast(dark.onPrimaryContainer, dark.primaryContainer),
        7.5,
      ),
      ('dark income', contrast(dark.income, dark.surface), 9.9),
      ('dark expense', contrast(dark.expense, dark.surface), 9.0),
      ('dark warning', contrast(dark.warning, dark.surface), 10.4),
      ('dark error', contrast(dark.error, dark.surface), 10.2),
    ];
    for (final (name, measured, plan) in documented) {
      expect(measured, closeTo(plan, 0.06), reason: name);
    }
  });
}
