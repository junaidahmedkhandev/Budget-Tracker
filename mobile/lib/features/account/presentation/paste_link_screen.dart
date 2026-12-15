import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kitaab/core/design_system/components/app_icon.dart';
import 'package:kitaab/core/design_system/components/building_blocks.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:kitaab/features/account/application/email_link.dart';
import 'package:kitaab/features/account/presentation/form_page.dart';
import 'package:material_ui/material_ui.dart';

/// "Paste the link" (2C plan §2.1): for email apps that open links in a
/// browser, and until App Links are verified (Phase 4). The link's token is a
/// secret:
/// - the clipboard is read only when the user taps Paste;
/// - the keyboard doesn't suggest or learn what's in the field, and nothing
///   fills it automatically;
/// - the field is emptied when the screen closes;
/// - the link goes to its screen in memory, never in the route.
class PasteLinkScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<PasteLinkScreen> createState() => _PasteLinkScreenState();
}

class _PasteLinkScreenState extends ConsumerState<PasteLinkScreen> {
  final _link = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _link
      ..clear()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormPage(
      title: l10n.actionPasteLink,
      children: [
        FormText(l10n.pasteLinkBody),
        AppTextField(
          key: const Key('pasteLink.field'),
          label: l10n.fieldLink,
          controller: _link,
          error: _problem,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          ltr: true,
          onSubmitted: (_) => _open(),
        ),
        OutlinedButton.icon(
          key: const Key('pasteLink.paste'),
          onPressed: () => unawaited(_paste()),
          icon: const AppIcon(LucideIcons.clipboard_paste),
          label: Text(l10n.actionPaste),
        ),
        ProgressButton(
          key: const Key('pasteLink.open'),
          label: l10n.actionOpenLink,
          onPressed: _open,
        ),
      ],
    );
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) {
      return;
    }
    final text = data?.text ?? '';
    setState(() {
      _link.text = text;
      _problem = text.trim().isEmpty ? context.l10n.pasteLinkEmpty : null;
    });
  }

  void _open() {
    final link = EmailLink.fromPastedText(_link.text);
    if (link == null) {
      setState(() => _problem = context.l10n.pasteLinkInvalid);
      return;
    }
    _link.clear();
    ref.read(pendingEmailLinkProvider).link = link;
    context.pushReplacement(link.page.route);
  }
}
