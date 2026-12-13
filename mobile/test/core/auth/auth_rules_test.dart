import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/auth/device_name.dart';
import 'package:kitaab/core/auth/password_rule.dart';
import 'package:kitaab/core/errors/domain_rule_exception.dart';

/// The rules beyond the shared vectors (auth/device_name.json,
/// auth/password_policy.json): what JSON can't carry, and the fallbacks.
void main() {
  group('the device name', () {
    test('lone surrogates are removed', () {
      expect(DeviceName.clean('Pho\ud800ne\udc00'), 'Phone');
      expect(DeviceName.clean('\udc00\ud800'), isNull);
    });

    test('a pair of surrogates (an emoji) is kept', () {
      expect(DeviceName.clean('Phone \u{1F4F1}'), 'Phone \u{1F4F1}');
    });

    test('the user name comes first, then maker and model, then the '
        'platform', () {
      expect(
        DeviceName.choose(
          userName: ' Ali’s phone ',
          manufacturer: 'Xiaomi',
          model: 'Redmi Note 11',
          fallback: 'android',
        ),
        'Ali’s phone',
      );
      expect(
        DeviceName.choose(
          userName: '\u200b',
          manufacturer: 'Xiaomi',
          model: 'Redmi Note 11',
          fallback: 'android',
        ),
        'Xiaomi Redmi Note 11',
      );
      expect(
        DeviceName.choose(
          userName: null,
          manufacturer: 'Xiaomi',
          model: 'xiaomi 13T',
          fallback: 'android',
        ),
        'xiaomi 13T',
      );
      expect(
        DeviceName.choose(
          userName: null,
          manufacturer: ' ',
          model: 'Pixel 8',
          fallback: 'android',
        ),
        'Pixel 8',
      );
      expect(
        DeviceName.choose(
          userName: null,
          manufacturer: '',
          model: '\u200e',
          fallback: 'android',
        ),
        'android',
      );
      expect(
        DeviceName.choose(
          userName: null,
          manufacturer: '',
          model: '',
          fallback: '\u200e',
        ),
        'Android',
      );
    });

    test('the retry name keeps printable ASCII only', () {
      expect(
        DeviceName.asciiOnly(
          'Redmi \u{1FAE8} Note\u00a011',
          fallback: 'android',
        ),
        'Redmi Note11',
      );
      expect(DeviceName.asciiOnly('علی', fallback: 'android'), 'android');
    });

    test('the removed table is sorted and holds the bidi controls', () {
      for (final ranges in DeviceName.removedRanges.values) {
        for (var i = 0; i < ranges.length; i++) {
          expect(ranges[i].$1, lessThanOrEqualTo(ranges[i].$2));
          if (i > 0) {
            expect(ranges[i - 1].$2, lessThan(ranges[i].$1));
          }
        }
      }
      for (final rune in [0x200d, 0x200c, 0x202e, 0x2066, 0xfeff, 0x2028]) {
        expect(DeviceName.isRemoved(rune), isTrue, reason: '$rune');
      }
      for (final rune in [0x20, 0x41, 0x0639, 0x1F4F1, 0x00a0]) {
        expect(DeviceName.isRemoved(rune), isFalse, reason: '$rune');
      }
    });
  });

  group('the password rule', () {
    test('a lone surrogate is password_invalid', () {
      expect(
        () => PasswordRule.check('abcdefghij\ud800'),
        throwsA(
          isA<DomainRuleException>().having(
            (e) => e.code,
            'code',
            'password_invalid',
          ),
        ),
      );
    });

    test('more than 512 UTF-16 units is too long before normalizing', () {
      expect(PasswordRule.problem('a' * 513), 'password_too_long');
      expect(PasswordRule.problem('ﷺ' * 7), isNull);
    });

    test('problem() gives the code or null', () {
      expect(PasswordRule.problem('short'), 'password_too_short');
      expect(PasswordRule.problem('long enough'), isNull);
    });

    test('its errors print the code, never the password', () {
      try {
        PasswordRule.check('secretpw');
        fail('expected a rule error');
      } on DomainRuleException catch (error) {
        expect('$error', isNot(contains('secretpw')));
      }
    });

    test('counts what the rule counts, for the live hint', () {
      expect(PasswordRule.count(''), 0);
      expect(PasswordRule.count('abc'), 3);
      // One code point outside the BMP is one, not two UTF-16 units.
      expect(PasswordRule.count('a\u{1F600}'), 2);
      // NFKC: the "ﬁ" ligature counts as the two letters it stands for.
      expect(PasswordRule.count('\uFB01'), 2);
      // Text NFKC can't take is counted raw.
      expect(PasswordRule.count('a\uD800'), 2);
      final huge = 'x' * (PasswordRule.maxRawLength + 1);
      expect(PasswordRule.count(huge), huge.length);
    });
  });
}
