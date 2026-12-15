import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/auth/auth_providers.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/fake_google.dart';

/// What a screen reader says for each item that can be tapped (stop C2: the
/// area behind the re-auth sheet was read as "Scrim").
void main() {
  const close = {'en': 'Close', 'ur': 'بند کریں'};

  List<SemanticsNode> tappable() => find.semantics
      .byPredicate((node) => node.getSemanticsData().hasAction(.tap))
      .evaluate()
      .toList();

  /// Each tappable item's label, or its tooltip when it has no label.
  List<String> labels() => [
    for (final node in tappable())
      switch (node.getSemanticsData()) {
        SemanticsData(label: '', :final tooltip) => tooltip,
        SemanticsData(:final label) => label,
      },
  ];

  void expectNoScrim() {
    for (final node in find.semantics.byPredicate((_) => true).evaluate()) {
      final data = node.getSemanticsData();
      for (final text in [
        data.label,
        data.tooltip,
        data.hint,
        node.hintOverrides?.onTapHint ?? '',
      ]) {
        expect(text.toLowerCase(), isNot(contains('scrim')));
        expect(text, isNot(contains('اسکریم')));
        expect(text, isNot(contains('Bottom Sheet')));
        expect(text, isNot(contains('نیچے کی شیٹ')));
      }
    }
  }

  Future<AccountApp> pumpApp(
    WidgetTester tester,
    String language, {
    bool signedIn = false,
  }) => pumpAccountApp(
    tester,
    signedIn: signedIn,
    size: const Size(400, 1600),
    settings: {SettingsKeys.language: language},
    me: meJson(
      locale: language,
      providers: [
        {
          'provider': 'google',
          'displayName': 'someone@example.com',
          'linkedAt': '2026-12-01T09:00:00Z',
          'inboxProven': true,
        },
      ],
    ),
    overrides: [googleIdTokensProvider.overrideWithValue(FakeGoogleIdTokens())],
  );

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  const signInLabels = {
    'en': [
      'Email',
      'Password',
      'Show password',
      'Sign in',
      'Continue with Google',
      'Forgot password',
      'Create account',
    ],
    'ur': [
      'ای میل',
      'پاس ورڈ',
      'پاس ورڈ دکھائیں',
      'سائن اِن کریں',
      'Google کے ساتھ جاری رکھیں',
      'پاس ورڈ بھول گئے',
      'اکاؤنٹ بنائیں',
    ],
  };
  const sheetLabels = {
    // The handle, the form, then the area behind the sheet.
    'en': [
      'Close',
      'Password',
      'Show password',
      'Confirm',
      'Confirm with Google',
      'Cancel',
      'Close',
    ],
    'ur': [
      'بند کریں',
      'پاس ورڈ',
      'پاس ورڈ دکھائیں',
      'تصدیق کریں',
      'Google سے تصدیق کریں',
      'منسوخ کریں',
      'بند کریں',
    ],
  };

  for (final language in ['en', 'ur']) {
    testWidgets('every tappable item on Sign in is labeled ($language)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpApp(tester, language);
      await app.go(tester, Routes.signIn);

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      // The guideline skips text fields, and takes any text for a label.
      expect(labels(), unorderedEquals(signInLabels[language]!));
      expectNoScrim();
      semantics.dispose();
    });

    testWidgets('every tappable item on the re-auth sheet is labeled '
        '($language)', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpApp(tester, language, signedIn: true);
      await app.go(tester, Routes.deleteAccount);
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(labels(), unorderedEquals(sheetLabels[language]!));
      expectNoScrim();
      semantics.dispose();
    });

    // Only iOS reads the area behind a dialog; Android has the back button.
    testWidgets('the area behind a dialog is "Close" ($language)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = await pumpApp(tester, language, signedIn: true);
      for (final (route, key) in [
        (Routes.account, 'account.signOut'),
        (Routes.settings, 'settings.language'),
      ]) {
        await app.go(tester, route);
        await tapKey(tester, key);
        expect(labels(), contains(close[language]), reason: key);
        expectNoScrim();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
      }
      semantics.dispose();
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }

  test('every app in lib uses the delegates with these labels', () {
    final users = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.contains('generated') &&
            file.readAsStringSync().contains('GlobalMaterialLocalizations'))
          file.uri.pathSegments.last,
    ];
    expect(users, ['app_material_localizations.dart']);
  });
}
