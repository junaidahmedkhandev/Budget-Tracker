import 'package:meta/meta.dart';

/// An app version, MAJOR.MINOR.PATCH with ASCII digits. The C# twin is
/// `AppVersion` in Kitaab.Application (the X-App-Version header and remote
/// config use this form).
@immutable
final class AppVersion implements Comparable<AppVersion> {
  const new(this.major, this.minor, this.patch);

  /// Parses MAJOR.MINOR.PATCH, or throws [FormatException].
  factory parse(String text) =>
      tryParse(text) ??
      (throw FormatException('Not a MAJOR.MINOR.PATCH version', text));

  static final _part = RegExp(r'^[0-9]{1,6}$');

  final int major;
  final int minor;
  final int patch;

  /// Parses MAJOR.MINOR.PATCH (each part 1–6 ASCII digits), or returns null.
  static AppVersion? tryParse(String text) {
    final parts = text.split('.');
    if (parts.length != 3 || !parts.every(_part.hasMatch)) {
      return null;
    }
    return AppVersion(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  bool operator <(AppVersion other) => compareTo(other) < 0;

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  @override
  bool operator ==(Object other) =>
      other is AppVersion &&
      other.major == major &&
      other.minor == minor &&
      other.patch == patch;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
