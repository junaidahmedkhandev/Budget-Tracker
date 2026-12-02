import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const KitaabApp());
}

/// The root widget. Phase 1 step 11 replaces it with the bootstrap, router
/// and themes.
class KitaabApp extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: Scaffold());
  }
}
