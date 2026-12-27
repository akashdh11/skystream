/// The links of another episode of the title that is playing, for a title with
/// no provider and no add-on of its own to ask, as a TMDB title is (plan 4A,
/// contract 3).
library;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult, closestFirst;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;

part 'episode_links.g.dart';

/// Finds the links of a TMDB title's next episode, of the one before, or of any
/// other that is picked while one plays. [episodeLinksProvider] gives it.
abstract interface class EpisodeLinks {
  /// The links of [item], or of its [episode], ready to play, in the order to
  /// play them in: don't sort or filter them again.
  ///
  /// - **The closest to [playing] comes first,** the link on the screen until
  ///   now, by [closestFirst]: whoever watched 1080p is not given 4K. With no
  ///   [playing], the best comes first. A torrent on top has been taken through
  ///   debrid already, when that is set up.
  /// - **[playing] can be a stand-in,** where the network has changed: the old
  ///   link's address and source, and as its quality the height to look for,
  ///   without a label or a release (`playingOnThisNetwork`).
  /// - **It answers** as soon as the source of [playing] has brought a link that
  ///   is no higher than it; else when everyone has answered; after 25 s at the
  ///   latest, with what there is. Debrid, for a torrent on top, is asked after
  ///   that, and may take its own time: 45 s at the very most, about a second for
  ///   a torrent it knows.
  /// - **Empty when there are none.** It never throws. When [scope] is
  ///   cancelled, as Back cancels it, it ends at once, empty.
  ///
  /// It asks the Stremio add-ons and the Nuvio scrapers by [item]'s ids and the
  /// season and number of [episode]. An item without ids has no links.
  ///
  /// With [ahead] nobody waits for the links yet: they are asked for while this
  /// episode still plays. That runs behind whatever a person asks for
  /// (`CallPriority.background`), and nothing comes up over the picture for it:
  /// no site's check, no captcha, no dialog of a plugin. A torrent on top stays
  /// one, for debrid would begin to fetch it: that is asked when the episode is
  /// really to play. One that comes back empty says nothing: a check may have
  /// waited for nobody, or the time ran out. So nothing remembers it, neither as
  /// a failure of its sources nor as "no links", and whoever plays the episode
  /// asks once more without [ahead].
  ///
  /// With [again] the links are for what plays now: [playing], one of its own,
  /// has run out. Everyone is asked anew, for an answer that was kept holds the
  /// same dead links. No torrent goes through debrid, which could begin to
  /// fetch one that nobody chose. The player takes the mirrors of what it has
  /// out of the answer.
  Future<List<StreamResult>> find(
    MultimediaItem item, {
    Episode? episode,
    StreamResult? playing,
    bool ahead = false,
    bool again = false,
    required CallScope scope,
  });
}

/// Finds another episode's links, or null where the app has no way to: the
/// player then does without.
///
/// The app's is `EpisodeLinkFinder`, which start-up gives with an override among
/// `appOverrides` (`lib/app/bootstrap/bootstrap.dart`), beside the language
/// table it names subtitles by. Without that override this gives null.
///
/// A test gives its own:
/// `episodeLinksProvider.overrideWithValue(FakeEpisodeLinks([...]))`
/// (`test/support/fake_episode_links.dart`).
@Riverpod(keepAlive: true)
EpisodeLinks? episodeLinks(Ref ref) => null;
