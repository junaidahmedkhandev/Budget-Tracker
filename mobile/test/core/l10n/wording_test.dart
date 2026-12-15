import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';

/// Wording the owner chose at stop C2.
void main() {
  final urdu = lookupAppLocalizations(AppLocales.urdu);

  test('the store is "Google Play" in both languages', () {
    for (final file in ['l10n/app_en.arb', 'l10n/app_ur.arb']) {
      final texts = File(file).readAsStringSync();
      expect(texts, isNot(contains('Play Store')));
      expect(texts, isNot(contains('پلے اسٹور')));
    }
    expect(
      urdu.databaseErrorBodyUnexpected,
      contains('Google Play سے ایپ اپ ڈیٹ کریں'),
    );
  });

  test('the Urdu delete question names the key only when there is one', () {
    expect(urdu.setAsideDeleteBody, contains('کلید'));
    expect(
      urdu.setAsideDeleteBodyNoKey,
      'یہ اس فون سے حذف ہو جائے گا۔ اس کے بعد یہ بحال نہیں ہو سکے گا۔',
    );
  });
}
