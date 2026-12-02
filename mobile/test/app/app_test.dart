import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/app/app.dart';
import 'package:kitaab/core/db/app_database.dart';
import 'package:kitaab/core/db/database_connection.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:material_ui/material_ui.dart';

/// Pumps the app on an in-memory database, as if [settings] had been saved.
Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  AppDatabase? database,
  Map<String, String> settings = const {},
}) async {
  final db = database ?? AppDatabase(NativeDatabase.memory());
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      initialSettingsProvider.overrideWithValue(settings),
    ],
  );
  addTearDown(() async {
    container.dispose();
    if (database == null) {
      await db.close();
    }
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const KitaabApp()),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('starts on Home with the five destinations', (tester) async {
    await pumpApp(tester);

    expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
    for (final label in ['Home', 'Transactions', 'Add', 'Reports', 'More']) {
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        ),
        findsOneWidget,
        reason: label,
      );
    }
  });

  testWidgets('switches tabs and keeps the bar selection in step', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Reports'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      4,
    );
  });

  testWidgets('Add opens over the tabs and closes back to them', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Add transaction'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
  });

  testWidgets(
    'choosing Urdu translates the app and lays it out right to left',
    (tester) async {
      final container = await pumpApp(tester);
      expect(
        Directionality.of(tester.element(find.byType(NavigationBar))),
        TextDirection.ltr,
      );

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('more.language')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('language.ur')));
      await tester.pumpAndSettle();

      expect(container.read(appLocaleProvider), AppLocales.urdu);
      expect(
        Directionality.of(tester.element(find.byType(NavigationBar))),
        TextDirection.rtl,
      );
      expect(find.text('مزید'), findsWidgets);
      expect(find.text('ہوم'), findsOneWidget);
    },
  );

  testWidgets('starts in Urdu when the phone is in Urdu', (tester) async {
    tester.platformDispatcher.localeTestValue = const Locale('ur', 'PK');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);

    await pumpApp(tester);

    expect(find.text('ہوم'), findsWidgets);
  });

  testWidgets('the chosen language is saved for the next start', (
    tester,
  ) async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final container = await pumpApp(tester, database: database);

    container.read(appLocaleProvider.notifier).select(AppLocales.urdu);
    await tester.pumpAndSettle();

    final saved = await tester.runAsync(
      () => LocalSettingsStore(database).readAll(),
    );
    expect(saved, {SettingsKeys.language: 'ur'});
  });

  testWidgets('starts in the saved language, whatever the phone uses', (
    tester,
  ) async {
    await pumpApp(tester, settings: {SettingsKeys.language: 'ur'});

    expect(find.text('ہوم'), findsWidgets);
  });

  testWidgets('ignores a saved value it does not know', (tester) async {
    await pumpApp(tester, settings: {SettingsKeys.language: 'fr'});

    expect(find.widgetWithText(AppBar, 'Home'), findsOneWidget);
  });

  test('only English and Urdu can be chosen', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      () =>
          container.read(appLocaleProvider.notifier).select(const Locale('fr')),
      throwsArgumentError,
    );
  });
}
