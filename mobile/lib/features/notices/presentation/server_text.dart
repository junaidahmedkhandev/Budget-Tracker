import 'package:kitaab/core/api/generated/models/localized_text.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';

/// The server's text in the app's language ([languageCode], `en` or `ur`),
/// or in the other one when it's empty there; plain text in its own
/// isolate ([serverTextIsolate]).
String serverText(LocalizedText text, String languageCode) {
  final (preferred, other) = languageCode == 'ur'
      ? (text.ur, text.en)
      : (text.en, text.ur);
  return serverTextIsolate(preferred.trim().isEmpty ? other : preferred);
}
