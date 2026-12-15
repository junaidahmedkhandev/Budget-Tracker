import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';

/// Wording the owner chose at stop C2.
void main() {
  final urdu = lookupAppLocalizations(AppLocales.urdu);

  test('the Urdu delete question names the key only when there is one', () {
    expect(urdu.setAsideDeleteBody, contains('کلید'));
    expect(
      urdu.setAsideDeleteBodyNoKey,
      'یہ اس فون سے حذف ہو جائے گا۔ اس کے بعد یہ بحال نہیں ہو سکے گا۔',
    );
  });
}
