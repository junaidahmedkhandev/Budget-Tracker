import 'package:material_ui/material_ui.dart';

/// Centres [child] vertically, and scrolls when it is taller than the
/// screen, for example at 200% text or with Nastaliq (PLAN §12.2). For
/// full-screen messages such as the forced-update and data error screens.
class CenteredScrollView extends StatelessWidget {
  const new({required this.child, this.padding, super.key});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight:
                constraints.maxHeight -
                (padding?.resolve(Directionality.of(context)).vertical ?? 0),
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}
