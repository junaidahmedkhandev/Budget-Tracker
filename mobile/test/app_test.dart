import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the app starts and shows a screen', (tester) async {
    await tester.pumpWidget(const KitaabApp());

    expect(find.byType(Scaffold), findsOneWidget);
  });
}
