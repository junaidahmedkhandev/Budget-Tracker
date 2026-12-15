import 'package:intl/intl.dart' as intl;
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// [at] as a day and a time on this phone's clock, such as "Tue, Dec 15,
/// 2:05 PM".
///
/// Urdu uses intl's own formats, with nothing added between the day and the
/// time, except that "AM" and "PM" are written in full: intl's Urdu has only
/// "a" and "p" (the owner's decisions, stop C, F8, and stop C2).
String dayAndTime(BuildContext context, DateTime at) {
  final local = at.toLocal();
  if (Localizations.localeOf(context).languageCode ==
      AppLocales.urdu.languageCode) {
    final period = local.hour < 12 ? 'AM' : 'PM';
    return intl.DateFormat.MMMEd('ur')
        .addPattern("h:mm '$period'")
        .format(local);
  }
  final material = MaterialLocalizations.of(context);
  return '${material.formatMediumDate(local)}, '
      '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}
