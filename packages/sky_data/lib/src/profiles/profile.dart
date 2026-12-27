import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:meta/meta.dart';

/// Somebody who uses the app on this device: their own history, bookmarks,
/// watched marks, searches, collections and sign-ins at the trackers, and the
/// few settings that are a person's (`settingHomes`).
///
/// There is always one, the first. With no other the app shows nothing of
/// profiles.
@immutable
final class Profile {
  const Profile({
    required this.id,
    required this.position,
    this.name,
    this.picture,
    this.hasPin = false,
  });

  /// The first profile's id, the same on every device: what was there before
  /// there were profiles is its. It can't be deleted, only emptied.
  static const String firstId = 'first';

  /// How many a person can make on a device, the first one counted. A sync or a
  /// backup can bring more, so a page has to hold more.
  static const int most = 8;

  /// The longest name, in characters as a person counts them.
  static const int longestName = 30;

  /// Whether a profile can have [name], which is trimmed. One character can be
  /// made of any number of signs, so a name from elsewhere has a second bound.
  static bool isName(String name) =>
      name.isNotEmpty &&
      name.length <= 1000 &&
      name.characters.length <= longestName;

  /// A profile's id: [firstId], or 32 hex digits made at random. It never
  /// changes, and it is the same on every device that the profile is synced to.
  final String id;

  /// Where it stands among them, from 0. Two devices can give two the same: the
  /// id decides then.
  final int position;

  /// Its name, or null for the first one until it gets one: the page says a word
  /// of the app's then.
  final String? name;

  /// The name of its picture, one of the app's own drawings. The store takes any
  /// name of up to 40 letters, digits, `-` and `_`: a page that doesn't know it,
  /// as one that a newer app drew, shows the first.
  final String? picture;

  /// Whether it asks for a PIN: the same on every device it is synced to.
  final bool hasPin;

  bool get isFirst => id == firstId;

  Profile copyWith({
    int? position,
    String? name,
    String? picture,
    bool? hasPin,
  }) => Profile(
    id: id,
    position: position ?? this.position,
    name: name ?? this.name,
    picture: picture ?? this.picture,
    hasPin: hasPin ?? this.hasPin,
  );

  @override
  bool operator ==(Object other) =>
      other is Profile &&
      other.id == id &&
      other.position == position &&
      other.name == name &&
      other.picture == picture &&
      other.hasPin == hasPin;

  @override
  int get hashCode => Object.hash(id, position, name, picture, hasPin);

  /// Without the name: it is a person's.
  @override
  String toString() => 'Profile($position, PIN: $hasPin)';
}
