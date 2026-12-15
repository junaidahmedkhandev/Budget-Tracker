import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/database_key_record.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/core/l10n/generated/app_localizations.dart';
import 'package:kitaab/features/app_start/application/set_aside_data.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_set_aside_data.dart';

/// The startup error screen (ADR-0002, owner, Phase 1): Try again, and start
/// fresh only after as many failed retries as the reason calls for, with a
/// confirmation. Never automatic.
StartupFailure databaseFailure(DatabaseUnavailableReason reason) =>
    StartupFailure.of(DatabaseUnavailable(reason), StartupStage.database);

final appStartFailure = StartupFailure.of(
  const FormatException('x'),
  StartupStage.appInfo,
);

void main() {
  late int retries;
  late int startFresh;
  late int signInToRestore;
  late StartupFailure? retryResult;
  late FakeSetAsideData setAside;

  setUp(() {
    retries = 0;
    startFresh = 0;
    signInToRestore = 0;
    setAside = FakeSetAsideData();
    retryResult = databaseFailure(DatabaseUnavailableReason.keyUnreadable);
  });

  Future<void> pump(WidgetTester tester, {StartupFailure? failure}) async {
    await tester.pumpWidget(
      DatabaseErrorApp(
        failure:
            failure ?? databaseFailure(DatabaseUnavailableReason.keyUnreadable),
        onRetry: () async {
          retries++;
          return retryResult;
        },
        onStartFresh: () async {
          startFresh++;
          return null;
        },
        onSignInToRestore: () async {
          signInToRestore++;
          return null;
        },
        setAside: setAside,
      ),
    );
    await tester.pumpAndSettle();
  }

  final retryButton = find.byKey(const Key('databaseError.retry'));
  final startFreshButton = find.byKey(const Key('databaseError.startFresh'));

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> failRetries(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tapAndSettle(tester, retryButton);
    }
  }

  testWidgets('shows the error with Try again, and no start fresh yet', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text("Your data can't be opened right now"), findsOneWidget);
    expect(find.textContaining('secure storage'), findsOneWidget);
    expect(retryButton, findsOneWidget);
    expect(startFreshButton, findsNothing);
  });

  testWidgets('shows no DEBUG banner', (tester) async {
    await pump(tester);

    expect(find.byType(CheckedModeBanner), findsNothing);
  });

  testWidgets('Try again runs the retry and says when it still fails', (
    tester,
  ) async {
    await pump(tester);

    await tapAndSettle(tester, retryButton);

    expect(retries, 1);
    expect(find.text("Still can't open it."), findsOneWidget);
    expect(startFreshButton, findsNothing);
  });

  testWidgets('start fresh appears only after retries keep failing', (
    tester,
  ) async {
    await pump(tester);

    await failRetries(tester, 1);
    expect(startFreshButton, findsNothing);
    await failRetries(tester, 1);

    expect(startFreshButton, findsOneWidget);
    expect(startFresh, 0, reason: 'never automatic');
  });

  testWidgets('a temporary failure says to restart the phone, and waits for 3 '
      'failed retries', (tester) async {
    retryResult = databaseFailure(DatabaseUnavailableReason.temporary);
    await pump(
      tester,
      failure: databaseFailure(DatabaseUnavailableReason.temporary),
    );

    expect(find.textContaining('restart the phone'), findsOneWidget);
    expect(find.textContaining('storage is full'), findsNothing);
    await failRetries(tester, 2);
    expect(startFreshButton, findsNothing);
    await failRetries(tester, 1);
    expect(startFreshButton, findsOneWidget);
  });

  testWidgets('a full disk says to free up space, and never offers start '
      'fresh', (tester) async {
    retryResult = databaseFailure(DatabaseUnavailableReason.diskFull);
    await pump(
      tester,
      failure: databaseFailure(DatabaseUnavailableReason.diskFull),
    );

    expect(find.textContaining('Free up some space'), findsOneWidget);
    await failRetries(tester, 6);
    expect(startFreshButton, findsNothing);
  });

  testWidgets('an unexpected failure says to update the app, and never '
      'offers start fresh', (tester) async {
    retryResult = databaseFailure(DatabaseUnavailableReason.unexpected);
    await pump(
      tester,
      failure: databaseFailure(DatabaseUnavailableReason.unexpected),
    );

    expect(find.textContaining('from Google Play'), findsOneWidget);
    await failRetries(tester, 6);
    expect(startFreshButton, findsNothing);
  });

  testWidgets('a damaged file offers start fresh at once, next to Try '
      'again', (tester) async {
    await pump(
      tester,
      failure: databaseFailure(DatabaseUnavailableReason.fileDamaged),
    );

    expect(find.textContaining('looks damaged'), findsOneWidget);
    expect(retryButton, findsOneWidget);
    expect(startFreshButton, findsOneWidget);
  });

  testWidgets('the screen follows the latest failure', (tester) async {
    retryResult = databaseFailure(DatabaseUnavailableReason.fileDamaged);
    await pump(tester);

    await tapAndSettle(tester, retryButton);

    expect(find.textContaining('looks damaged'), findsOneWidget);
    expect(startFreshButton, findsOneWidget);
  });

  testWidgets('a failure outside the data offers Try again only, however '
      'often it fails', (tester) async {
    retryResult = appStartFailure;
    await pump(tester, failure: appStartFailure);

    expect(find.text("The app couldn't start"), findsOneWidget);
    await failRetries(tester, 6);

    expect(find.text("It still couldn't start."), findsOneWidget);
    expect(startFreshButton, findsNothing);
  });

  testWidgets('cancelling the confirmation keeps the data', (tester) async {
    await pump(tester);
    await failRetries(tester, 2);

    await tapAndSettle(tester, startFreshButton);
    expect(find.text('Set your data aside and start fresh?'), findsOneWidget);
    // Only what's true after every reason: after keyMismatch, keyDamaged or a
    // damaged key record, the key that opens the data may be gone.
    expect(
      find.text(
        "The app will start empty, and you won't see your current data in "
        'it. That data stays on this phone, set aside and not deleted. '
        'Uninstalling the app or clearing its storage deletes it.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('needed to open it'), findsNothing);
    await tapAndSettle(
      tester,
      find.byKey(const Key('databaseError.cancelStartFresh')),
    );

    expect(startFresh, 0);
  });

  testWidgets('confirming sets the data aside and starts fresh', (
    tester,
  ) async {
    await pump(tester);
    await failRetries(tester, 2);

    await tapAndSettle(tester, startFreshButton);
    await tapAndSettle(
      tester,
      find.byKey(const Key('databaseError.confirmStartFresh')),
    );

    expect(startFresh, 1);
  });

  testWidgets('a successful retry shows no error message', (tester) async {
    retryResult = null;
    await pump(tester);

    await tapAndSettle(tester, retryButton);

    expect(retries, 1);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('follows the phone language: Urdu, right to left', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ur', 'PK')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await pump(tester);

    expect(find.text('آپ کا ڈیٹا ابھی نہیں کھل سکا'), findsOneWidget);
    expect(Directionality.of(tester.element(retryButton)), TextDirection.rtl);
  });

  group('Set aside and sign in (2C)', () {
    final button = find.byKey(const Key('databaseError.signInToRestore'));

    for (final reason in DatabaseUnavailableReason.values) {
      final offered = reason != DatabaseUnavailableReason.diskFull;
      testWidgets('${offered ? 'is' : 'is not'} offered for ${reason.name}, '
          'from the start', (tester) async {
        await pump(tester, failure: databaseFailure(reason));

        expect(button, offered ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('is not offered for a failure outside the data', (
      tester,
    ) async {
      await pump(tester, failure: appStartFailure);

      expect(button, findsNothing);
    });

    testWidgets('asks first, and cancelling changes nothing', (tester) async {
      await pump(tester);
      await tapAndSettle(tester, button);

      expect(find.text('Set your data aside and sign in?'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(const Key('databaseError.cancelStartFresh')),
      );
      expect(signInToRestore, 0);

      await tapAndSettle(tester, button);
      await tapAndSettle(
        tester,
        find.byKey(const Key('databaseError.confirmSignInToRestore')),
      );
      expect(signInToRestore, 1);
      expect(startFresh, 0);
    });

    testWidgets('says what it does, with the words of its confirmation, in '
        'English and Urdu (owner, push 6b review)', (tester) async {
      await pump(tester);
      expect(
        find.descendant(
          of: button,
          matching: find.text('Set aside and sign in'),
        ),
        findsOneWidget,
      );

      await tapAndSettle(tester, button);
      expect(
        find.descendant(
          of: find.byKey(const Key('databaseError.confirmSignInToRestore')),
          matching: find.text('Set aside and sign in'),
        ),
        findsOneWidget,
      );

      for (final locale in const [Locale('en'), Locale('ur')]) {
        final l10n = lookupAppLocalizations(locale);
        expect(
          l10n.databaseErrorSignInToRestore,
          l10n.signInToRestoreConfirm,
          reason: locale.languageCode,
        );
      }
      expect(
        lookupAppLocalizations(const Locale('ur')).databaseErrorSignInToRestore,
        'الگ رکھیں اور سائن اِن کریں',
      );
    });
  });

  group('set-aside data (2C)', () {
    final button = find.byKey(const Key('databaseError.setAside'));
    final keyed = SetAsideFile(
      file: 'kitaab.db.set-aside-a',
      reason: SetAsideReason.startFresh,
      at: DateTime.utc(2026, 12, 1, 9, 30),
      bytes: 2 * 1024 * 1024 + 400 * 1024,
      hasKey: true,
    );
    const keyless = SetAsideFile(
      file: 'kitaab.db.unreadable-1',
      reason: SetAsideReason.legacy,
      at: null,
      bytes: 1500,
      hasKey: false,
    );

    testWidgets('is offered only when something is set aside', (tester) async {
      await pump(tester);
      expect(button, findsNothing);

      // A new screen: the one above keeps its state when pumped again.
      await tester.pumpWidget(const SizedBox());
      setAside = FakeSetAsideData([keyed]);
      await pump(tester);
      expect(button, findsOneWidget);
    });

    testWidgets('a listing that fails hides it', (tester) async {
      setAside = FakeSetAsideData([keyed])..failure = Exception('damaged');
      await pump(tester);

      expect(button, findsNothing);
    });

    testWidgets('lists each file with when, why and its size; a file without '
        'a key can only be deleted', (tester) async {
      setAside = FakeSetAsideData([keyed, keyless]);
      await pump(tester);
      await tapAndSettle(tester, button);

      expect(find.text("When it couldn't be opened"), findsOneWidget);
      expect(find.text('By an earlier version of the app'), findsOneWidget);
      expect(find.text('Set aside (date unknown)'), findsOneWidget);
      expect(find.text('Size: \u20662.4 MB\u2069'), findsOneWidget);
      expect(find.text('Size: \u20662 KB\u2069'), findsOneWidget);
      expect(find.byKey(const Key('setAside.0.restore')), findsOneWidget);
      expect(find.byKey(const Key('setAside.1.restore')), findsNothing);
      expect(find.byKey(const Key('setAside.1.noKey')), findsOneWidget);
    });

    testWidgets('delete asks first, then the file is gone and so is the '
        'button', (tester) async {
      setAside = FakeSetAsideData([keyed]);
      await pump(tester);
      await tapAndSettle(tester, button);

      await tapAndSettle(tester, find.byKey(const Key('setAside.0.delete')));
      expect(find.text('Delete this data for good?'), findsOneWidget);
      expect(find.textContaining('with the key that opens it'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('setAside.cancel')));
      expect(setAside.deletedFiles, isEmpty);

      await tapAndSettle(tester, find.byKey(const Key('setAside.0.delete')));
      await tapAndSettle(
        tester,
        find.byKey(const Key('setAside.confirmDelete')),
      );
      expect(setAside.deletedFiles, [keyed.file]);
      expect(find.byKey(const Key('setAside.empty')), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(button, findsNothing);
    });

    testWidgets('the delete question names no key when there is none', (
      tester,
    ) async {
      setAside = FakeSetAsideData([keyless]);
      await pump(tester);
      await tapAndSettle(tester, button);

      await tapAndSettle(tester, find.byKey(const Key('setAside.0.delete')));
      expect(
        find.text(
          "It's deleted from this phone. It can't be restored afterwards.",
        ),
        findsOneWidget,
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('setAside.confirmDelete')),
      );
      expect(setAside.deletedFiles, [keyless.file]);
    });

    testWidgets('a refused restore says why and changes nothing', (
      tester,
    ) async {
      setAside = FakeSetAsideData([keyed])
        ..restoreOutcome = const RestoreRefused(
          SetAsideRestoreProblem.keyDoesNotOpen,
        );
      await pump(tester);
      await tapAndSettle(tester, button);

      await tapAndSettle(tester, find.byKey(const Key('setAside.0.restore')));
      expect(find.text('Restore this data?'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(const Key('setAside.confirmRestore')),
      );

      expect(setAside.restored, [keyed.file]);
      expect(
        find.text("This data can't be restored on this phone."),
        findsOneWidget,
      );
    });

    testWidgets('an unreadable key says to try again later', (tester) async {
      setAside = FakeSetAsideData([keyed])
        ..restoreOutcome = const RestoreRefused(
          SetAsideRestoreProblem.keyUnreadable,
        );
      await pump(tester);
      await tapAndSettle(tester, button);
      await tapAndSettle(tester, find.byKey(const Key('setAside.0.restore')));
      await tapAndSettle(
        tester,
        find.byKey(const Key('setAside.confirmRestore')),
      );

      expect(find.textContaining('Try again later'), findsOneWidget);
    });

    testWidgets('a restore the app cannot start on goes back to the error '
        'screen, which shows the new reason', (tester) async {
      setAside = FakeSetAsideData([keyed])
        ..restoreOutcome = RestoreFailed(
          databaseFailure(DatabaseUnavailableReason.diskFull),
        );
      await pump(tester);
      await tapAndSettle(tester, button);
      await tapAndSettle(tester, find.byKey(const Key('setAside.0.restore')));
      await tapAndSettle(
        tester,
        find.byKey(const Key('setAside.confirmRestore')),
      );

      expect(retryButton, findsOneWidget);
      expect(find.textContaining('Free up some space'), findsOneWidget);
    });

    testWidgets('the manager is in Urdu, right to left', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('ur', 'PK')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      setAside = FakeSetAsideData([keyed]);
      await pump(tester);
      await tapAndSettle(tester, button);

      expect(find.text('الگ رکھا گیا ڈیٹا'), findsOneWidget);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('setAside.0.restore'))),
        ),
        TextDirection.rtl,
      );
    });
  });
}
