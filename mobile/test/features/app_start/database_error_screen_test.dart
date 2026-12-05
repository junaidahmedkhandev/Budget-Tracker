import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/features/app_start/presentation/database_error_screen.dart';
import 'package:material_ui/material_ui.dart';

/// The data error screen (ADR-0002, owner, Phase 1): Try again, and only after
/// retries keep failing, a confirmed "start fresh". Never automatic.
void main() {
  late int retries;
  late int startFresh;
  late bool retrySucceeds;

  setUp(() {
    retries = 0;
    startFresh = 0;
    retrySucceeds = false;
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      DatabaseErrorApp(
        onRetry: () async {
          retries++;
          return retrySucceeds;
        },
        onStartFresh: () async {
          startFresh++;
          return true;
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

  testWidgets('shows the error with Try again, and no start fresh yet', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text("Your data can't be opened right now"), findsOneWidget);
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

    for (
      var i = 0;
      i < DatabaseErrorScreen.failedRetriesBeforeStartFresh;
      i++
    ) {
      expect(startFreshButton, findsNothing);
      await tapAndSettle(tester, retryButton);
    }

    expect(startFreshButton, findsOneWidget);
    expect(startFresh, 0, reason: 'never automatic');
  });

  testWidgets('cancelling the confirmation keeps the data', (tester) async {
    await pump(tester);
    for (
      var i = 0;
      i < DatabaseErrorScreen.failedRetriesBeforeStartFresh;
      i++
    ) {
      await tapAndSettle(tester, retryButton);
    }

    await tapAndSettle(tester, startFreshButton);
    expect(find.text('Set your data aside and start fresh?'), findsOneWidget);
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
    for (
      var i = 0;
      i < DatabaseErrorScreen.failedRetriesBeforeStartFresh;
      i++
    ) {
      await tapAndSettle(tester, retryButton);
    }

    await tapAndSettle(tester, startFreshButton);
    await tapAndSettle(
      tester,
      find.byKey(const Key('databaseError.confirmStartFresh')),
    );

    expect(startFresh, 1);
  });

  testWidgets('a successful retry shows no error message', (tester) async {
    retrySucceeds = true;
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
