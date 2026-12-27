import 'package:meta/meta.dart';

import 'profile.dart';

/// The profiles of this device (batch 1, part 0). They stand in the shared
/// database, and so does what is kept of a PIN: a slow, salted hash, which no log
/// and no error ever shows.
///
/// **It asks for no PIN itself.** A page that edits or deletes a profile with a
/// PIN asks [checkPin] first; only [forget] is for somebody who can't. A PIN is a
/// lock on a screen, and no encryption.
///
/// The profile that is open is deleted through `Profiles` of the app, which lets
/// go of its file first.
///
/// Every change of a profile is told to the other devices, that of its PIN too.
abstract interface class ProfileStore {
  /// All of them, by their places. Never empty: the first is always there.
  Future<List<Profile>> list();

  /// [list] now, and again after each change, one that a sync brought too.
  Stream<List<Profile>> watch();

  /// Makes one with [name], after the others. Nothing of its own is stored until
  /// somebody opens it.
  ///
  /// Throws a [ProfilesFull] when there are [Profile.most] already, and an
  /// [ArgumentError] for a name that is empty or too long once it is trimmed.
  Future<Profile> make({required String name, String? picture});

  /// Gives the profile another name, by the same rule as [make]. Does nothing
  /// for one that is gone, as each of the calls below.
  Future<void> rename(String id, String name);

  Future<void> setPicture(String id, String? picture);

  /// Puts the profiles in this order. One that [ids] leaves out comes after them.
  Future<void> reorder(List<String> ids);

  /// Sets the PIN, four digits, or takes it away for null, on the other devices
  /// too. The tries that went wrong here are forgotten with it.
  Future<void> setPin(String id, String? pin);

  /// Whether [pin] is the profile's. Five wrong ones in a row, then a wait:
  /// 30 seconds, and after each further wrong one a longer one, up to an hour.
  /// It stays through a restart of the app. While it lasts nothing is looked at.
  Future<PinAnswer> checkPin(String id, String pin);

  /// Deletes the profile with everything that is its: its file, its settings and
  /// its sign-ins, here and, with sync on, on every other device once it hears of
  /// it. Never the first (an [ArgumentError]).
  Future<void> remove(String id);

  /// Deletes everything that is the profile's from this device alone, for
  /// somebody who has forgotten its PIN: the first one stays, empty and without
  /// a PIN, and any other is gone. No other device is told.
  ///
  /// **End the sync first,** which would bring everything back. The others keep
  /// theirs: whoever doesn't know the PIN must not empty them.
  Future<void> forget(String id);

  /// Deletes what is left of profiles that are gone, because the app was ended
  /// meanwhile or something couldn't go, as a sign-in in a store that was locked.
  /// Where nothing is, as nearly always, it looks at one setting. Each start
  /// calls it.
  Future<void> eraseLeft();
}

/// What became of a PIN that somebody typed.
sealed class PinAnswer {
  const PinAnswer();
}

final class PinRight extends PinAnswer {
  const PinRight();
}

/// The profile has one, and none was given: what opening it answers then.
final class PinNeeded extends PinAnswer {
  const PinNeeded();
}

final class PinWrong extends PinAnswer {
  const PinWrong(this.triesLeft);

  /// How many may still go wrong before there is a wait, 1 to 4.
  final int triesLeft;
}

/// Too many went wrong. Nothing was looked at, or this one was the last of them.
final class PinWait extends PinAnswer {
  const PinWait(this.left);

  /// How long it still takes.
  final Duration left;
}

/// There are as many profiles as a device may have.
@immutable
final class ProfilesFull implements Exception {
  const ProfilesFull();

  @override
  String toString() => 'ProfilesFull(${Profile.most})';
}
