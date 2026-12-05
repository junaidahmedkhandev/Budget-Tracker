import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/db/encrypted_database.dart';
import 'package:kitaab/features/app_start/application/startup_failure.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';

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
  late StartupFailure? retryResult;

  setUp(() {
    retries = 0;
    startFresh = 0;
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

    expect(find.textContaining('Play Store'), findsOneWidget);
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
}
