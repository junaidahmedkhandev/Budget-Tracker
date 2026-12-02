import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// norm-v1 (PLAN §6.12), used for tag names, keywords and payees.
///
/// It is FROZEN: deterministic IDs depend on it, so any change needs a new
/// version and an ADR. The C# twin is `TextNormalizer` in Kitaab.Domain; the
/// `text.normalize` vectors pin both. Characters are written as code points
/// because several of them are invisible.
abstract final class TextNormalizer {
  /// norm-v1 for keywords and payees.
  static String normalize(String text) {
    // 1. NFKC.
    final composed = unorm.nfkc(text);

    final buffer = StringBuffer();
    var pendingSpace = false;
    for (final rune in composed.runes) {
      // 2–4. Remove invisible characters, map Arabic letters to Urdu forms,
      // remove diacritics.
      final mapped = _map(rune);
      if (mapped == null) {
        continue;
      }

      // 5. Unicode simple case mapping, code point by code point.
      final lowered = _lowerSimple(mapped);

      // 6. Trim, and collapse runs of White_Space to one U+0020.
      if (_whiteSpace.contains(lowered)) {
        pendingSpace = buffer.isNotEmpty;
        continue;
      }
      if (pendingSpace) {
        buffer.writeCharCode(0x20);
        pendingSpace = false;
      }
      buffer.writeCharCode(lowered);
    }
    return buffer.toString();
  }

  /// norm-v1 for tag names: step 7 removes one leading '#', then trims again.
  static String normalizeTag(String text) {
    final normalized = normalize(text);
    return normalized.startsWith('#')
        ? normalized.substring(1).trimLeft()
        : normalized;
  }

  /// Steps 2–4 for one code point; null means "remove".
  static int? _map(int rune) {
    switch (rune) {
      case 0x200B || 0xFEFF || 0x00AD: // ZWSP, BOM, soft hyphen
        return null;
      case 0x064A || 0x0649: // Arabic yeh, alef maksura
        return 0x06CC; // Farsi (Urdu) yeh
      case 0x0643: // Arabic kaf
        return 0x06A9; // keheh
      case 0x0647: // Arabic heh
        return 0x06C1; // heh goal
      case >= 0x064B && <= 0x065F || 0x0670: // diacritics, superscript alef
        return null;
      default:
        return rune;
    }
  }

  /// The Unicode simple lowercase mapping of one code point. Dart's
  /// `toLowerCase` applies the full mapping, which differs only for U+0130
  /// (capital I with dot: full "i" + U+0307, simple "i"). Mapping one code
  /// point at a time also avoids the context-dependent final sigma.
  static int _lowerSimple(int rune) {
    if (rune < 0x80) {
      return rune >= 0x41 && rune <= 0x5A ? rune + 0x20 : rune;
    }
    if (rune == 0x0130) {
      return 0x69;
    }
    final lowered = String.fromCharCode(rune).toLowerCase().runes;
    return lowered.length == 1 ? lowered.first : rune;
  }

  /// The Unicode White_Space property (PropList.txt).
  static const _whiteSpace = <int>{
    0x0009, 0x000A, 0x000B, 0x000C, 0x000D, 0x0020, 0x0085, 0x00A0, //
    0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006,
    0x2007, 0x2008, 0x2009, 0x200A, 0x2028, 0x2029, 0x202F, 0x205F,
    0x3000,
  };
}
