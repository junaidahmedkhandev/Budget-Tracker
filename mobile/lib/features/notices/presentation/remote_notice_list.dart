import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kitaab/core/design_system/components/form_parts.dart';
import 'package:kitaab/features/notices/application/remote_notices.dart';
import 'package:kitaab/features/notices/presentation/server_text.dart';
import 'package:material_ui/material_ui.dart';

/// The remote config's notices on Home, one banner each (owner, 2D answer
/// 5). `info` and `warning` can be dismissed; `critical` can't.
class RemoteNoticeList extends ConsumerWidget {
  const new({this.padding = EdgeInsetsDirectional.zero, super.key});

  /// Around each notice.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(remoteNoticesProvider);
    if (notices.isEmpty) {
      return const SizedBox.shrink();
    }
    final language = Localizations.localeOf(context).languageCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final notice in notices)
          Padding(
            padding: padding,
            child: NoticeBanner(
              key: Key('notice.${notice.id}'),
              tone: switch (NoticeSeverity.of(notice)) {
                NoticeSeverity.info => NoticeTone.info,
                NoticeSeverity.warning => NoticeTone.warning,
                NoticeSeverity.critical => NoticeTone.error,
              },
              title: serverText(notice.title, language),
              message: serverText(notice.body, language),
              onDismiss: NoticeSeverity.of(notice).dismissible
                  ? () => unawaited(
                      ref
                          .read(remoteNoticesProvider.notifier)
                          .dismiss(notice.id),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}
