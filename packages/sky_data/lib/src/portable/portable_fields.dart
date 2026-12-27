import '../extensions/removed_address.dart' show isRemovedAddress, removedKeyOf;
import 'portable_record.dart' show PortableRecord;

/// The fields of a record's body that somebody besides the stores reads. The
/// rest is theirs: a backup and a sync carry bodies as they are.
abstract final class PortableFields {
  /// The name of a profile, a collection, a repository or an extension.
  static const String name = 'name';

  /// A profile's picture.
  static const String picture = 'picture';

  /// A profile's place among them, or a title's in its collection.
  static const String position = 'position';

  /// The system of a repository or an extension, by its name.
  static const String system = 'system';

  /// Whether an extension is installed.
  static const String isInstalled = 'installed';

  /// What stands for the address of the repository that an extension was installed
  /// from (`removedKeyOf`): two repositories may list one id, and nobody is to get
  /// the other one's code. It isn't there where nobody knows.
  static const String origin = 'from';

  /// The lock of a profile's PIN: a map of its salt, its rounds and its hash. Null
  /// takes the lock away, and a record without the field changes nothing of it.
  /// It is in a sync and in a sealed file alone, and in no log.
  static const String lock = 'lock';

  /// When [lock] was set or taken away last, by the clock of a record's
  /// `changedAtMs`: it stands beside [lock], and the newer lock stands whatever
  /// else of the profile was changed since.
  static const String lockedAt = 'lockedAt';

  /// The address of a Stremio add-on, a repository's or that of a title in the
  /// history. It can hold a person's key, so it has a name of its own: an open
  /// file never has it, and a sync only a plain one (`isPlainAddonAddress`).
  static const String addonAddress = 'addonAddress';

  /// The address of a repository of any other system. Neither an open file nor a
  /// sync has one that can hold a key (`isPlainRepositoryAddress`).
  static const String address = 'address';

  /// The address that a person gave an extension in place of its own, by the same
  /// rule as [address].
  static const String baseAddress = 'baseAddress';

  /// The addresses of pictures. Some services want the person's key in them, so
  /// neither an open file nor a sync has one of those (`isPlainPictureAddress`).
  static const String poster = 'poster';
  static const String banner = 'banner';
  static const String episodePoster = 'episodePoster';

  /// The episode that a title is at, which its [episodePoster] is of.
  static const String episodeKey = 'episodeKey';

  /// That a file has nothing of a profile but this: it had a PIN, and nobody gave
  /// that ([PortableRecord.isLeftOut]).
  static const String leftOut = 'leftOut';

  /// The fields that not every device has.
  static const Set<String> own = {
    address,
    addonAddress,
    baseAddress,
    poster,
    banner,
    episodePoster,
    lock,
    lockedAt,
    isInstalled,
    origin,
  };

  /// What the [body] of an extension's record has as its [origin], or null for
  /// nothing that can be one.
  static String? originIn(Map<String, Object?> body) => switch (body[origin]) {
    final String from
        when isRemovedAddress(from) && removedKeyOf(from) == from =>
      from,
    _ => null,
  };
}
