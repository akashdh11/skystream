import 'package:meta/meta.dart';

import '../entity/multimedia_item.dart';

/// What the player is opened with.
///
/// It has no JSON form and no value equality. The router saves a launch as a
/// marker only, never its data, so a restored player route has no launch; and
/// launches are compared by identity.
@immutable
final class PlayerLaunch {
  const PlayerLaunch({
    required this.item,
    required this.videoUrl,
    this.episode,
    this.preloadedStreams,
    this.isPicked = false,
    this.isSavedCopy = false,
    this.moreEpisodes = false,
    this.picture,
    this.logo,
    this.start,
  });

  /// The title being played.
  final MultimediaItem item;

  /// What the player resolves into streams. Not always a URL and not always an
  /// extension's token: the developer page passes a link, a file path or a
  /// torrent itself. Never parse it as a URL.
  final String videoUrl;

  /// The episode being played, or null when the launch is not for an episode.
  final Episode? episode;

  /// Sources that are known already, from a list gathered across extensions,
  /// best first. When the list is not empty the player opens its first entry
  /// and asks no extension for the launch's own episode; later episodes
  /// resolve as usual.
  final List<StreamResult>? preloadedStreams;

  /// Whether the viewer has picked the first of [preloadedStreams]: the player
  /// doesn't leave it for another one by itself while it plays, however slowly it
  /// comes. False where the app took it for them, as Play does with an add-on's
  /// own links.
  final bool isPicked;

  /// Whether [preloadedStreams] is a copy that the app has saved itself: its file,
  /// and the subtitles saved beside it. True for nothing that an extension named.
  ///
  /// On Windows the folder for downloads can be on another machine, and Windows
  /// offers the person's sign-in to each machine that a file is opened on. So the
  /// player opens files there for the app's own copies alone.
  final bool isSavedCopy;

  /// Whether the series goes on after the last of [item]'s episodes, as when
  /// its page has read only some of the seasons. The end of the list is then
  /// not the end of the series, and the title stays in the history.
  final bool moreEpisodes;

  /// The title's picture as the page showed it that the player opens from, or
  /// null for none: the player opens with the same one in the same place.
  final LaunchPicture? picture;

  /// The title's logo as that page showed it, or null for none.
  final LaunchLogo? logo;

  /// Where the film begins, for people who watch it together, and where a phone has
  /// left what a TV goes on with. Null for what the player does by itself: it goes
  /// on where this viewer had left it.
  final LaunchStart? start;

  /// This launch from a page that shows [picture] and [logo], beginning at [start],
  /// or itself for none of them.
  PlayerLaunch from(
    LaunchPicture? picture, {
    LaunchLogo? logo,
    LaunchStart? start,
  }) => picture == null && logo == null && start == null
      ? this
      : PlayerLaunch(
          item: item,
          videoUrl: videoUrl,
          episode: episode,
          preloadedStreams: preloadedStreams,
          isPicked: isPicked,
          isSavedCopy: isSavedCopy,
          moreEpisodes: moreEpisodes,
          picture: picture ?? this.picture,
          logo: logo ?? this.logo,
          start: start ?? this.start,
        );
}

/// A film begins [at] this place, playing or paused.
@immutable
final class LaunchStart {
  const LaunchStart(this.at, {this.isPaused = false});
  final Duration at;
  final bool isPaused;
}

/// A title's picture on the page that the player opens from, and the box it lies
/// in there, in dp from the window's left and top. The page can be scrolled, so
/// the box may begin above the window.
///
/// The picture covers its box, decoded for that size: a [isPoster] one from its
/// top on, any other from its middle.
@immutable
final class LaunchPicture {
  const LaunchPicture({
    required this.url,
    this.headers,
    this.isPoster = false,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  /// Its address, as the title has it. It goes into no log.
  final String url;

  /// What its site wants to be asked with.
  final Map<String, String>? headers;

  /// Whether it is a poster, which stands in for a title without a wide picture.
  final bool isPoster;

  final double left, top, width, height;
}

/// A title's logo that the page has shown which the player opens from, so that it
/// is on this device.
@immutable
final class LaunchLogo {
  const LaunchLogo({
    required this.url,
    this.headers,
    required this.width,
    required this.shape,
  });

  /// Its address, as the title has it. It goes into no log.
  final String url;

  /// What its site wants to be asked with.
  final Map<String, String>? headers;

  /// How wide a place it was fetched for there, in dp: some sites have a logo in
  /// several sizes.
  final double width;

  /// Its width by its height.
  final double shape;
}
