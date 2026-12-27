/// "Play on …": a title sent from the phone to a TV or a computer that the phone
/// steers (the phone remote).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart';

part 'play_on.g.dart';

/// What became of a title that was sent.
enum PlayOnResult {
  /// The device has it, and looks for it in its own extensions. What comes of
  /// that it says on its own screen.
  sent,

  /// The device doesn't answer: off, or on another network.
  notReached,

  /// The device answers and can't open it, or no longer knows this phone.
  refused,
}

/// A device that a title can be sent to.
abstract interface class PlayOn {
  /// As its owner calls it.
  String get deviceName;

  /// Sends [title], which says what it is and never where its film lies: the
  /// other device finds a source by itself, in its own extensions. It never
  /// throws, and ends within a few seconds.
  ///
  /// The film begins there where it was [left] on this device, unless somebody has
  /// watched it there since. Null for a film that starts over here too.
  Future<PlayOnResult> play(SharedTitle title, {LeftPlace? left});

  /// Opens the remote for it over the window, wherever the viewer is by then.
  /// Nothing where it is open, or this device steers none any more.
  void openRemote();
}

/// Where "Play on …" would play, or null while this device steers none: a phone
/// that isn't paired, a TV, a computer. The app's scope puts the remote's here.
@Riverpod(keepAlive: true)
PlayOn? playOn(Ref ref) => null;
