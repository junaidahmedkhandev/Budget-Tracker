import 'package:material_ui/material_ui.dart';

/// A centred message for a screen with nothing to show. Step 13 restyles it
/// with the Sukoon tokens and adds it to the component gallery.
class EmptyState extends StatelessWidget {
  const new({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}
