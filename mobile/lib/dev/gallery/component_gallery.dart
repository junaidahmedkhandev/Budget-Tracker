import 'package:kitaab/core/design_system/app_theme.dart';
import 'package:kitaab/core/design_system/tokens.dart';
import 'package:kitaab/dev/gallery/gallery_samples.dart';
import 'package:material_ui/material_ui.dart';

/// The dev-only component gallery (PLAN §11.1, §19 Phase 1 item 8): every
/// component in light or dark, LTR or RTL, at text scale 1.0 or 2.0. Only the
/// dev flavor has its route. Dev-only, so its labels aren't localized.
class ComponentGallery extends StatefulWidget {
  const new({super.key});

  @override
  State<ComponentGallery> createState() => _ComponentGalleryState();
}

class _ComponentGalleryState extends State<ComponentGallery> {
  var _dark = false;
  var _rtl = false;
  var _largeText = false;

  @override
  Widget build(BuildContext context) {
    final theme = buildAppTheme(
      brightness: _dark ? Brightness.dark : Brightness.light,
      languageCode: _rtl ? 'ur' : 'en',
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Component gallery'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(AppSpacing.touchTarget),
          child: Wrap(
            spacing: AppSpacing.sm,
            children: [
              FilterChip(
                key: const Key('gallery.dark'),
                label: const Text('Dark'),
                selected: _dark,
                onSelected: (value) => setState(() => _dark = value),
              ),
              FilterChip(
                key: const Key('gallery.rtl'),
                label: const Text('RTL (Urdu)'),
                selected: _rtl,
                onSelected: (value) => setState(() => _rtl = value),
              ),
              FilterChip(
                key: const Key('gallery.largeText'),
                label: const Text('Text 2.0×'),
                selected: _largeText,
                onSelected: (value) => setState(() => _largeText = value),
              ),
            ],
          ),
        ),
      ),
      body: Theme(
        data: theme,
        child: Directionality(
          textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr,
          child: MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(_largeText ? 2 : 1)),
            // Material, not ColoredBox: list tiles paint their ink on it.
            child: Material(
              color: theme.scaffoldBackgroundColor,
              child: ListView(
                padding: const EdgeInsetsDirectional.all(AppSpacing.gutter),
                children: [
                  for (final (name, build) in GallerySamples.sections) ...[
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: AppSpacing.xxl,
                        bottom: AppSpacing.sm,
                      ),
                      child: Text(name, style: theme.textTheme.titleMedium),
                    ),
                    build(urdu: _rtl),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
