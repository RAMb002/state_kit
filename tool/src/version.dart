import 'failure.dart';

/// A `major.minor.patch` version.
class Version implements Comparable<Version> {
  const Version(this.major, this.minor, this.patch);

  factory Version.parse(String text) {
    final RegExpMatch? match = _pattern.firstMatch(text);
    if (match == null) {
      throw Failure('"$text" is not a version such as 1.2.3.');
    }
    return Version(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  static final RegExp _pattern = RegExp(r'^(\d+)\.(\d+)\.(\d+)$');

  final int major;
  final int minor;
  final int patch;

  /// The next version.
  ///
  /// Below 1.0.0, a breaking change raises the minor version, and every other
  /// change the patch version.
  Version next({required bool isBreaking}) {
    if (major == 0) {
      return isBreaking
          ? Version(0, minor + 1, 0)
          : Version(0, minor, patch + 1);
    }
    return isBreaking ? Version(major + 1, 0, 0) : Version(major, minor + 1, 0);
  }

  /// Whether the constraint `^older` does not allow this version.
  bool isBreakingAfter(Version older) {
    return major != older.major || (major == 0 && minor != older.minor);
  }

  @override
  int compareTo(Version other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
