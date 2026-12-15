import 'package:intl/intl.dart' as intl;
import 'package:kitaab/core/l10n/app_locale.dart';
import 'package:material_ui/material_ui.dart';

/// [at] as a day and a time on this phone's clock, such as "Tue, Dec 15,
/// 2:05 PM".
///
/// Urdu uses intl's own formats alone, with nothing added between the day
/// and the time (the owner's decision, stop C, F8).
String dayAndTime(BuildContext context, DateTime at) {
  final local = at.toLocal();
  if (Localizations.localeOf(context).languageCode ==
      AppLocales.urdu.languageCode) {
    return intl.DateFormat.MMMEd('ur').add_jm().format(local);
  }
  final material = MaterialLocalizations.of(context);
  return '${material.formatMediumDate(local)}, '
      '${material.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}
