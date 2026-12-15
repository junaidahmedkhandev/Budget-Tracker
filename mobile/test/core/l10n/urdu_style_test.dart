import 'dart:io';

import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/routes.dart';
import 'package:kitaab/core/design_system/components/app_icon.dart';
import 'package:kitaab/core/l10n/day_and_time.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/account_app.dart';
import '../../helpers/component_app.dart';
import '../../helpers/test_app.dart';

/// Urdu as the owner asked for it (stop C, F8).
void main() {
  test('one word each for delete and confirm, as in the emails', () {
    final texts = File('l10n/app_ur.arb').readAsStringSync();
    expect(texts, isNot(contains('ڈیلیٹ')));
    expect(texts, isNot(contains('کنفرم')));
    expect(texts, contains('حذف'));
    expect(texts, contains('تصدیق'));
  });

  group('a day and time', () {
    Future<String> shown(
      WidgetTester tester, {
      required bool urdu,
      int hour = 14,
    }) async {
      late String text;
      await pumpComponent(
        tester,
        Builder(
          builder: (context) {
            text = dayAndTime(context, DateTime(2026, 12, 15, hour, 5));
            return const SizedBox();
          },
        ),
        urdu: urdu,
      );
      return text;
    }

    testWidgets("in Urdu is intl's own format, with AM and PM in full", (
      tester,
    ) async {
      for (final (hour, time) in [
        (0, '12:05 AM'),
        (9, '9:05 AM'),
        (12, '12:05 PM'),
        (14, '2:05 PM'),
      ]) {
        expect(
          await shown(tester, urdu: true, hour: hour),
          'منگل، 15 دسمبر $time',
        );
      }
    });

    testWidgets('in English is as before', (tester) async {
      expect(await shown(tester, urdu: false), 'Tue, Dec 15, 2:05 PM');
    });
  });

  group('icons with a direction', () {
    bool mirrored(WidgetTester tester, IconData icon) => tester
        .widgetList<Transform>(
          find.ancestor(
            of: find.byIcon(icon).first,
            matching: find.byType(Transform),
          ),
        )
        .any((transform) => transform.transform.entry(0, 0) == -1);

    for (final language in ['en', 'ur']) {
      testWidgets('are mirrored on the 2C screens only in Urdu ($language)', (
        tester,
      ) async {
        final app = await pumpAccountApp(
          tester,
          signedIn: true,
          settings: {SettingsKeys.language: language},
          size: const Size(400, 1600),
          respond: (request) => request.path == '/v1/sessions'
              ? FakeHttpAdapter.json([
                  {
                    'id': 'session-2',
                    'deviceName': 'Other phone',
                    'platform': 'android',
                    'appVersion': '0.1.0',
                    'createdAt': '2026-12-01T09:00:00Z',
                    'lastSeenAt': '2026-12-11T09:00:00Z',
                    'current': false,
                  },
                ])
              : null,
        );
        final urdu = language == 'ur';

        await app.go(tester, Routes.account);
        expect(mirrored(tester, LucideIcons.log_out), urdu);
        expect(mirrored(tester, LucideIcons.clipboard_paste), urdu);
        expect(mirrored(tester, LucideIcons.trash), isFalse);

        await app.go(tester, Routes.sessions);
        expect(mirrored(tester, LucideIcons.log_out), urdu);
        if (urdu) {
          // No comma of ours between the month and the time.
          expect(
            find.textContaining(RegExp(r'دسمبر \d+:\d\d [AP]M$')),
            findsOneWidget,
          );
        }

        await app.go(tester, Routes.pasteLink);
        expect(mirrored(tester, LucideIcons.clipboard_paste), urdu);
      });
    }

    testWidgets('AppIcon leaves the others alone', (tester) async {
      await pumpComponent(tester, const AppIcon(LucideIcons.mail), urdu: true);
      expect(mirrored(tester, LucideIcons.mail), isFalse);
    });
  });
}
