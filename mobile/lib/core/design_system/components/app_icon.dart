import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:material_ui/material_ui.dart';

/// An icon that points the right way in either direction: the ones with an
/// arrow in them are mirrored right to left (PLAN §12), and the others never
/// are. The back arrow and the chevrons have a glyph for each direction
/// instead.
class AppIcon extends StatelessWidget {
  const new(this.icon, {this.color, super.key});

  final IconData icon;
  final Color? color;

  static const List<IconData> _directional = [
    LucideIcons.log_out,
    LucideIcons.clipboard_paste,
  ];

  @override
  Widget build(BuildContext context) => Transform.flip(
    flipX:
        Directionality.of(context) == TextDirection.rtl &&
        _directional.contains(icon),
    child: Icon(icon, color: color),
  );
}
