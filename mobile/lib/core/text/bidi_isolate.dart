/// [text] as a left-to-right run that keeps its order inside right-to-left
/// text, such as an email address in an Urdu sentence (PLAN §13): U+2066
/// LEFT-TO-RIGHT ISOLATE and U+2069 POP DIRECTIONAL ISOLATE.
String ltrIsolate(String text) => '\u2066$text\u2069';

/// [text] in its own direction, decided by its first strong character,
/// inside any sentence: U+2068 FIRST STRONG ISOLATE and U+2069. For names
/// the user or the phone chose, such as a device name (2C plan §2).
String firstStrongIsolate(String text) => '\u2068$text\u2069';

/// Text from the server shown as plain text (the remote config's notices and
/// maintenance message, 2D plan §5): every directional control character
/// (U+200E, U+200F, U+061C, U+202A–U+202E, U+2066–U+2069) is removed, so it
/// can't reorder what's around it or close our isolate early, and the rest
/// is wrapped in its own first-strong isolate.
String serverTextIsolate(String text) =>
    firstStrongIsolate(text.replaceAll(_directionalControls, ''));

final _directionalControls = RegExp(
  '[\u200E\u200F\u061C\u202A-\u202E\u2066-\u2069]',
);
