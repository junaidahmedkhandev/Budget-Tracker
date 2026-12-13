import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/features/account/application/email_link.dart';

void main() {
  const userId = '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b';
  const token = 'Ab_9-zZ0';

  group('EmailLink.fromUri', () {
    test('reads each page with its user and token', () {
      for (final page in EmailLinkPage.values) {
        for (final scheme in ['http', 'https']) {
          final link = EmailLink.fromUri(
            Uri.parse(
              '$scheme://localhost:8080/${page.path}#u=$userId&t=$token',
            ),
          );

          expect(link?.page, page, reason: '$scheme ${page.path}');
          expect(link?.userId, userId);
          expect(link?.token, token);
          expect(link?.pasted, isFalse);
        }
      }
    });

    test('accepts a trailing slash and an upper-case user ID', () {
      final link = EmailLink.fromUri(
        Uri.parse(
          'https://kitaab.app/verify-email/#u=${userId.toUpperCase()}&t=$token',
        ),
      );

      expect(link?.page, EmailLinkPage.verifyEmail);
      expect(link?.userId, userId.toUpperCase());
    });

    test('refuses anything that is not a whole link', () {
      final refused = [
        'https://kitaab.app/verify-email',
        'https://kitaab.app/verify-email#u=$userId',
        'https://kitaab.app/verify-email#t=$token',
        'https://kitaab.app/verify-email?u=$userId&t=$token',
        'https://kitaab.app/verify-email#u=not-a-uuid&t=$token',
        'https://kitaab.app/verify-email#u=$userId&t=',
        'https://kitaab.app/verify-email#u=$userId&t=a.b',
        'https://kitaab.app/verify-email#u=$userId&t=a%20b',
        'https://kitaab.app/verify-email#u=$userId&t=${'a' * 1025}',
        'https://kitaab.app/delete-account#u=$userId&t=$token',
        'https://kitaab.app/x/verify-email#u=$userId&t=$token',
        'kitaab://verify-email#u=$userId&t=$token',
        'ftp://kitaab.app/verify-email#u=$userId&t=$token',
        '/verify-email#u=$userId&t=$token',
      ];
      for (final text in refused) {
        expect(EmailLink.fromUri(Uri.parse(text)), isNull, reason: text);
      }
    });

    test('never prints its token or user', () {
      final link = EmailLink.fromUri(
        Uri.parse('https://kitaab.app/reset-password#u=$userId&t=$token'),
      )!;

      expect('$link', 'EmailLink(reset-password)');
    });
  });

  group('EmailLink.fromLocation', () {
    test('takes the whole URL and the path-only form alike', () {
      for (final location in [
        'http://localhost:8080/reset-password#u=$userId&t=$token',
        'https://kitaab.app/reset-password#u=$userId&t=$token',
        '/reset-password#u=$userId&t=$token',
        '/reset-password/#u=$userId&t=$token',
      ]) {
        final link = EmailLink.fromLocation(Uri.parse(location));

        expect(link?.page, EmailLinkPage.resetPassword, reason: location);
        expect(link?.userId, userId, reason: location);
        expect(link?.token, token, reason: location);
        expect(link?.pasted, isFalse);
      }
    });

    test('keeps the same checks on the path-only form', () {
      for (final location in [
        '/reset-password',
        '/reset-password#u=$userId',
        '/reset-password#t=$token',
        '/reset-password?u=$userId&t=$token',
        '/reset-password#u=not-a-uuid&t=$token',
        '/reset-password#u=$userId&t=a.b',
        '/reset-password#u=$userId&t=${'a' * 1025}',
        '/delete-account#u=$userId&t=$token',
        '/more/reset-password#u=$userId&t=$token',
        'reset-password#u=$userId&t=$token',
        '//evil.example/reset-password#u=$userId&t=$token',
        'kitaab:/reset-password#u=$userId&t=$token',
        'ftp://kitaab.app/reset-password#u=$userId&t=$token',
        'http:/reset-password#u=$userId&t=$token',
      ]) {
        expect(
          EmailLink.fromLocation(Uri.parse(location)),
          isNull,
          reason: location,
        );
      }
    });
  });

  group('EmailLink.fromPastedText', () {
    const url = 'http://localhost:8080/reset-password#u=$userId&t=$token';

    test('takes a pasted link, with spaces or angle brackets around it', () {
      for (final text in [url, '  $url\n', '<$url>', ' < $url > ']) {
        final link = EmailLink.fromPastedText(text);

        expect(link?.page, EmailLinkPage.resetPassword, reason: text);
        expect(link?.token, token);
        expect(link?.pasted, isTrue);
      }
    });

    test('refuses text that is not one link', () {
      for (final text in [
        '',
        '   ',
        'hello',
        '$url and more',
        'see $url',
        'http://local host/reset-password#u=$userId&t=$token',
        // Pasted text must be the whole link.
        '/reset-password#u=$userId&t=$token',
      ]) {
        expect(EmailLink.fromPastedText(text), isNull, reason: text);
      }
    });
  });

  group('EmailLinkPage.ofPath', () {
    test('matches one segment only', () {
      expect(EmailLinkPage.ofPath('/verify-email'), EmailLinkPage.verifyEmail);
      expect(EmailLinkPage.ofPath('restore-account/'), isNotNull);
      expect(EmailLinkPage.ofPath('/'), isNull);
      expect(EmailLinkPage.ofPath('/more/verify-email'), isNull);
      expect(EmailLinkPage.ofPath('/sign-in'), isNull);
      expect(EmailLinkPage.revertEmail.route, '/revert-email');
    });
  });

  group('PendingEmailLink', () {
    final link = EmailLink.fromUri(
      Uri.parse('https://kitaab.app/confirm-email#u=$userId&t=$token'),
    );

    test('gives its link once, to its own page', () {
      final pending = PendingEmailLink()..link = link;

      expect(pending.take(EmailLinkPage.confirmEmail), same(link));
      expect(pending.take(EmailLinkPage.confirmEmail), isNull);
    });

    test('drops its link when another page asks', () {
      final pending = PendingEmailLink()..link = link;

      expect(pending.take(EmailLinkPage.verifyEmail), isNull);
      expect(pending.take(EmailLinkPage.confirmEmail), isNull);
    });
  });

  group('captureEmailLink', () {
    test('keeps the link and leaves the bare path', () {
      final pending = PendingEmailLink();

      final to = captureEmailLink(
        Uri.parse('http://localhost:8080/verify-email#u=$userId&t=$token'),
        pending,
      );

      expect(to, '/verify-email');
      expect(pending.take(EmailLinkPage.verifyEmail)?.token, token);
    });

    test('keeps a path-only link, as older embeddings send it', () {
      final pending = PendingEmailLink();

      final to = captureEmailLink(
        Uri.parse('/reset-password#u=$userId&t=$token'),
        pending,
      );

      expect(to, '/reset-password');
      expect(pending.take(EmailLinkPage.resetPassword)?.token, token);
    });

    test('removes a path-only link with its fragment or query too', () {
      for (final location in [
        '/reset-password#u=$userId&t=$token',
        '/reset-password?u=$userId&t=$token',
        '/reset-password/',
      ]) {
        final pending = PendingEmailLink();

        expect(
          captureEmailLink(Uri.parse(location), pending),
          '/reset-password',
          reason: location,
        );
      }
    });

    test('a damaged link still leaves its path, with nothing kept', () {
      final pending = PendingEmailLink()
        ..link = EmailLink.fromUri(
          Uri.parse('https://kitaab.app/verify-email#u=$userId&t=old'),
        );

      final to = captureEmailLink(
        Uri.parse('https://kitaab.app/verify-email#u=$userId'),
        pending,
      );

      expect(to, '/verify-email');
      expect(pending.take(EmailLinkPage.verifyEmail), isNull);
    });

    test('lets every other location through', () {
      final pending = PendingEmailLink();

      for (final location in ['/verify-email', '/', '/more', '/sign-in']) {
        expect(
          captureEmailLink(Uri.parse(location), pending),
          isNull,
          reason: location,
        );
      }
    });
  });
}
