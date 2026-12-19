import 'dart:async';
import 'dart:convert';

import 'package:kitaab/core/api/generated/models/notice_dto.dart';
import 'package:kitaab/core/config/current_remote_config.dart';
import 'package:kitaab/core/settings/local_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'remote_notices.g.dart';

/// A notice's severity (PLAN §10.3). An unknown one shows as [info].
enum NoticeSeverity {
  info,
  warning,

  /// Can't be dismissed: it stays until the config no longer sends it
  /// (owner, 2D answer 5).
  critical;

  static NoticeSeverity of(NoticeDto notice) => switch (notice.severity) {
    'warning' => warning,
    'critical' => critical,
    _ => info,
  };

  bool get dismissible => this != critical;
}

/// The remote config's notices Home shows, in the config's order (2D plan
/// §5): every notice the user hasn't dismissed, and every `critical` one.
/// Dismissed IDs are kept in `notices.dismissed`; the ones the config no
/// longer sends are pruned, so a notice sent again later under a new ID
/// shows again.
@Riverpod(keepAlive: true)
class RemoteNotices extends _$RemoteNotices {
  Set<String>? _dismissed;

  @override
  List<NoticeDto> build() {
    final notices = ref.watch(currentRemoteConfigProvider)?.notices;
    final dismissed = _dismissed ??= _decode(
      ref.read(initialSettingsProvider)[SettingsKeys.noticesDismissed],
    );
    if (notices == null) {
      return const [];
    }
    final sent = {for (final notice in notices) notice.id};
    if (dismissed.any((id) => !sent.contains(id))) {
      dismissed.retainAll(sent);
      unawaited(_save(dismissed));
    }
    return _visible(notices, dismissed);
  }

  /// Hides a notice for good. A `critical` one can't be dismissed.
  Future<void> dismiss(String id) async {
    final notice = state.where((n) => n.id == id).firstOrNull;
    if (notice == null || !NoticeSeverity.of(notice).dismissible) {
      return;
    }
    final dismissed = _dismissed!..add(id);
    state = [
      for (final shown in state)
        if (shown.id != id) shown,
    ];
    await _save(dismissed);
  }

  static List<NoticeDto> _visible(
    List<NoticeDto> notices,
    Set<String> dismissed,
  ) => [
    for (final notice in notices)
      if (!NoticeSeverity.of(notice).dismissible ||
          !dismissed.contains(notice.id))
        notice,
  ];

  Future<void> _save(Set<String> dismissed) {
    final store = ref.read(localSettingsStoreProvider);
    return dismissed.isEmpty
        ? store.remove(SettingsKeys.noticesDismissed)
        : store.write(
            SettingsKeys.noticesDismissed,
            jsonEncode(dismissed.toList()..sort()),
          );
  }

  static Set<String> _decode(String? stored) {
    if (stored == null) {
      return {};
    }
    try {
      return {...(jsonDecode(stored) as List<Object?>).whereType<String>()};
    } on Object {
      // Damaged: the notices show again, which is safe.
      return {};
    }
  }
}
