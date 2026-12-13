/// [text] as a left-to-right run that keeps its order inside right-to-left
/// text, such as an email address in an Urdu sentence (PLAN §13): U+2066
/// LEFT-TO-RIGHT ISOLATE and U+2069 POP DIRECTIONAL ISOLATE.
String ltrIsolate(String text) => '\u2066$text\u2069';

/// [text] in its own direction, decided by its first strong character,
/// inside any sentence: U+2068 FIRST STRONG ISOLATE and U+2069. For names
/// the user or the phone chose, such as a device name (2C plan §2).
String firstStrongIsolate(String text) => '\u2068$text\u2069';
