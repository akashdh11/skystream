import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, PlayerLaunch;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/playback/player_gate.dart';
import 'package:skystream/features/developer/application/dev_file_picker.dart';

part 'dev_play_controller.g.dart';

/// The provider ids the developer page gives its launches: the player's own,
/// which it matches as they are to play a pick or a link directly, and never
/// through a plugin (`stream_resolver.dart`'s `_directStream`).
///
/// They are ids, never a translation: in Hindi or Kannada a translated label
/// sent a link to plugin resolution, which fails, and played a picked torrent
/// whose path lacks `.torrent` as a plain file.
abstract final class DevPlaySource {
  /// A file picked on the device.
  static const local = 'Local';

  /// A link the tester typed.
  static const remote = 'Remote';

  /// A torrent file picked on the device.
  static const torrent = 'Torrent';
}

/// Plays what a tester picks or types on the developer page, through the
/// player, the way v2's Developer Options did.
///
/// A launch is what v2 built: a title, the location twice (the item's and the
/// video's), the provider id of its source ([DevPlaySource]) and one episode
/// named like the title, with no poster. The player is opened through the
/// app's one [PlayerGate], so nothing here names a route or a router, and
/// nothing here touches a `BuildContext`: the screen reads its strings and
/// passes the one it needs in, the title of a link that has none.
///
/// The state says whether a file picker is open. The screen watches it, which
/// also keeps this controller alive across the picker, and a second request
/// for a picker while one is open is ignored.
///
/// ## While a player is up, or opens
///
/// A request made then opens nothing, whatever page the player is from: a
/// second player is a second engine, which a TV stick may not survive.
/// It is what a row pressed twice before the player took focus, or a key that
/// reached a row under the player, asks for. The refusal is said in the log,
/// as v2's launcher said it, so a report shows how the row was reached (1E
/// Rulings 46 and 61). The gate is asked as each request comes, before a
/// picker opens, and again as the player would open, in case a player came up
/// while the picker was open.
@riverpod
class DevPlayController extends _$DevPlayController {
  /// How the log names a request the gate refuses.
  static const PlayName _request = (
    by: 'Developer page',
    what: 'a play request',
  );

  /// The page's scope, cancelled as the page goes: a launch that has not opened
  /// by then opens nothing, and holds no other page back.
  late CallScope _page;

  @override
  bool build() {
    _page = CallScope();
    ref.onDispose(_page.cancel);
    return false;
  }

  /// Asks for a video file, in a window called [title], and plays it, as
  /// [DevPlaySource.local]. A cancelled picker opens nothing.
  Future<void> playLocalVideo({required String title}) =>
      _playPicked(videoOnly: true, title: title, source: DevPlaySource.local);

  /// Asks for any file, a torrent file, in a window called [title], and plays
  /// it, as [DevPlaySource.torrent]. A cancelled picker opens nothing.
  Future<void> playTorrentFile({required String title}) => _playPicked(
    videoOnly: false,
    title: title,
    source: DevPlaySource.torrent,
  );

  /// Plays [url], as [DevPlaySource.remote]. It is titled by its last path
  /// segment, else [fallbackTitle].
  ///
  /// The link is taken as typed, but for the space round it: the text that an
  /// entry hands back is raw, a pasted link carries a newline, and v2's dialog
  /// trimmed what it returned. A blank [url] opens nothing.
  ///
  /// The link is not parsed for playing: it is a web address, a magnet link or
  /// a path, and the player works out which.
  Future<void> playUrl(String url, {required String fallbackTitle}) async {
    final link = url.trim();
    if (link.isEmpty) return;
    await _open(
      title: _lastPathSegment(link) ?? fallbackTitle,
      location: link,
      source: DevPlaySource.remote,
    );
  }

  /// Picks a file, a video when [videoOnly], and plays it as [source], one of
  /// [DevPlaySource]'s ids.
  Future<void> _playPicked({
    required bool videoOnly,
    required String title,
    required String source,
  }) async {
    if (state || !ref.read(playerGateProvider).mayOpen(_request)) return;
    state = true;
    final PickedDevFile? file;
    try {
      file = await ref
          .read(devFilePickerProvider)
          .pick(videoOnly: videoOnly, title: title);
    } finally {
      // The screen may have gone while the picker was open.
      if (ref.mounted) state = false;
    }
    if (file == null || !ref.mounted) return;
    await _open(title: file.name, location: file.path, source: source);
  }

  /// Opens the player on [location], titled [title], as [source], one of
  /// [DevPlaySource]'s ids.
  Future<void> _open({
    required String title,
    required String location,
    required String source,
  }) => ref
      .read(playerGateProvider)
      .open(
        _request,
        page: _page,
        prepare: (_) => PlayerLaunch(
          item: MultimediaItem(
            title: title,
            url: location,
            posterUrl: '',
            provider: source,
            episodes: [Episode(name: title, url: location, posterUrl: '')],
          ),
          videoUrl: location,
        ),
      );
}

/// The last path segment of [url], or null when it has none, or [url] is not
/// a URI at all.
String? _lastPathSegment(String url) {
  final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
  return segments.isEmpty || segments.last.isEmpty ? null : segments.last;
}
