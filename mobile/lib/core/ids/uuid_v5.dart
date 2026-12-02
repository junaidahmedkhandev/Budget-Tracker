import 'package:uuid/uuid.dart';

final _canonical = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

const _uuid = Uuid();

/// Returns [id] as a lowercase hyphenated UUID, or throws [FormatException].
/// IDs travel and are stored in this form.
String canonicalUuid(String id) {
  final lower = id.toLowerCase();
  if (!_canonical.hasMatch(lower)) {
    throw FormatException('Not a hyphenated UUID', id);
  }
  return lower;
}

/// UUIDv5 (RFC 9562 §5.5): SHA-1 over [namespace] as 16 network-order bytes
/// followed by the UTF-8 bytes of [name]. Returns a lowercase hyphenated UUID.
/// Pinned by the `ids.uuidv5` vectors.
String uuidV5(String namespace, String name) =>
    _uuid.v5(canonicalUuid(namespace), name);
