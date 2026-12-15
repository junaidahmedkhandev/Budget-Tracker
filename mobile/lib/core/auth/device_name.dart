import 'package:flutter/widgets.dart' show StringCharacters;

/// The device name the app sends at sign-in, shown in the sessions list and
/// the new-sign-in email (owner's 2A review item 5). The server refuses
/// control, format (Cf: zero-width and bidirectional marks, which can
/// disguise text), line and paragraph separator characters, lone surrogates
/// and unassigned code points, and more than 100 UTF-16 units
/// (`Kitaab.Domain.Identity.DeviceNames`). So the platform's name is cleaned
/// first: `contracts/test-vectors/auth/device_name.json` pins the steps, and
/// `device_name_chars.json` pins [removedRanges] against .NET's data.
abstract final class DeviceName {
  /// The longest name the server accepts, in UTF-16 units.
  static const maxLength = 100;

  /// Cleans [name]: removes the refused characters, collapses whitespace,
  /// trims and cuts at a grapheme boundary. Null when nothing is left.
  static String? clean(String name) {
    final buffer = StringBuffer();
    var pendingSpace = false;
    for (final rune in name.runes) {
      // 2. Runs of White_Space become one space (and 3. trim the ends).
      if (_whiteSpace.contains(rune)) {
        pendingSpace = buffer.isNotEmpty;
        continue;
      }
      // 1. Remove refused characters and lone surrogates (`runes` yields a
      // lone surrogate as its own code unit).
      if (isRemoved(rune) || (rune >= 0xD800 && rune <= 0xDFFF)) {
        continue;
      }
      if (pendingSpace) {
        buffer.writeCharCode(0x20);
        pendingSpace = false;
      }
      buffer.writeCharCode(rune);
    }
    // 4. Cut at a grapheme-cluster boundary, then trim again.
    final cut = _cut(buffer.toString()).trimRight();
    return cut.isEmpty ? null : cut;
  }

  /// The name to send: the user's own device name, else manufacturer and
  /// model, else the platform. Never empty.
  static String choose({
    required String? userName,
    required String manufacturer,
    required String model,
    required String fallback,
  }) {
    if (userName != null) {
      if (clean(userName) case final cleaned?) {
        return cleaned;
      }
    }
    final maker = manufacturer.trim();
    final device = model.trim();
    // The maker is left out when the model already starts with it, for
    // example "Xiaomi 13T" by Xiaomi.
    final combined =
        maker.isEmpty || device.toLowerCase().startsWith(maker.toLowerCase())
        ? device
        : '$maker $device';
    return clean(combined) ?? clean(fallback) ?? 'Android';
  }

  /// The model with printable ASCII only: the name sent again when the
  /// server still refuses one (`device_name_invalid`, for a code point that
  /// .NET's Unicode version doesn't know). Never empty.
  static String asciiOnly(String model, {required String fallback}) {
    final ascii = String.fromCharCodes(
      model.runes.where((rune) => rune >= 0x20 && rune < 0x7F),
    );
    return clean(ascii) ?? fallback;
  }

  /// Whether [rune] is in one of the removed categories (Cc, Cf, Zl, Zp).
  static bool isRemoved(int rune) {
    for (final ranges in removedRanges.values) {
      for (final (first, last) in ranges) {
        if (rune < first) {
          break;
        }
        if (rune <= last) {
          return true;
        }
      }
    }
    return false;
  }

  /// The removed categories as inclusive, sorted code point ranges: .NET 10's
  /// data (`CharUnicodeInfo.GetUnicodeCategory`), the same as the server's.
  static const removedRanges = <String, List<(int, int)>>{
    'Cc': [(0x0000, 0x001F), (0x007F, 0x009F)],
    'Cf': [
      (0x00AD, 0x00AD), // soft hyphen
      (0x0600, 0x0605), // Arabic number signs
      (0x061C, 0x061C), // Arabic letter mark
      (0x06DD, 0x06DD), // Arabic end of ayah
      (0x070F, 0x070F), // Syriac abbreviation mark
      (0x0890, 0x0891), // Arabic pound and piastre marks above
      (0x08E2, 0x08E2), // Arabic disputed end of ayah
      (0x180E, 0x180E), // Mongolian vowel separator
      (0x200B, 0x200F), // ZWSP, ZWNJ, ZWJ, LRM, RLM
      (0x202A, 0x202E), // embeddings and overrides
      (0x2060, 0x2064), // word joiner, invisible operators
      (0x2066, 0x206F), // isolates, deprecated format characters
      (0xFEFF, 0xFEFF), // BOM, zero-width no-break space
      (0xFFF9, 0xFFFB), // interlinear annotation
      (0x110BD, 0x110BD), // Kaithi number sign
      (0x110CD, 0x110CD), // Kaithi number sign above
      (0x13430, 0x1343F), // Egyptian hieroglyph format controls
      (0x1BCA0, 0x1BCA3), // shorthand format controls
      (0x1D173, 0x1D17A), // musical symbol format controls
      (0xE0001, 0xE0001), // language tag
      (0xE0020, 0xE007F), // tag characters
    ],
    'Zl': [(0x2028, 0x2028)],
    'Zp': [(0x2029, 0x2029)],
  };

  /// The longest prefix of whole grapheme clusters within [maxLength] units.
  static String _cut(String text) {
    if (text.length <= maxLength) {
      return text;
    }
    final kept = StringBuffer();
    for (final cluster in text.characters) {
      if (kept.length + cluster.length > maxLength) {
        break;
      }
      kept.write(cluster);
    }
    return kept.toString();
  }

  /// The Unicode White_Space property (PropList.txt).
  static const _whiteSpace = <int>{
    0x0009, 0x000A, 0x000B, 0x000C, 0x000D, 0x0020, 0x0085, 0x00A0, //
    0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006,
    0x2007, 0x2008, 0x2009, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F,
    0x3000,
  };
}
