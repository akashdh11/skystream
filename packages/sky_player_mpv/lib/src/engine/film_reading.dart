import 'package:meta/meta.dart';

import '../client/mpv_event.dart';

/// How a film stands at one moment: as much of it as decides whether the film can
/// go on.
///
/// What mpv holds of it ([bufferEnd] to [isIdle]) is older than the rest, and
/// counts from the moment it was [asked] for.
@immutable
final class FilmReading {
  const FilmReading({
    required this.file,
    required this.place,
    this.sentTo,
    this.wasHeld = false,
    this.wentAt = 0,
    this.asked,
    this.bufferEnd,
    this.pictureEnd,
    this.lacksPicture = false,
    this.soundEnd,
    this.lacksSound = false,
    this.hasPicture = true,
    this.readTo,
    this.bytes = 0,
    this.rate = 0,
    this.hasReadAll = false,
    this.isIdle = false,
    this.time,
    this.position = Duration.zero,
    this.length,
    this.mpvLength,
    this.end,
    this.isOpening = false,
    this.hasBegun = true,
    this.isUp = true,
    this.isOnItsWay = false,
    this.isPaused = false,
    this.stands = false,
    this.isPlaying = false,
    this.isAtEnd = false,
    this.hasDecoded = true,
    this.missesTrack = false,
    this.isPicture = false,
    this.canSeek = true,
    this.startsOver = false,
    this.isLive = false,
    this.isInParts = false,
    this.isDash = false,
    this.isFromList = false,
  });

  /// The number of the file: an `open` begins with one, and each `reopen` takes
  /// another.
  final int file;

  /// The number of the place it was sent to: each file has another one, and each
  /// of the viewer's seeks.
  final int place;

  /// The position of that place. Null for the edge of a live stream.
  final Duration? sentTo;

  /// Whether mpv had that place in its buffer when it was sent there.
  final bool wasHeld;

  /// The number of what mpv said when it last left for another place: it has a
  /// place in the row of all that mpv told.
  final int wentAt;

  /// The number of the look that saw what mpv holds: it has a place in the row of
  /// all that mpv told. Null while nobody has looked at this [place].
  final int? asked;

  /// How far the film is there, in mpv's time: as far as the track that has the
  /// least left. Null when mpv doesn't say.
  final double? bufferEnd;

  /// The same for the picture alone. Null when mpv doesn't say, or if the film has
  /// none that is turned on.
  final double? pictureEnd;

  /// The same for the sound alone.
  final double? soundEnd;

  /// Whether the film has a sound that is on, and mpv tells of none that is there.
  final bool lacksSound;

  /// Whether the film has a picture that moves, and mpv tells of none that is
  /// there. That can also be so for a few seconds where the film's clock jumps.
  final bool lacksPicture;

  /// Whether mpv plays a picture of it that moves, or doesn't know yet what the
  /// film is made of.
  final bool hasPicture;

  /// How far the film is there on the track that has the most left. mpv reads the
  /// tracks side by side, so once that is far beyond the end of the other one, no
  /// more of the other one comes.
  final double? readTo;

  /// How much of it mpv holds.
  final int bytes;

  /// How fast mpv reads the film, in bytes a second, by its last count. That goes
  /// on while mpv holds nothing yet.
  final int rate;

  /// Whether mpv has read the film to its end, or has given up on the rest.
  final bool hasReadAll;

  /// Whether mpv wants no more for now.
  final bool isIdle;

  /// Where the film is, in mpv's time: on the way to a place, that place.
  final double? time;

  /// The same for the app.
  final Duration position;

  /// How long the film is. Null for a live stream, or if nobody knows.
  final Duration? length;

  /// How long mpv says it is, in seconds. For a live stream, too: there it ends
  /// with what mpv has read.
  final double? mpvLength;

  /// How the file ended, if it isn't open in mpv any more.
  final MpvEndFile? end;

  /// Whether the app has yet to hear of a picture.
  final bool isOpening;

  /// Whether mpv has begun with this file.
  final bool hasBegun;

  /// Whether this file has shown a picture.
  final bool isUp;

  /// Whether it was sent to a place and hasn't landed there yet.
  final bool isOnItsWay;
  final bool isPaused;

  /// Whether the viewer waits: for more of the film, for a seek to land, or for
  /// the film to be opened again. Not in a pause.
  final bool stands;
  final bool isPlaying;

  /// Whether mpv has nothing more to play.
  final bool isAtEnd;

  /// Whether this `open` had a picture or sound at all.
  final bool hasDecoded;

  /// Whether the film has a picture or sound that mpv has turned off.
  final bool missesTrack;

  /// Whether it holds a still picture and nothing else.
  final bool isPicture;

  /// Whether mpv can go to another place of it. A server that knows no ranges
  /// sends a film from its start or not at all.
  final bool canSeek;

  /// Whether it was to begin elsewhere than at its start, and mpv can't: it plays
  /// it from there.
  final bool startsOver;

  /// Whether it is played as a channel. The viewer may not know yet: see
  /// `LiveSign`.
  final bool isLive;

  /// Whether it comes in parts, as HLS and DASH do.
  final bool isInParts;
  final bool isDash;

  /// Whether mpv took the source for a list of films. It is at the first of them.
  final bool isFromList;
}
