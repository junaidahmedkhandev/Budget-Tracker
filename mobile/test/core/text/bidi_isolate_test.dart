import 'package:flutter_test/flutter_test.dart';
import 'package:kitaab/core/text/bidi_isolate.dart';

void main() {
  test('an address is one left-to-right run inside any sentence', () {
    expect(ltrIsolate('a@b.pk'), '\u2066a@b.pk\u2069');
  });

  test('a name keeps the direction of its first strong letter', () {
    expect(firstStrongIsolate('علی کا فون'), '\u2068علی کا فون\u2069');
    expect(firstStrongIsolate(''), '\u2068\u2069');
  });

  test('server text loses its directional controls and gets its own '
      'isolate', () {
    expect(serverTextIsolate('Back soon'), '\u2068Back soon\u2069');
    expect(
      serverTextIsolate('a\u202Eb\u2069c\u2066d\u200Fe\u200Ef\u061Cg\u202Ah'),
      '\u2068abcdefgh\u2069',
    );
    expect(serverTextIsolate(''), '\u2068\u2069');
  });
}
