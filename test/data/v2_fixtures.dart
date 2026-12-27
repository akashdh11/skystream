/// v2 installs written by v2's own code, so the importer and the parity test
/// run against data shaped exactly like a tester's.
///
/// Every row goes in through v2's public API: `V2StorageService` (its setters,
/// `saveProgress`, `addToLibrary`, `saveDownloadMetadata`), `HistoryRepository`
/// and `EpisodeWatchRepository`. The search history is the list v2's
/// `SearchHistory` provider left, through `setSearchHistory`, and the tracking
/// outbox is written by hand, since the classes that wrote it are gone.
/// Raw puts and deletes on an open box appear only where v2 itself left
/// something its API cannot write: the seven dead settings keys, and the
/// orphan episode row (v2 deletes a title's episodes with it, but a box that
/// crashed half-way through the delete leaves them).
///
/// The legacy extension state is the exception: plan 2I deleted the v2
/// classes that wrote it, and the import reads it until v3.1, so
/// [V2ExtensionFixture] writes v2's stored formats by hand, and
/// `v2_extension_fixture_pin_test.dart` holds it to what those classes wrote.
///
/// Nothing is faked. `saveProgress` and `saveDownloadMetadata` stamp
/// `DateTime.now()`, so rows written together share a millisecond, as they do
/// on a tester's device, and a test that orders by time breaks ties by URL. The
/// one fixed time is the stamp in the name of the quarantined file of
/// [V2Shape.partlyCorrupt], which is a file name and no row's time. The damage
/// of that shape is done to the files after Hive has closed them, with the byte
/// helpers of `package:sky_test`.
///
/// Every URL is on `*.example.test` and every name is neutral: no real site,
/// provider, add-on or title is named.
///
/// [V2Fixture.write] points path_provider at the directory it was given, so
/// `V2StorageService().init()` afterwards opens the boxes that were written. It
/// leaves that in place until the test ends, when the mock is taken away by a
/// tear-down it registers itself ([V2Fixture.mockPathProvider]); calling
/// [V2Fixture.restorePathProvider] in `tearDown` as well does no harm. It
/// closes Hive before it returns, and then leaves `<box>.lock` beside each
/// box, because the directory of an app that the system killed has them (v2
/// never closes a box): a reader that opens a box through Hive's file backend
/// would delete them, and a byte-identity check sees it.
///
/// A test file whose tests need a big shape more than once writes it once with
/// [V2Template.write] in `setUpAll` and copies it for each test.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha1, sha256;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds, episodeMarkKey;
import 'package:sky_test/sky_test.dart';

import '../support/v2/v2_storage_service.dart';

/// What a fixture directory holds.
enum V2Shape {
  /// `history_box` with 5,000 rows: 195 movies; 300 series (60 of them anime)
  /// with 4,499 `EP_` rows; one orphan `EP_` row whose title row was deleted;
  /// 5 titles of kind `other` saved with a season and episode and no `EP_` row,
  /// which v2's recorder does for content that is not a series; and 10 URLs
  /// over 250 characters, which v2 keys by their md5.
  largeHistory,

  /// `library_box` with 120 bookmarks, 3 of them under long URLs.
  bookmarks,

  /// `download_metadata_box` with 40 records over 12 titles, each with the
  /// whole item; one title's name holds an HTML entity, escaped once.
  downloads,

  /// `settings_box` and `extension_data_box`: every `PrefKeys` key but v3's
  /// own (the importer's two markers, `v2ImportVersion` and
  /// `v2ImportInterruptedLaunches`, and start-up's three `lastDevice` keys),
  /// with a non-default value,
  /// `custom_base_url_*`, search history, 300 episode-watch overrides, a sync
  /// outbox, four legacy plaintext tokens and the seven dead keys; and plugin
  /// data under the three key forms.
  settings,

  /// An empty directory: v2 never ran.
  emptyInstall,

  /// The five boxes, empty: v2 ran and nothing was saved.
  unusedInstall,

  /// [everything] with frame 1,200 of `history_box` garbled (its length field
  /// intact), the tail of `library_box` torn, and a `history_box.hive.corrupt-`
  /// file.
  partlyCorrupt,

  /// [largeHistory], [bookmarks], [downloads] and [settings] together.
  everything,
}

/// What the importer must produce from a fixture: the counts and values the
/// shape wrote, less what its damage destroyed.
///
/// A shape that leaves a field out gives it the empty value: 0, `''`, `null`,
/// `[]`, and the default for [downloadConcurrency].
@immutable
class V2Expect {
  const V2Expect({
    required this.titles,
    required this.episodes,
    required this.bookmarks,
    required this.downloadConcurrency,
    required this.sampleEpisodePosition,
    required this.sampleEpisodeUrl,
    required this.plaintextTrakt,
    required this.allTitleUrls,
    required this.playerKeys,
    required this.extensionKeys,
    required this.overrideKeys,
    required this.taskIds,
    required this.allEpisodes,
    required this.fallbackProbes,
  });

  /// Title rows in `history_box`: what `getWatchHistory` returns.
  final int titles;

  /// `EP_` rows in `history_box`, the orphan's included: one for each episode
  /// played.
  final int episodes;

  /// Rows in `library_box`.
  final int bookmarks;

  /// What `getDownloadConcurrency` reads: 7 where the settings were written,
  /// else v2's default of 3.
  final int downloadConcurrency;

  /// The position of [sampleEpisodeUrl]'s `EP_` row, which is not the position
  /// of its title row, so an answer taken from the title row shows.
  final int sampleEpisodePosition;

  /// An episode, other than the last one watched, of a series with several: the
  /// title row has moved on to a later episode.
  final String sampleEpisodeUrl;

  /// The legacy plaintext `trakt_access_token` in `settings_box`.
  final String? plaintextTrakt;

  /// The URL of every title row, in the order they were saved. A title is a
  /// movie, a series or one of the `other` titles; the orphan's title row is
  /// gone and is not here.
  final List<String> allTitleUrls;

  /// The `settings_box` keys that v2 reads by name through
  /// `getPlayerSetting`: the 37 `player_*` keys, `episode_sort_ascending`, and
  /// the `custom_base_url_<package>` keys (which `getCustomBaseUrl` reads under
  /// the same names). The dead keys are not here: they are not imported.
  final List<String> playerKeys;

  /// The `extension_data_box` keys: `<namespace>::<key>`, `<package>:<key>`,
  /// `<package>:_provider_enabled_<id>` and one flat key from before keys were
  /// attributed.
  final List<String> extensionKeys;

  /// The keys of the episode-watch marks: the sha256 keys inside the JSON map
  /// that v2 keeps under `episode_watch_overrides_v1`.
  final List<String> overrideKeys;

  /// The download task ids, the keys of `download_metadata_box`.
  final List<String> taskIds;

  /// Every `EP_` row: the episode's URL, its title's URL (the orphan's is not
  /// in [allTitleUrls]), and the season and episode the row records.
  ///
  /// Twelve series come from a provider that numbers no episode. v2's player
  /// writes such an episode as season 0 and episode 0 (what `Episode` defaults
  /// to), and that is what ten of them have; the other two, which were saved
  /// with no numbers at all, have null for both. A row has both or neither.
  final List<({String url, String titleUrl, int? season, int? episode})>
  allEpisodes;

  /// Episode URLs that have no `EP_` row, each asked about a title that has a
  /// title row: the probes of v2's fallback in `getEpisodePosition` and
  /// `getEpisodeDuration`. With no `EP_` row v2 answers from the title row,
  /// but only when neither number asked is null and both equal the title row's.
  ///
  /// A probe whose season and episode match its title row's reads back the
  /// title's position and duration; one that does not reads 0. A shape with
  /// the history has both kinds, 7 that match and 13 that do not.
  ///
  /// Most probes are of the `other` titles, which v2's recorder saves with a
  /// season and episode and no `EP_` row, so for them the fallback is the only
  /// way to a position. The rest are of series: one whose title row is on its
  /// last episode, one that numbers nothing (0 and 0), and one saved with null.
  final List<({String url, String titleUrl, int? season, int? episode})>
  fallbackProbes;
}

/// A v2 install written into a directory, and what the importer must make of
/// it.
class V2Fixture {
  V2Fixture._(this.expect);

  /// What the importer must produce from the directory.
  final V2Expect expect;

  /// Writes [shape] into [dir], which is created when it is not there and is
  /// meant to be empty and the test's own.
  ///
  /// Points path_provider at [dir] (see [mockPathProvider]) and leaves it there.
  /// Closes Hive before it returns.
  static Future<V2Fixture> write(Directory dir, V2Shape shape) async {
    // Boxes a test left open would take these writes into their own directory.
    await Hive.close();
    dir.createSync(recursive: true);
    mockPathProvider(dir);

    final written = _Written();
    if (shape == V2Shape.emptyInstall) return V2Fixture._(written.build());

    final parts = _partsOf(shape);
    final storage = V2StorageService();
    _OpenHistory? openHistory;
    List<String>? openLibraryKeys;
    try {
      await storage.init();
      if (parts.contains(_Part.history)) await _writeHistory(storage, written);
      if (parts.contains(_Part.bookmarks)) {
        await _writeBookmarks(storage, written);
      }
      if (parts.contains(_Part.downloads)) {
        await _writeDownloads(storage, written);
      }
      if (parts.contains(_Part.settings)) {
        await _writeSettings(storage, written);
      }
      if (shape == V2Shape.partlyCorrupt) {
        // What the damage destroys is worked out from the boxes as v2 left
        // them, while they are open.
        openHistory = _OpenHistory.read(
          Hive.box<dynamic>(V2StorageService.kHistoryBox),
        );
        openLibraryKeys = [
          for (final key in Hive.box<dynamic>(
            V2StorageService.kLibraryBox,
          ).keys)
            key as String,
        ];
      }
    } finally {
      await Hive.close();
    }
    writeLockFiles(dir);
    if (shape == V2Shape.partlyCorrupt) {
      _damage(dir, written, openHistory!, openLibraryKeys!);
    }
    return V2Fixture._(written.build());
  }

  /// Points path_provider's application support directory at [dir], which is
  /// where `V2StorageService.init` opens its boxes. [write] does this.
  ///
  /// Registers [restorePathProvider] with `addTearDown`, so a test file that
  /// forgets to restore the mock cannot leak it: it goes when the test ends,
  /// and from a `setUpAll` when the suite does. Outside a test or a set-up
  /// there is nowhere to register it, and the caller restores.
  static void mockPathProvider(Directory dir) {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          _pathProviderChannel,
          (MethodCall call) async => dir.path,
        );
    try {
      addTearDown(restorePathProvider);
    } on StateError {
      // addTearDown() may only be called within a test.
    }
  }

  /// Takes the path_provider mock away. [mockPathProvider] arranges for it at
  /// the end of the test; call it earlier to have the mock gone before then.
  static void restorePathProvider() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, null);
  }
}

/// What a shape is made of.
enum _Part { history, bookmarks, downloads, settings }

Set<_Part> _partsOf(V2Shape shape) => switch (shape) {
  V2Shape.largeHistory => {_Part.history},
  V2Shape.bookmarks => {_Part.bookmarks},
  V2Shape.downloads => {_Part.downloads},
  V2Shape.settings => {_Part.settings},
  V2Shape.emptyInstall || V2Shape.unusedInstall => const {},
  V2Shape.partlyCorrupt || V2Shape.everything => {..._Part.values},
};

/// A shape written once and copied into each test's own directory.
///
/// Writing [V2Shape.everything] takes one to two seconds, and several on a cold
/// start, because v2 saves each row with an awaited `put` of its own. Copying it
/// takes a few milliseconds. A test file with several tests that need a big shape
/// writes it once and copies it for each:
///
/// ```dart
/// late V2Template template;
/// setUpAll(() async => template = await V2Template.write(V2Shape.everything));
/// tearDownAll(() => template.delete());
/// // in a test:
/// final f = await template.copyTo(dir);
/// ```
class V2Template {
  V2Template._(this._source, this.expect);

  final Directory _source;

  /// What the importer must produce from a copy.
  final V2Expect expect;

  /// Writes [shape] into a directory of its own under the system temporary
  /// directory, for [copyTo]. Call it in `setUpAll`, and [delete] in
  /// `tearDownAll`.
  ///
  /// Leaves path_provider as it found it: with no mock.
  static Future<V2Template> write(V2Shape shape) async {
    final source = Directory.systemTemp.createTempSync(
      'v2_template_${shape.name}_',
    );
    try {
      final fixture = await V2Fixture.write(source, shape);
      return V2Template._(source, fixture.expect);
    } catch (_) {
      source.deleteSync(recursive: true);
      rethrow;
    } finally {
      V2Fixture.restorePathProvider();
    }
  }

  /// Copies the template into [dir], which is created when it is not there and
  /// is meant to be empty and the test's own, and points path_provider at it as
  /// [V2Fixture.write] does.
  ///
  /// The files are copied as they are, `.lock` files included. They have new
  /// modified times.
  Future<V2Fixture> copyTo(Directory dir) async {
    await Hive.close();
    dir.createSync(recursive: true);
    for (final entity in _source.listSync(followLinks: false)) {
      if (entity is! File) continue;
      entity.copySync(
        '${dir.path}${Platform.pathSeparator}${entity.uri.pathSegments.last}',
      );
    }
    V2Fixture.mockPathProvider(dir);
    return V2Fixture._(expect);
  }

  /// Deletes the template's directory.
  void delete() {
    if (_source.existsSync()) _source.deleteSync(recursive: true);
  }
}

const MethodChannel _pathProviderChannel = MethodChannel(
  'plugins.flutter.io/path_provider',
);

/// What a part writer records for [V2Expect].
final class _Written {
  int titles = 0;
  int episodes = 0;
  int bookmarks = 0;
  int downloadConcurrency = 3;
  int sampleEpisodePosition = 0;
  String sampleEpisodeUrl = '';
  String? plaintextTrakt;
  final List<String> allTitleUrls = [];
  final List<String> playerKeys = [];
  final List<String> extensionKeys = [];
  final List<String> overrideKeys = [];
  final List<String> taskIds = [];
  final List<({String url, String titleUrl, int? season, int? episode})>
  allEpisodes = [];
  final List<({String url, String titleUrl, int? season, int? episode})>
  fallbackProbes = [];

  V2Expect build() => V2Expect(
    titles: titles,
    episodes: episodes,
    bookmarks: bookmarks,
    downloadConcurrency: downloadConcurrency,
    sampleEpisodePosition: sampleEpisodePosition,
    sampleEpisodeUrl: sampleEpisodeUrl,
    plaintextTrakt: plaintextTrakt,
    allTitleUrls: List.unmodifiable(allTitleUrls),
    playerKeys: List.unmodifiable(playerKeys),
    extensionKeys: List.unmodifiable(extensionKeys),
    overrideKeys: List.unmodifiable(overrideKeys),
    taskIds: List.unmodifiable(taskIds),
    allEpisodes: List.unmodifiable(allEpisodes),
    fallbackProbes: List.unmodifiable(fallbackProbes),
  );
}

// ---------------------------------------------------------------------------
// Small helpers.

String _n(int value, [int width = 3]) => value.toString().padLeft(width, '0');

/// [base] stretched to exactly [length] characters with a token-like query, for
/// the URLs that v2 keys by their md5 (over 250 characters) and the ones on the
/// edge of it. Different bases give different URLs.
String _stretch(String base, int length) {
  assert(base.length + 7 < length, 'the base leaves room for the query');
  const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final out = StringBuffer(base)..write('?token=');
  var i = 0;
  while (out.length < length) {
    out.write(alphabet[(i++ * 7 + base.length) % alphabet.length]);
  }
  return out.toString();
}

/// A neutral title, `<kind> 007`. Every tenth has accents and non-Latin
/// letters, because titles are not all ASCII.
String _title(String kind, int i) =>
    i % 10 == 7 ? '$kind ${_n(i)} · Épisode ñ 日本' : '$kind ${_n(i)}';

String _description(String what, int i) =>
    'A fixture description of $what $i. It runs on for a second sentence, as '
    'a real synopsis does, so that a row has a realistic size.';

// ---------------------------------------------------------------------------
// largeHistory.

/// Two movies for every three series would be 200; the last 5 are left out, so
/// that with the 5 `other` titles the history is the 5,000 rows of the brief,
/// and no frame before the last series moves.
const int _movieCount = 195;
const int _seriesCount = 300;

/// `EP_` rows of the 300 series, not counting the orphan's.
const int _seriesEpisodeRows = 4499;

/// The series after which the orphan is saved, so that its episode row sits in
/// the middle of the file. The delete of its title row is the file's last frame.
const int _orphanAfterSeries = 150;

/// The 301st series: its title row is deleted and its episode row stays.
const int _orphanSeries = _seriesCount;

/// The series whose second-to-last episode is the sample.
const int _sampleSeries = 111;

/// The titles of kind `other`, by the season and episode their title row
/// records. v2's recorder saves content that is not a series with the season and
/// episode of what was played and no episode URL, so each has a title row and no
/// `EP_` row. The third has the numbers an unnumbered `Episode` defaults to.
const List<({int season, int episode})> _otherTitleNumbers = [
  (season: 1, episode: 3),
  (season: 2, episode: 10),
  (season: 0, episode: 0),
  (season: 5, episode: 1),
  (season: 1, episode: 1),
];

/// Of the twelve unnumbered series (every 25th from the 25th), the first two
/// were saved with no numbers at all; the rest as season 0, episode 0.
const List<int> _nullNumberedSeries = [24, 49];

/// One series each way, for the probes of the fallback: saved as 0 and 0, and
/// saved with null.
const int _zeroNumberedSeries = 74;

/// The URLs with an exact number of characters, by movie, by series, and by
/// (series, episode index). v2 keys a URL of 251 characters or more by its md5,
/// and a URL of 250 or fewer by itself: 250 is the longest that is its own key.
const Map<int, int> _movieUrlLengths = {40: 251, 120: 300};
const Map<int, int> _seriesUrlLengths = {25: 255, 77: 250, 150: 400, 270: 500};
const Map<(int, int), int> _episodeUrlLengths = {
  (60, 3): 251,
  (90, 2): 260,
  (100, 1): 250,
  (200, 5): 300,
  (230, 1): 350,
  (280, 4): 480,
};

String _movieUrl(int j) {
  final base = 'https://films.example.test/movie/${_n(j)}';
  final length = _movieUrlLengths[j];
  return length == null ? base : _stretch(base, length);
}

String _seriesUrl(int i) {
  final base = 'https://series.example.test/show/${_n(i)}';
  final length = _seriesUrlLengths[i];
  return length == null ? base : _stretch(base, length);
}

String _episodeUrl(int i, int k) {
  final base = 'https://series.example.test/show/${_n(i)}/watch/${_n(k, 2)}';
  final length = _episodeUrlLengths[(i, k)];
  return length == null ? base : _stretch(base, length);
}

/// How many episodes each series watched: 1 to 29, then the rest of the 4,499
/// for the last.
List<int> _episodeCounts() {
  final counts = [for (var i = 0; i < _seriesCount - 1; i++) 1 + (i * 7) % 29];
  final rest = _seriesEpisodeRows - counts.fold<int>(0, (a, b) => a + b);
  if (rest < 1) throw StateError('the episode counts overshoot $rest');
  return [...counts, rest];
}

/// The season and episode that episode [k] of series [i] is saved with.
///
/// A provider that numbers its episodes gives 12 to a season. Twelve series
/// (every 25th from the 25th) come from one that numbers none: v2's player
/// writes those episodes as season 0 and episode 0, what `Episode` defaults to,
/// and two of the twelve were saved with no numbers at all.
({int? season, int? episode}) _numbers(int i, int k) {
  if (i % 25 != 24) return (season: k ~/ 12 + 1, episode: k % 12 + 1);
  return _nullNumberedSeries.contains(i)
      ? (season: null, episode: null)
      : (season: 0, episode: 0);
}

Future<void> _writeHistory(V2StorageService storage, _Written out) async {
  final counts = _episodeCounts();
  var movie = 0;
  for (var i = 0; i < _seriesCount; i++) {
    // Two movies for every three series, until there are 195: the last series
    // have none before them.
    if (i % 3 != 2 && movie < _movieCount) {
      await _saveMovie(storage, out, movie++);
    }
    await _saveSeries(storage, out, i, counts[i]);
    if (i == _orphanAfterSeries) {
      await _saveSeries(storage, out, _orphanSeries, 1);
    }
  }
  if (movie != _movieCount) throw StateError('wrote $movie movies');
  for (var j = 0; j < _otherTitleNumbers.length; j++) {
    await _saveOtherTitle(storage, out, j);
  }
  _probeSeries(counts, out);

  // The orphan's title row goes by a raw delete: v2's own removeFromHistory
  // takes the episode rows with it, and only a box that crashed half-way
  // through leaves them.
  final box = Hive.box<dynamic>(V2StorageService.kHistoryBox);
  final orphanTitle = _seriesUrl(_orphanSeries);
  if (!box.containsKey(orphanTitle)) {
    throw StateError('the orphan title row is not there to delete');
  }
  await box.delete(orphanTitle);

  // The brief's arithmetic, checked: 195 movies, 5 other titles, 300 series,
  // 4,499 episode rows and the orphan's make 5,000 rows.
  final others = _otherTitleNumbers.length;
  if (box.length != 5000 ||
      out.titles != _movieCount + _seriesCount + others ||
      out.episodes != _seriesEpisodeRows + 1) {
    throw StateError(
      'the history is ${box.length} rows, ${out.titles} titles and '
      '${out.episodes} episodes',
    );
  }
}

Future<void> _saveMovie(V2StorageService storage, _Written out, int j) async {
  final url = _movieUrl(j);
  final item = MultimediaItem(
    title: _title('Film', j),
    url: url,
    posterUrl: 'https://img.example.test/film/${_n(j)}/poster.jpg',
    bannerUrl: j % 4 == 0
        ? null
        : 'https://img.example.test/film/${_n(j)}/banner.jpg',
    description: j % 6 == 0 ? null : _description('film', j),
    provider: j % 5 == 0
        ? null
        : (j.isEven ? 'Sample Source A' : 'Sample Source B'),
    tmdbId: j % 7 == 0 ? null : 100000 + j,
    imdbId: j % 7 == 0 ? null : 'tt${_n(1000000 + j, 7)}',
  );
  final duration = 6000000 + (j * 37000) % 3000000;
  final position = duration * (5 + (j * 13) % 90) ~/ 100;
  await storage.saveProgress(
    item,
    position,
    duration,
    lastStreamUrl:
        'https://cdn.example.test/hls/film/${_n(j)}/index.m3u8'
        '?sig=${(j * 7919).toRadixString(16)}',
  );
  out.titles++;
  out.allTitleUrls.add(url);
}

/// Saves the `other` title [j] as v2's recorder saves content that is not a
/// series (`playback_progress.dart`): with the season and episode of what was
/// played and no episode URL, so Hive gets a title row and no `EP_` row. Then
/// adds its probes of the fallback, which no URL of its own could answer: the
/// same numbers under another URL, which v2 answers from the title row; the next
/// episode and the next season, which it does not; and, for the first title, a
/// probe with no numbers.
Future<void> _saveOtherTitle(
  V2StorageService storage,
  _Written out,
  int j,
) async {
  final (:season, :episode) = _otherTitleNumbers[j];
  final url = 'https://clips.example.test/other/${_n(j)}';
  final item = MultimediaItem(
    title: _title('Clip', j),
    url: url,
    posterUrl: 'https://img.example.test/other/${_n(j)}/poster.jpg',
    description: _description('clip', j),
    contentType: MultimediaContentType.other,
    provider: 'Sample Source A',
  );
  final duration = 900000 + j * 60000;
  final position = duration * (30 + j * 11) ~/ 100;
  await storage.saveProgress(
    item,
    position,
    duration,
    lastStreamUrl:
        'https://cdn.example.test/hls/other/${_n(j)}/index.m3u8'
        '?sig=${(j * 7919).toRadixString(16)}',
    lastEpisodeUrl: null,
    season: season,
    episode: episode,
    episodeTitle: 'Part $episode',
    episodePosterUrl: 'https://img.example.test/other/${_n(j)}/part.jpg',
  );
  out.titles++;
  out.allTitleUrls.add(url);
  out.fallbackProbes.addAll([
    (url: '$url/part-again', titleUrl: url, season: season, episode: episode),
    (
      url: '$url/part-next',
      titleUrl: url,
      season: season,
      episode: episode + 1,
    ),
    (
      url: '$url/part-next-season',
      titleUrl: url,
      season: season + 1,
      episode: episode,
    ),
    if (j == 0)
      (url: '$url/part-unnumbered', titleUrl: url, season: null, episode: null),
  ]);
}

/// Probes of the fallback against series. A series has an `EP_` row for each
/// episode played, so it reaches the fallback only through a URL it has no row
/// for, as when another provider lists an episode it was watched through.
void _probeSeries(List<int> counts, _Written out) {
  void probe(int i, String name, int? season, int? episode) {
    final titleUrl = _seriesUrl(i);
    out.fallbackProbes.add((
      url: '$titleUrl/watch/$name',
      titleUrl: titleUrl,
      season: season,
      episode: episode,
    ));
  }

  // The title row is on the last episode played. The same numbers under another
  // URL match it, and the episode before does not.
  final now = _numbers(_sampleSeries, counts[_sampleSeries] - 1);
  probe(_sampleSeries, 'again', now.season, now.episode);
  probe(_sampleSeries, 'earlier', now.season, now.episode! - 1);
  // A series saved as season 0, episode 0 matches any URL asked as 0 and 0, and
  // one saved with null does not match 0 and 0.
  probe(_zeroNumberedSeries, 'again', 0, 0);
  probe(_nullNumberedSeries.first, 'again', 0, 0);
}

/// Saves series [i] as the user watched it: [count] episodes in order, one
/// `saveProgress` each, so the title row is saved [count] times and ends on the
/// last episode, and every episode but that one finished.
Future<void> _saveSeries(
  V2StorageService storage,
  _Written out,
  int i,
  int count,
) async {
  final isOrphan = i == _orphanSeries;
  final anime = i % 5 == 4;
  final addon = i % 4 == 3;
  final titleUrl = _seriesUrl(i);
  final item = MultimediaItem(
    title: _title(anime ? 'Anime' : 'Series', i),
    url: titleUrl,
    posterUrl: 'https://img.example.test/series/${_n(i)}/poster.jpg',
    bannerUrl: i % 3 == 0
        ? null
        : 'https://img.example.test/series/${_n(i)}/banner.jpg',
    description: i % 6 == 0 ? null : _description('series', i),
    contentType: anime
        ? MultimediaContentType.anime
        : MultimediaContentType.series,
    provider: addon ? null : (i.isEven ? 'Sample Source A' : 'Sample Source B'),
    tmdbId: i % 7 == 0 ? null : 200000 + i,
    imdbId: i % 7 == 0 ? null : 'tt${_n(3000000 + i, 7)}',
    source: addon ? 'addon' : null,
    addonUrl: addon ? 'https://addon.example.test/manifest.json' : null,
    addonType: addon ? 'series' : null,
  );
  final duration = switch (i % 3) {
    0 => 1320000,
    1 => 2580000,
    _ => 2940000,
  };
  for (var k = 0; k < count; k++) {
    final last = k == count - 1;
    // An episode watched through ends a few seconds short; the one the user is
    // on is part-way.
    final position = last
        ? duration * (20 + (i * 7) % 60) ~/ 100
        : duration - 1000 * (5 + (i + k) % 40);
    final (:season, :episode) = _numbers(i, k);
    final episodeUrl = _episodeUrl(i, k);
    await storage.saveProgress(
      item,
      position,
      duration,
      // Some rows were saved before a stream was resolved, and some episodes
      // have no title or picture of their own.
      lastStreamUrl: (i * 31 + k) % 17 == 0
          ? null
          : 'https://cdn.example.test/hls/series/${_n(i)}/${_n(k, 2)}/index.m3u8'
                '?sig=${(i * 7919 + k * 104729).toRadixString(16)}',
      lastEpisodeUrl: episodeUrl,
      season: season,
      episode: episode,
      episodeTitle: (i + k) % 9 == 0 ? null : 'Episode ${k + 1}',
      episodePosterUrl: (i + k) % 4 == 0
          ? null
          : 'https://img.example.test/series/${_n(i)}/e${_n(k, 2)}.jpg',
    );
    out.episodes++;
    out.allEpisodes.add((
      url: episodeUrl,
      titleUrl: titleUrl,
      season: season,
      episode: episode,
    ));
    if (i == _sampleSeries && k == count - 2) {
      out.sampleEpisodeUrl = episodeUrl;
      out.sampleEpisodePosition = position;
    }
  }
  if (!isOrphan) {
    out.titles++;
    out.allTitleUrls.add(titleUrl);
  }
}

// ---------------------------------------------------------------------------
// bookmarks.

const int _bookmarkCount = 120;
const Map<int, int> _bookmarkUrlLengths = {10: 251, 60: 300, 110: 480};

Future<void> _writeBookmarks(V2StorageService storage, _Written out) async {
  for (var i = 0; i < _bookmarkCount; i++) {
    final kind = i % 3;
    final host = switch (kind) {
      0 => 'films',
      1 => 'series',
      _ => 'toons',
    };
    final base = 'https://$host.example.test/library/${_n(i)}';
    final length = _bookmarkUrlLengths[i];
    await storage.addToLibrary(
      MultimediaItem(
        title: _title('Saved', i),
        url: length == null ? base : _stretch(base, length),
        posterUrl: 'https://img.example.test/library/${_n(i)}/poster.jpg',
        bannerUrl: i % 4 == 0
            ? null
            : 'https://img.example.test/library/${_n(i)}/banner.jpg',
        description: i % 5 == 0 ? null : _description('bookmark', i),
        contentType: switch (kind) {
          0 => MultimediaContentType.movie,
          1 => MultimediaContentType.series,
          _ => MultimediaContentType.anime,
        },
        provider: i % 3 == 2 ? null : 'Sample Source A',
      ),
    );
  }
  out.bookmarks = _bookmarkCount;
}

// ---------------------------------------------------------------------------
// downloads.

/// Records per title: three films, then nine series. 40 records, 12 titles.
const List<int> _recordsPerTitle = [1, 1, 1, 9, 6, 5, 4, 4, 3, 2, 2, 2];

/// The title whose show gained a season part-way through its downloads, so its
/// later records carry a different item.
const int _growingTitle = 4;

/// The title whose name holds an HTML entity, escaped once, as a provider's
/// listing gives one: v2 stored it as it was, and `MultimediaItem.fromJson`
/// decodes it on every read of the record.
const int _entityTitle = 8;

Future<void> _writeDownloads(V2StorageService storage, _Written out) async {
  var task = 0;
  for (var t = 0; t < _recordsPerTitle.length; t++) {
    final records = _recordsPerTitle[t];
    for (var r = 0; r < records; r++) {
      // The growing title's first three downloads are of the show as it was.
      final grown = t == _growingTitle && r >= 3;
      final item = _downloadItem(t, grown: grown);
      final episodes = item.episodes;
      // The first series' last two records are of one episode: a download
      // that failed and was started again leaves the first task's metadata
      // behind.
      final index = t == 3 && r == records - 1 ? r - 1 : r;
      final episode = episodes == null
          ? null
          : episodes[index % episodes.length];
      final taskId = '${3173094402 + task * 7919}';
      await storage.saveDownloadMetadata(taskId, item, episode: episode);
      out.taskIds.add(taskId);
      task++;
    }
  }
  if (task != 40) throw StateError('wrote $task download records');
}

MultimediaItem _downloadItem(int t, {required bool grown}) {
  final movie = t < 3;
  final anime = t >= 9;
  final seasons = movie ? 0 : 1 + t % 3 + (grown ? 1 : 0);
  final perSeason = 6 + t % 5;
  final host = movie ? 'films' : (anime ? 'toons' : 'series');
  final url = 'https://$host.example.test/download/${_n(t)}';
  final episodes = [
    for (var s = 1; s <= seasons; s++)
      for (var e = 1; e <= perSeason; e++)
        Episode(
          name: 'Episode $e',
          url: '$url/s${s}e$e',
          season: s,
          episode: e,
          description: e.isOdd ? _description('episode', e) : null,
          posterUrl: 'https://img.example.test/download/${_n(t)}/s${s}e$e.jpg',
          headers: e % 4 == 0
              ? const {'Referer': 'https://series.example.test/'}
              : null,
          rating: 6.5 + (e % 7) / 4,
          runtime: 24 + e % 3,
          airDate: '2024-0${1 + s % 9}-${_n(1 + e, 2)}',
          airedAt: DateTime.utc(2024, 1 + s % 9, 1 + e),
          dubStatus: anime
              ? (e.isEven ? DubStatus.dubbed : DubStatus.subbed)
              : DubStatus.none,
          playbackPolicy: 'none',
          streams: e == 1
              ? [
                  StreamResult(
                    url: '$url/s${s}e$e/index.m3u8',
                    source: 'Main',
                    providerName: 'Sample Source A',
                    quality: 720,
                  ),
                ]
              : null,
        ),
  ];
  return MultimediaItem(
    title: t == _entityTitle
        ? '${_title('Series', t)} &amp; Specials'
        : _title(movie ? 'Film' : (anime ? 'Anime' : 'Series'), t),
    url: url,
    posterUrl: 'https://img.example.test/download/${_n(t)}/poster.jpg',
    bannerUrl: 'https://img.example.test/download/${_n(t)}/banner.jpg',
    logoUrl: t.isEven
        ? 'https://img.example.test/download/${_n(t)}/logo.png'
        : null,
    description: _description('download', t),
    contentType: movie
        ? MultimediaContentType.movie
        : (anime ? MultimediaContentType.anime : MultimediaContentType.series),
    episodes: movie ? null : episodes,
    provider: 'Sample Source A',
    headers: const {
      'User-Agent': 'FixtureAgent/1.0',
      'Referer': 'https://series.example.test/',
    },
    year: 2010 + t,
    score: 6.1 + t / 10,
    duration: movie ? 112 : 24,
    status: movie
        ? ShowStatus.completed
        : (t.isEven ? ShowStatus.ongoing : ShowStatus.completed),
    tags: const ['Drama', 'Mystery', 'Sample'],
    contentRating: 'TV-14',
    cast: [
      for (var a = 0; a < 5; a++)
        Actor(
          name: 'Actor ${_n(t * 10 + a)}',
          image: 'https://img.example.test/people/${_n(t * 10 + a)}.jpg',
          role: a < 2 ? 'Main' : 'Supporting',
          roleIsEnum: a < 2,
          voiceActor: anime && a < 2
              ? Actor(
                  name: 'Voice ${_n(t * 10 + a)}',
                  image:
                      'https://img.example.test/people/v${_n(t * 10 + a)}.jpg',
                  role: 'Voice',
                )
              : null,
        ),
    ],
    trailers: [
      Trailer(
        url: 'https://video.example.test/trailer/${_n(t)}.mp4',
        headers: const {'Referer': 'https://video.example.test/'},
        raw: true,
        referer: 'https://video.example.test/',
      ),
      Trailer(url: 'https://video.example.test/teaser/${_n(t)}'),
    ],
    recommendations: [
      for (var r = 0; r < 4; r++)
        MultimediaItem(
          title: _title('Related', t * 10 + r),
          url: 'https://series.example.test/related/${_n(t * 10 + r)}',
          posterUrl: 'https://img.example.test/related/${_n(t * 10 + r)}.jpg',
          contentType: r.isEven
              ? MultimediaContentType.series
              : MultimediaContentType.movie,
          year: 2000 + r,
          score: 7.0 + r / 10,
          tmdbId: 400000 + t * 10 + r,
        ),
    ],
    syncData: {
      'mal': '${40000 + t}',
      'anilist': '${50000 + t}',
      'tmdb': '${300000 + t}',
      'imdb': 'tt${_n(5000000 + t, 7)}',
    },
    playbackPolicy: t == 6 ? 'VPN' : 'none',
    nextAiring: movie
        ? null
        : NextAiring(
            episode: perSeason + 1,
            unixTime: 1900000000 + t,
            season: seasons,
          ),
    comingSoon: t == 11,
    seasonNames: movie
        ? null
        : [
            for (var s = 1; s <= seasons; s++)
              SeasonName(season: s, name: 'Part $s', displaySeason: s),
          ],
    streams: [
      StreamResult(
        url: '$url/index.m3u8',
        source: 'Main',
        providerName: 'Sample Source A',
        quality: 1080,
        headers: const {'Referer': 'https://series.example.test/'},
        subtitles: [
          SubtitleFile(url: '$url/subs/en.vtt', label: 'English', lang: 'en'),
          SubtitleFile(url: '$url/subs/hi.vtt', label: 'Hindi', lang: 'hi'),
        ],
      ),
      StreamResult(
        url: '$url/protected.mpd',
        source: 'Backup',
        providerName: 'Sample Source B',
        quality: 0,
        drmKid: '00112233445566778899aabbccddeeff',
        drmKey: 'ffeeddccbbaa99887766554433221100',
        licenseUrl: 'https://license.example.test/key',
      ),
    ],
    tmdbId: 300000 + t,
    imdbId: 'tt${_n(5000000 + t, 7)}',
    source: t.isOdd ? 'addon' : null,
    addonUrl: t.isOdd ? 'https://addon.example.test/manifest.json' : null,
    streamAddonUrl: t == 5 ? 'https://addon2.example.test/manifest.json' : null,
    addonType: t.isOdd ? (movie ? 'movie' : 'series') : null,
  );
}

// ---------------------------------------------------------------------------
// settings.

/// The settings that v2 reads through `getPlayerSetting`, with a value that is
/// not the default. `episode_sort_ascending` is written by the details screen
/// through the same call.
const Map<String, Object> _playerSettings = {
  'player_gesture_left': 'volume',
  'player_gesture_right': 'none',
  'player_double_tap': false,
  'player_swipe_seek': false,
  'player_seek_duration': 15,
  'player_default_resize': 'Zoom',
  'player_sub_size': 28.0,
  'player_sub_color': 0xFFFFEB3B,
  'player_sub_bg': 0x80000000,
  'player_sub_bg_opacity': 0.6,
  'player_sub_outline': 'thick',
  'player_sub_raise': 0.1,
  'player_sub_bold': true,
  'player_sub_font': 'serif',
  'player_sub_text_opacity': 0.75,
  'player_sub_encoding': 'Windows-1251',
  'player_subtitle_default': 'off',
  'player_audio_language': 'ja',
  'player_hw_dec': false,
  'player_preferred': 'sample-player',
  'player_wifi_quality': 'q720',
  'player_mobile_quality': 'q480',
  'player_quality_filter_mode': 'atOrAbove',
  'player_buffer_override_mb': 256,
  'player_max_volume': 150,
  'player_show_remaining': true,
  'player_show_volume': false,
  'player_show_pip': false,
  'player_show_resize': false,
  'player_show_rotate': false,
  'player_show_playback_speed': false,
  'player_show_episodes': false,
  'player_os_user': 'fixture-os-user',
  'player_os_key': 'fixture-os-api-key',
  'player_subdl_email': 'fixture@example.test',
  'player_subdl_key': 'fixture-subdl-api-key',
  'player_ss_key': 'fixture-subsource-api-key',
  'episode_sort_ascending': false,
};

/// Packages with a base URL the user set.
const Map<String, String> _customBaseUrls = {
  'com.example.alpha': 'https://alpha.example.test/',
  'com.example.beta': 'https://beta.example.test:8443/api',
  'com.example.gamma': 'http://gamma.example.test/base',
};

/// Tokens as they were before they moved to the secure store: v2 reads a
/// plaintext copy once, moves it and deletes it.
const Map<String, String> _legacyTokens = {
  'trakt_access_token': 'legacy-access-token-0001',
  'simkl_access_token': 'legacy-access-token-0002',
  'mal_access_token': 'legacy-access-token-0003',
  'anilist_access_token': 'legacy-access-token-0004',
};

/// What no v2 code reads or writes any more: they are kept in a box that was
/// written by an older build (`player_settings_provider.dart:166-192,535`).
const Map<String, Object> _deadKeys = {
  'player_readahead': 30,
  'player_hdr_mode': 'auto',
  'player_hdr_compute_peak': true,
  'player_hdr_target_peak': 400,
  'player_tone_map': 'bt.2390',
  'player_inverse_tone_map': false,
  'player_network_buffer_mb': 128,
};

Future<void> _writeSettings(V2StorageService storage, _Written out) async {
  await storage.saveThemeMode('dark');
  await storage.setSidebarExpanded(true);
  await storage.setFullScreenMode(false);
  await storage.setDeclinedUpdateTag('v2.8.0');
  await storage.setDefaultHomeScreen('/library');
  await storage.setDownloadDirectory('/data/fixture/downloads');
  await storage.setDownloadConcurrency(7);
  await storage.setDownloadChunks(4);
  await storage.setTitlePosition('inside');
  await storage.setDevLoadAssets(true);
  await storage.setDevQoeLog(true);
  // v2.9.1's developer switch, on by default, which the fixture turns off. By
  // its name: nothing here writes it any more.
  await Hive.box<dynamic>(V2StorageService.kSettingsBox)
      .put('dev_use_loader', false);
  await storage.setActiveProviderId('sample.provider.alpha');
  // A ProviderType name: v2 reads back any other word as no filter at all.
  await storage.setHomeCategory('series');
  await storage.setLanguage('kn');
  await storage.setExploreLanguage('ja-JP');
  await storage.setWatchHistoryEnabled(false);
  await storage.setAlwaysOnTop(true);
  await storage.setGithubProxyEnabled(true);
  await storage.setIntroDbIntegrationEnabled(true);
  await storage.setAnimeSkipIntegrationEnabled(true);
  await storage.setString('tmdb_api_key', 'fixture-api-key-0123456789abcdef');
  out.downloadConcurrency = 7;

  for (final MapEntry(:key, :value) in _playerSettings.entries) {
    await storage.setPlayerSetting(key, value);
    out.playerKeys.add(key);
  }
  for (final MapEntry(:key, :value) in _customBaseUrls.entries) {
    await storage.setCustomBaseUrl(key, value);
    out.playerKeys.add('custom_base_url_$key');
  }

  await _writeSearchHistory(storage);
  await _writeOverrides(storage, out);
  await _writeOutbox(storage);

  for (final MapEntry(:key, :value) in _legacyTokens.entries) {
    await storage.setString(key, value);
  }
  out.plaintextTrakt = _legacyTokens['trakt_access_token'];

  final settings = Hive.box<dynamic>(V2StorageService.kSettingsBox);
  for (final MapEntry(:key, :value) in _deadKeys.entries) {
    await settings.put(key, value);
  }

  await _writeExtensionData(storage, out);
}

/// The list v2's own `SearchHistory` left after searches typed one after
/// another: `Fixture query 01` to `Fixture query 64`, then
/// `'  fixture QUERY 40  '`, `'FIXTURE query 55'` and one of spaces. It trimmed
/// each, moved a repeat that differs only in case to the front with the casing
/// just typed, dropped the blank one and kept 50. Written out as those rules
/// give it, newest first, through `setSearchHistory`, where each of its writes
/// went (Ruling 3G-2).
Future<void> _writeSearchHistory(V2StorageService storage) =>
    storage.setSearchHistory(const [
      'FIXTURE query 55',
      'fixture QUERY 40',
      'Fixture query 64',
      'Fixture query 63',
      'Fixture query 62',
      'Fixture query 61',
      'Fixture query 60',
      'Fixture query 59',
      'Fixture query 58',
      'Fixture query 57',
      'Fixture query 56',
      'Fixture query 54',
      'Fixture query 53',
      'Fixture query 52',
      'Fixture query 51',
      'Fixture query 50',
      'Fixture query 49',
      'Fixture query 48',
      'Fixture query 47',
      'Fixture query 46',
      'Fixture query 45',
      'Fixture query 44',
      'Fixture query 43',
      'Fixture query 42',
      'Fixture query 41',
      'Fixture query 39',
      'Fixture query 38',
      'Fixture query 37',
      'Fixture query 36',
      'Fixture query 35',
      'Fixture query 34',
      'Fixture query 33',
      'Fixture query 32',
      'Fixture query 31',
      'Fixture query 30',
      'Fixture query 29',
      'Fixture query 28',
      'Fixture query 27',
      'Fixture query 26',
      'Fixture query 25',
      'Fixture query 24',
      'Fixture query 23',
      'Fixture query 22',
      'Fixture query 21',
      'Fixture query 20',
      'Fixture query 19',
      'Fixture query 18',
      'Fixture query 17',
      'Fixture query 16',
      'Fixture query 15',
    ]);

/// 300 marks, through v2's own `setManyWatched`, 200 watched and 100 marked
/// unwatched, over six of the history's series. One has five unnumbered
/// specials, which v2 keys by URL and name; one is anime with both dubs.
Future<void> _writeOverrides(V2StorageService storage, _Written out) async {
  for (var s = 0; s < 6; s++) {
    final mainUrl = _seriesUrl(s);
    final watched = s < 4;
    final episodes = <Episode>[];
    if (s == 4) {
      // Anime: 25 episodes, a dub and a sub of each.
      for (var e = 1; e <= 25; e++) {
        for (final dub in [DubStatus.dubbed, DubStatus.subbed]) {
          episodes.add(
            Episode(
              name: 'Episode $e',
              url: '$mainUrl/watch/$e-${dub.name}',
              season: 1,
              episode: e,
              dubStatus: dub,
            ),
          );
        }
      }
    } else {
      for (var e = 0; e < 50; e++) {
        // Series 3 ends with five specials that carry no episode number.
        final special = s == 3 && e >= 45;
        episodes.add(
          Episode(
            name: special ? 'Special ${e - 44}' : 'Episode ${e % 25 + 1}',
            url: '$mainUrl/watch/${_n(e, 2)}',
            season: special ? 0 : e ~/ 25 + 1,
            episode: special ? 0 : e % 25 + 1,
          ),
        );
      }
    }
    await storage.setEpisodeWatchOverrides({
      for (final episode in episodes) episodeMarkKey(mainUrl, episode): watched,
    });
  }
  final stored = jsonDecode(
    storage.getString('episode_watch_overrides_v1')!,
  ) as Map<String, dynamic>;
  if (stored.length != 300) {
    throw StateError('${stored.length} overrides, not 300');
  }
  out.overrideKeys.addAll(stored.keys);
}

/// Four tracking writes v2 had queued, in the form it kept them in: a JSON list
/// under one name of the settings box. The classes that wrote it are gone.
Future<void> _writeOutbox(V2StorageService storage) async {
  final at = DateTime.now().millisecondsSinceEpoch;
  Map<String, Object?> row(
    int session,
    String op,
    double progress,
    Map<String, Object?> item, [
    Map<String, Object?>? episode,
  ]) => {
    'key': [
      op,
      item['url'],
      '${episode?['season'] ?? -1}x${episode?['number'] ?? -1}',
      episode?['url'] ?? '',
      'fixture-session-$session',
    ].join('|'),
    'op': op,
    'progress': progress,
    'at': at,
    'attempts': 0,
    'next': 0,
    'delivered': const <String>[],
    'item': item,
    'episode': ?episode,
  };
  Map<String, Object?> series(int i) => {
    'title': _title('Series', i),
    'url': _seriesUrl(i),
    'type': 'series',
    'tmdbId': 200000 + i,
    'imdbId': 'tt${_n(3000000 + i, 7)}',
    'syncData': {'tmdb': '${200000 + i}', 'mal': '${60000 + i}'},
  };
  Map<String, Object?> episode(int i, int season, int number) => {
    'name': 'Episode $number',
    'url': _episodeUrl(i, number),
    'season': season,
    'number': number,
  };
  final film = {
    'title': _title('Film', 12),
    'url': _movieUrl(12),
    'type': 'movie',
    'tmdbId': 100012,
    'imdbId': 'tt${_n(1000012, 7)}',
    'syncData': null,
  };
  await storage.setString(
    'tracking_sync_outbox_v1',
    jsonEncode([
      row(1, 'markWatched', 1, series(3), episode(3, 1, 5)),
      row(2, 'scrobbleStop', 0.42, series(3), episode(3, 1, 6)),
      row(3, 'markWatched', 1, film),
      row(4, 'scrobbleStop', 0.91, series(4), episode(4, 2, 1)),
    ]),
  );
}

/// Plugin data under the three key forms v2 writes, and one flat key from
/// before keys were attributed. All values are strings, as v2's are.
Future<void> _writeExtensionData(V2StorageService storage, _Written out) async {
  final catalog = jsonEncode([
    for (var i = 0; i < 300; i++)
      {
        'id': 'item-${_n(i)}',
        'title': _title('Catalog', i),
        'url': 'https://films.example.test/catalog/${_n(i)}',
        'tags': ['sample', 'cached'],
      },
  ]);
  final entries = <String, String>{
    'com_example_alpha::watch_cursor': '42',
    'com_example_alpha::last_sync':
        '{"at":1700000000000,"ok":true,"items":[1,2,3]}',
    'com_example_alpha::catalog_cache': catalog,
    'com_example_alpha::empty': '',
    'com.example.alpha:preferred_server': 'server-2',
    'com.example.alpha:_provider_enabled_main': 'true',
    'com.example.alpha:_provider_enabled_extra': 'false',
    'com_example_beta::session': 'abc123',
    'com.example.beta:region': 'in',
    'com.example.beta:display_name': 'Beta · 日本語',
    'legacy_flat_key': 'before-attribution',
  };
  for (final MapEntry(:key, :value) in entries.entries) {
    await storage.setExtensionData(key, value);
    out.extensionKeys.add(key);
  }
}

// ---------------------------------------------------------------------------
// partlyCorrupt.

/// The frame of `history_box` the damage garbles.
const int _garbledHistoryFrame = 1200;

/// How many bytes the library box's tail is torn by: the last frame is left
/// without its end.
const int _tornTailBytes = 7;

/// `history_box` as v2 left it, read while it is open: what each key is.
class _OpenHistory {
  _OpenHistory._(this.rows);

  factory _OpenHistory.read(Box<dynamic> box) => _OpenHistory._({
    for (final key in box.keys.cast<String>())
      key: (
        episode: key.startsWith('EP_'),
        titleUrl: (box.get(key) as Map)['url'] as String,
        episodeUrl: (box.get(key) as Map)['lastEpisodeUrl'] as String?,
      ),
  });

  /// By Hive key.
  final Map<String, ({bool episode, String titleUrl, String? episodeUrl})> rows;
}

/// Garbles frame 1,200 of `history_box`, tears the tail of `library_box`, and
/// leaves `history_box.hive.corrupt-<ms>` beside them, then takes from
/// [written] what the importer will not find.
///
/// The frame is whatever sits at that index of the file, which is what v2's
/// writes and compactions made of it. A row is lost with its frame only when no
/// other frame of the file puts its key: the importer reads the frames that are
/// whole and replays them.
void _damage(
  Directory dir,
  _Written written,
  _OpenHistory history,
  List<String> libraryKeys,
) {
  final historyFile = File(
    '${dir.path}${Platform.pathSeparator}${V2StorageService.kHistoryBox}.hive',
  );
  final historyBytes = historyFile.readAsBytesSync();
  final frames = hiveFrames(historyBytes);
  if (frames.isEmpty ||
      frames.last.offset + frames.last.length != historyBytes.length) {
    throw StateError('history_box.hive does not end on a frame');
  }
  final target = frames[_garbledHistoryFrame];
  final targetKey = _stringKey(historyBytes, target);
  if (!hiveFrameHasValue(historyBytes, target)) {
    throw StateError('frame $_garbledHistoryFrame is a delete frame');
  }
  var putAgain = false;
  for (var i = 0; i < frames.length; i++) {
    if (i == _garbledHistoryFrame) continue;
    if (hiveFrameHasValue(historyBytes, frames[i]) &&
        _stringKey(historyBytes, frames[i]) == targetKey) {
      putAgain = true;
    }
  }
  final row = history.rows[targetKey];
  if (row != null && !putAgain) {
    if (row.episode) {
      written.episodes--;
      written.allEpisodes.removeWhere((e) => e.url == row.episodeUrl);
      if (row.episodeUrl == written.sampleEpisodeUrl) {
        throw StateError('the garbled frame is the sample episode');
      }
    } else {
      written.titles--;
      written.allTitleUrls.remove(row.titleUrl);
      written.fallbackProbes.removeWhere((p) => p.titleUrl == row.titleUrl);
    }
  }
  garbleFrameValue(historyFile, _garbledHistoryFrame);

  final libraryFile = File(
    '${dir.path}${Platform.pathSeparator}${V2StorageService.kLibraryBox}.hive',
  );
  final libraryBytes = libraryFile.readAsBytesSync();
  final libraryFrames = hiveFrames(libraryBytes);
  final lastKey = _stringKey(libraryBytes, libraryFrames.last);
  if (!libraryKeys.contains(lastKey)) {
    throw StateError('the last frame of library_box is not a live bookmark');
  }
  truncateTail(libraryFile, _tornTailBytes);
  written.bookmarks--;

  // A box v2 once could not open and moved aside: the start of a real box,
  // cut in the middle of a frame. The stamp is a file-name stamp, the
  // milliseconds v2 appends to the name of a box it moves aside, and no row's
  // timestamp. It is fixed so that the name is the same on every run, and
  // nothing reads it as a time: every time in a row is v2's own clock.
  writeQuarantined(
    dir,
    V2StorageService.kHistoryBox,
    stamp: 1700000000000,
    bytes: Uint8List.sublistView(
      historyBytes,
      0,
      frames[5].offset + frames[5].length ~/ 2,
    ),
  );
}

/// The key of [frame], which v2 always gives as a string.
String _stringKey(Uint8List bytes, HiveFrame frame) {
  final key = hiveFrameKey(bytes, frame);
  if (key is! String) {
    throw StateError('the box has an int key, which v2 never wrote');
  }
  return key;
}

// ---------------------------------------------------------------------------
// The legacy extension state (2C-10b).

/// A repository row the importer must write.
typedef V2ExpectedRepository = ({
  ExtensionSystem system,
  String url,
  String kind,
  String state,
  String? name,
  int position,
  bool enabled,
  DateTime? addedAt,
  DateTime? lastCheckedAt,
  DateTime? lastUpdatedAt,
  Object? listing,
});

/// A plugin row the importer must write.
typedef V2ExpectedPlugin = ({
  ExtensionId id,
  String? name,
  String? repositoryUrl,
  String? installedVersion,
  bool enabled,
  String? customBaseUrl,
  bool seen,
});

/// What the importer must make of the state [V2ExtensionFixture.write] left.
class V2ExtensionExpect {
  const V2ExtensionExpect({
    required this.repositories,
    required this.plugins,
    required this.failureIds,
    required this.failureVersions,
    required this.secrets,
    required this.data,
    required this.cloudStreamEnabled,
    required this.nuvioEnabled,
    required this.cloudStreamHomeProvider,
    required this.nuvioTmdbApiKey,
  });

  /// Every repository row, by system in position order.
  final List<V2ExpectedRepository> repositories;

  /// Every plugin row.
  final List<V2ExpectedPlugin> plugins;

  /// The extensions that have a `load` failure row, and the app version each
  /// failed under.
  final List<ExtensionId> failureIds;
  final List<String> failureVersions;

  /// Text that is in v2's state and in no failure message and no
  /// `ExtensionData` key: a key in an address. The add-on's key is in the
  /// Stremio row's `url` by design, as the address is the add-on's id.
  final List<String> secrets;

  /// The `ExtensionData` rows the step writes: each key, with the settings
  /// object v2 saved under it.
  final Map<String, Map<String, Object?>> data;

  final bool cloudStreamEnabled;
  final bool nuvioEnabled;
  final String cloudStreamHomeProvider;
  final String nuvioTmdbApiKey;
}

/// Repository addresses, plugin packages and scraper ids of the extension
/// state. Every host is on `*.example.test`; the two `secret` strings stand
/// for a key that v2 kept in an address, and no row may hold either.
const String _addonSecret = 'fixture-addon-key-9f3a1c';
const String _loadErrorSecret = 'fixture-load-token-77b2';

const String _skyRepoOne = 'https://repo-one.example.test/repo.json';
const String _skyRepoTwo = 'https://repo-two.example.test/repo.json';
const String _skyRepoBoth = 'https://both.example.test/repo.json';
const String _skyRepoGone = 'https://gone.example.test/repo.json';
const String _skyCollection = 'https://collection.example.test/list.json';

const String _csRepoOne = 'https://cs-one.example.test/repo.json';
const String _csRepoTwo = 'https://cs-two.example.test/repo.json';
const String _csRepoGone = 'https://cs-gone.example.test/repo.json';

const String _nuvioOne = 'https://nuvio-one.example.test/manifest.json';
const String _nuvioTwo = 'https://nuvio-two.example.test/manifest.json';

const String _addonOne =
    'https://addon-one.example.test/$_addonSecret/manifest.json';
const String _addonTwo = 'https://addon-two.example.test/manifest.json?lang=xx';

/// The SharedPreferences keys of v2's extension state, under the names v2's
/// own classes gave them. [V2ExtensionFixture] writes under these, and its pin
/// (`v2_extension_fixture_pin_test.dart`) holds them to what v2 wrote.
abstract final class V2ExtensionKeys {
  // SkyStream's, from v2's `ExtensionsController`.

  /// The repositories added: a list of addresses.
  static const String skyStreamRepositories = 'extension_repo_urls';

  /// The repositories removed, which no collection adds back: a list of
  /// addresses.
  static const String skyStreamRemovedRepositories =
      'extension_removed_repo_urls';

  /// The collections followed: a JSON object of each collection's address and
  /// the repository addresses it listed.
  static const String skyStreamCollections = 'extension_collections';

  /// The plugins each repository was seen to list: a JSON object of each
  /// repository's address and the package names.
  static const String skyStreamSeenPlugins = 'extension_seen_plugins';

  // CloudStream's, from v2's `CloudStreamRepository`.

  /// Whether CloudStream is on.
  static const String cloudStreamEnabled = 'cloudstream_enabled_v1';

  /// Home's provider as CloudStream was switched off, one of CloudStream's.
  static const String cloudStreamHomeProvider = 'cloudstream_home_provider_v1';

  /// The repositories removed: a list of addresses.
  static const String cloudStreamRemovedRepositories =
      'cloudstream_removed_repos_v1';

  // Nuvio's, from v2's `NuvioRepository` and `NuvioTmdbKey`.

  /// The repositories: a list of JSON objects, each shaped by v2's
  /// `NuvioRepo.toJson`.
  static const String nuvioRepositories = 'nuvio_repos_v1';

  /// Whether Nuvio is on.
  static const String nuvioEnabled = 'nuvio_enabled_v1';

  /// Whether Nuvio checks its repositories at launch.
  static const String nuvioAutoUpdate = 'nuvio_auto_update_v1';

  /// The start of the key of a scraper's code, which the dev builds kept here
  /// as `<manifest address>#<scraper id>@<version>`.
  static const String nuvioCodePrefix = 'nuvio_code_';

  /// The start of the key of a scraper's settings, a JSON object: the
  /// scraper's id follows.
  static const String nuvioScraperSettingsPrefix = 'nuvio_scraper_settings_';

  /// The TMDB key Nuvio's scrapers use: v2's copy, in the legacy store.
  static const String nuvioTmdbApiKey = 'nuvio_tmdb_api_key';

  // Stremio's, from v2's `AddonRepository`.

  /// The add-ons: a list of JSON objects, each shaped by v2's
  /// `ManagedAddon.toJson`.
  static const String stremioAddons = 'stremio_addons_v2';
}

/// v2's extension state: the SharedPreferences keys and the plugin folders,
/// written by hand in v2's stored formats.
///
/// v2's own classes wrote it until plan 2I, which deleted them, and the import
/// reads this state until v3.1. `v2_extension_fixture_pin_test.dart` holds
/// what they wrote, recorded on 2J's tree, and this writes the same:
/// - each key under its name in [V2ExtensionKeys], with the value v2's code
///   stored there: the SkyStream keys `ExtensionsController` wrote after
///   fetching a repository, and what v2's Nuvio and Stremio notifiers left
///   after `setScraperEnabled`, `setEnabled`, `setAutoUpdate`,
///   `saveScraperSettings`, `NuvioTmdbKey.set` and Stremio's `setEnabled`;
/// - each SkyStream plugin's folder as v2's installer left it: `plugin.json`
///   and `plugin.js` from the archive, and the `meta.json` it wrote;
/// - CloudStream's `repositories.json`, `installed.json` and plugin files.
///
/// Each JSON is shaped as the v2 class that wrote it shaped it, the order of
/// its `toJson` keys included, and encoded with `jsonEncode`, as v2 encoded
/// it. The CloudStream plugin files are bytes that no engine reads.
class V2ExtensionFixture {
  V2ExtensionFixture._();

  /// Writes the state into the mock SharedPreferences, which it first empties,
  /// and into [support], the directory path_provider answers with (a fixture
  /// of [V2Fixture] has pointed it there). Leaves [support] with the plugin
  /// folders and the CloudStream files, and nothing else.
  static Future<V2ExtensionExpect> write(Directory support) async {
    V2Fixture.mockPathProvider(support);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();

    await _writeSkyStream(prefs, support);
    await _writeCloudStream(prefs, support);
    await _writeNuvio(prefs);
    await _writeStremio(prefs);
    return _expected();
  }

  /// Every key of the mock SharedPreferences and its value, as `get` reads
  /// it: a list is copied, so a later write cannot change what was taken.
  static Future<Map<String, Object?>> snapshot() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final key in prefs.getKeys())
        key: switch (prefs.get(key)) {
          final List<Object?> list => List<Object?>.of(list),
          final other => other,
        },
    };
  }
}

Future<void> _writeSkyStream(SharedPreferences prefs, Directory support) async {
  // `ExtensionsController`'s four keys, which it wrote after fetching a
  // repository.
  await prefs.setStringList(V2ExtensionKeys.skyStreamRepositories, [
    _skyRepoOne,
    _skyRepoTwo,
    _skyRepoBoth,
  ]);
  await prefs.setStringList(V2ExtensionKeys.skyStreamRemovedRepositories, [
    _skyRepoGone,
    _skyRepoBoth,
  ]);
  await prefs.setString(
    V2ExtensionKeys.skyStreamCollections,
    jsonEncode({
      _skyCollection: [_skyRepoOne, _skyRepoTwo],
    }),
  );
  await prefs.setString(
    V2ExtensionKeys.skyStreamSeenPlugins,
    jsonEncode({
      _skyRepoOne: ['com.example.alpha', 'com.example.seen'],
      _skyRepoTwo: ['com.example.beta', 'com.example.seen'],
    }),
  );

  // The plugin folders, as v2's installer left them under
  // `extensions/plugin/<package>`: the archive's `plugin.json` and
  // `plugin.js`, and `meta.json`, which is the manifest with where the plugin
  // came from, the SHA-256 of its script and the time that was taken.
  for (final (package, name, version, repository) in [
    ('com.example.alpha', 'Alpha Sample', 3, _skyRepoOne),
    ('com.example.beta', 'Beta Sample', 2, _skyRepoTwo),
    ('com.example.delta', 'Delta Sample', 1, null),
  ]) {
    final manifest = <String, Object?>{
      'packageName': package,
      'name': name,
      'version': version,
      'description': 'A synthetic plugin.',
    };
    final script = utf8.encode('// synthetic plugin for $package\n');
    final folder = Directory('${support.path}/extensions/plugin/$package')
      ..createSync(recursive: true);
    File('${folder.path}/plugin.json').writeAsStringSync(jsonEncode(manifest));
    File('${folder.path}/plugin.js').writeAsBytesSync(script);
    File('${folder.path}/meta.json').writeAsStringSync(
      jsonEncode({
        ...manifest,
        'repositoryId': repository == null
            ? null
            : 'repo-id-${package.split('.').last}',
        'repositoryUrl': repository,
        'installSha256': sha256.convert(script).toString(),
        'installSha256At': DateTime.now().toIso8601String(),
      }),
    );
  }
}

Future<void> _writeCloudStream(
  SharedPreferences prefs,
  Directory support,
) async {
  // `CloudStreamRepository`'s switch, Home's provider and the repositories
  // removed.
  await prefs.setBool(V2ExtensionKeys.cloudStreamEnabled, false);
  await prefs.setString(
    V2ExtensionKeys.cloudStreamHomeProvider,
    'cs3:0123456789/SamplePlugin/Sample Provider',
  );
  await prefs.setStringList(V2ExtensionKeys.cloudStreamRemovedRepositories, [
    _csRepoGone,
  ]);

  // A plugin list's entry, as v2's `CsPluginInfo.toJson` shaped it.
  Map<String, Object?> info(String repository, int version) => {
    'internalName': 'SamplePlugin',
    'name': 'Sample Plugin',
    'url': '$repository/../SamplePlugin.cs3',
    'version': version,
    'status': 1,
    'authors': ['A. Author'],
    'description': 'A synthetic plugin.',
    'tvTypes': ['Movie'],
    'language': 'xx',
    'iconUrl': null,
    'fileSize': 1024,
  };
  final root = Directory('${support.path}/extensions/cloudstream')
    ..createSync(recursive: true);

  // `repositories.json`: the repositories, as v2's `CsRepository.toJson`
  // shaped them.
  File('${root.path}/repositories.json').writeAsStringSync(
    jsonEncode([
      {
        'url': _csRepoOne,
        'name': 'Repository One',
        'description': 'A synthetic repository.',
        'iconUrl': null,
        'plugins': [info(_csRepoOne, 5)],
      },
      {
        'url': _csRepoTwo,
        'name': 'Repository Two',
        'description': null,
        'iconUrl': null,
        'plugins': [info(_csRepoTwo, 7)],
      },
    ]),
  );

  // Each plugin's file, by v2's `CloudStreamRepository.keyOf`: the first ten
  // hex digits of the SHA-1 of its repository's address, and its internal
  // name. Then `installed.json`: the installed plugins, as v2's
  // `CsInstalledPlugin.toJson` shaped them, each file by its path in
  // CloudStream's folder.
  final installed = <Map<String, Object?>>[];
  for (final (repository, version, error) in [
    (
      _csRepoOne,
      5,
      'Could not load https://cs-one.example.test/plugins/SamplePlugin.cs3'
          '?token=$_loadErrorSecret: the engine refused the file',
    ),
    (_csRepoTwo, 7, null),
  ]) {
    final slug = sha1
        .convert(utf8.encode(repository))
        .toString()
        .substring(0, 10);
    final file = 'plugins/$slug/SamplePlugin.cs3';
    File('${root.path}/$file')
      ..createSync(recursive: true)
      ..writeAsBytesSync(utf8.encode('synthetic bytes, not a plugin'));
    installed.add({
      'info': info(repository, version),
      'repositoryUrl': repository,
      'file': file,
      'providers': [
        {
          'name': 'Sample Provider',
          'mainUrl': 'https://cs-provider.example.test',
          'lang': 'xx',
          'types': ['Movie'],
          'hasMainPage': true,
          'sections': ['Latest'],
        },
      ],
      'extractors': 1,
      'loadError': error,
      'loadErrorVersion': error == null ? null : '2.9.1',
      'hasSettings': false,
    });
  }
  File('${root.path}/installed.json').writeAsStringSync(jsonEncode(installed));
}

/// A scraper's entry in a manifest, as v2's `NuvioScraperInfo.toJson` shaped
/// it.
Map<String, Object?> _scraper(String id, {bool enabled = true}) => {
  'id': id,
  'name': 'Scraper $id',
  'version': '1.0.0',
  'filename': 'scrapers/$id.js',
  'description': '',
  'author': '',
  'supportedTypes': ['movie', 'tv'],
  'enabled': enabled,
  'logo': null,
  'contentLanguage': <String>[],
  'hasSettings': true,
  'formats': <String>[],
  'limited': false,
  'supportedPlatforms': <String>[],
  'disabledPlatforms': <String>[],
};

Future<void> _writeNuvio(SharedPreferences prefs) async {
  // The repositories, as v2's `NuvioRepo.toJson` shaped them, each manifest
  // as `NuvioManifest.toJson` did, once `setScraperEnabled` switched off
  // `s-alpha` in the first and `s-shared` in the second. Each call stored the
  // whole list again, the scraper in `disabled` and out of
  // `enabledOverrides`.
  await prefs.setStringList(V2ExtensionKeys.nuvioRepositories, [
    jsonEncode({
      'manifestUrl': _nuvioOne,
      'addedAt': DateTime.utc(2025, 3, 1, 9).toIso8601String(),
      'manifest': {
        'name': 'Nuvio One',
        'version': '1.2.0',
        'description': '',
        'author': null,
        'scrapers': [
          _scraper('s-alpha'),
          _scraper('s-beta', enabled: false),
          _scraper('s-shared'),
        ],
      },
      'disabled': ['s-alpha'],
      'enabledOverrides': ['s-beta'],
      'lastCheckedAt': DateTime.utc(2025, 3, 2, 10).toIso8601String(),
      'lastUpdatedAt': DateTime.utc(2025, 3, 2, 8).toIso8601String(),
    }),
    jsonEncode({
      'manifestUrl': _nuvioTwo,
      'addedAt': DateTime.utc(2025, 3, 5, 9).toIso8601String(),
      'manifest': {
        'name': 'Nuvio Two',
        'version': '0.4.0',
        'description': '',
        'author': null,
        'scrapers': [_scraper('s-shared')],
      },
      'disabled': ['s-shared'],
      'enabledOverrides': <String>[],
      'lastCheckedAt': null,
      'lastUpdatedAt': null,
    }),
  ]);
  // A cache key of the dev builds, which v2 reads nowhere.
  await prefs.setString(
    '${V2ExtensionKeys.nuvioCodePrefix}$_nuvioOne#s-alpha@1.0.0',
    '// cached',
  );
  // `setEnabled(false)` and `setAutoUpdate(false)`.
  await prefs.setBool(V2ExtensionKeys.nuvioEnabled, false);
  await prefs.setBool(V2ExtensionKeys.nuvioAutoUpdate, false);
  // `saveScraperSettings`, each a JSON object under the scraper's id. The
  // last is a scraper no repository lists: the importer has no use for it.
  await prefs.setString(
    '${V2ExtensionKeys.nuvioScraperSettingsPrefix}s-alpha',
    jsonEncode({'region': 'xx', 'quality': 2}),
  );
  await prefs.setString(
    '${V2ExtensionKeys.nuvioScraperSettingsPrefix}s-shared',
    jsonEncode({'verbose': true, 'label': 'shared by two repositories'}),
  );
  await prefs.setString(
    '${V2ExtensionKeys.nuvioScraperSettingsPrefix}s-orphan',
    jsonEncode({'left': 'over'}),
  );
  // `NuvioTmdbKey.set`, which stores the key trimmed: a synthetic one.
  await prefs.setString(
    V2ExtensionKeys.nuvioTmdbApiKey,
    'fixture-tmdb-key-0123456789',
  );
}

Future<void> _writeStremio(SharedPreferences prefs) async {
  // An add-on's manifest, as v2's `AddonManifest.toJson` shaped it.
  Map<String, Object?> manifest(String id, String name) => {
    'id': id,
    'name': name,
    'version': '1.0.0',
    'description': 'A synthetic add-on.',
    'logo': null,
    'resources': [
      {
        'name': 'stream',
        'types': ['movie'],
        'idPrefixes': ['tt'],
      },
    ],
    'types': ['movie'],
    'idPrefixes': ['tt'],
    'catalogs': [
      {
        'type': 'movie',
        'id': 'top',
        'name': 'Top',
        'extra': [
          {'name': 'skip', 'isRequired': false, 'options': <String>[]},
        ],
      },
    ],
    'behaviorHints': {
      'configurable': false,
      'configurationRequired': false,
      'adult': false,
      'p2p': false,
    },
  };
  // The add-ons, as v2's `ManagedAddon.toJson` shaped them, once `setEnabled`
  // switched off the second, which stored the whole list again.
  await prefs.setStringList(V2ExtensionKeys.stremioAddons, [
    jsonEncode({
      'manifestUrl': _addonOne,
      'manifest': manifest('org.example.one', 'Add-on One'),
      'enabled': true,
      'addedAt': DateTime.utc(2025, 4, 1, 12).toIso8601String(),
    }),
    jsonEncode({
      'manifestUrl': _addonTwo,
      'manifest': manifest('org.example.two', 'Add-on Two'),
      'enabled': false,
      'addedAt': DateTime.utc(2025, 4, 2, 12).toIso8601String(),
    }),
  ]);
}

V2ExtensionExpect _expected() {
  V2ExpectedRepository repository(
    ExtensionSystem system,
    String url,
    int position, {
    String kind = 'repository',
    String state = 'active',
    String? name,
    bool enabled = true,
    DateTime? addedAt,
    DateTime? lastCheckedAt,
    DateTime? lastUpdatedAt,
    Object? listing,
  }) => (
    system: system,
    url: url,
    kind: kind,
    state: state,
    name: name,
    position: position,
    enabled: enabled,
    addedAt: addedAt,
    lastCheckedAt: lastCheckedAt,
    lastUpdatedAt: lastUpdatedAt,
    listing: listing,
  );

  V2ExpectedPlugin plugin(
    ExtensionId id, {
    String? name,
    String? repositoryUrl,
    String? installedVersion,
    bool enabled = true,
    String? customBaseUrl,
    bool seen = false,
  }) => (
    id: id,
    name: name,
    repositoryUrl: repositoryUrl,
    installedVersion: installedVersion,
    enabled: enabled,
    customBaseUrl: customBaseUrl,
    seen: seen,
  );

  Map<String, Object?> csInfo(String repository, int version) => {
    'internalName': 'SamplePlugin',
    'name': 'Sample Plugin',
    'url': '$repository/../SamplePlugin.cs3',
    'version': version,
    'status': 1,
    'authors': ['A. Author'],
    'description': 'A synthetic plugin.',
    'tvTypes': ['Movie'],
    'language': 'xx',
    'iconUrl': null,
    'fileSize': 1024,
  };
  Map<String, Object?> nuvioManifest(
    String name,
    String version,
    List<String> ids, {
    List<String> manifestOff = const [],
  }) => {
    'name': name,
    'version': version,
    'description': '',
    'author': null,
    'scrapers': [
      for (final id in ids)
        {
          'id': id,
          'name': 'Scraper $id',
          'version': '1.0.0',
          'filename': 'scrapers/$id.js',
          'description': '',
          'author': '',
          'supportedTypes': ['movie', 'tv'],
          'enabled': !manifestOff.contains(id),
          'logo': null,
          'contentLanguage': <String>[],
          'hasSettings': true,
          'formats': <String>[],
          'limited': false,
          'supportedPlatforms': <String>[],
          'disabledPlatforms': <String>[],
        },
    ],
  };
  Map<String, Object?> addonManifest(String id, String name) => {
    'id': id,
    'name': name,
    'description': 'A synthetic add-on.',
    'version': '1.0.0',
    'logo': null,
    'resources': [
      {
        'name': 'stream',
        'types': ['movie'],
        'idPrefixes': ['tt'],
      },
    ],
    'types': ['movie'],
    'idPrefixes': ['tt'],
    'catalogs': [
      {
        'type': 'movie',
        'id': 'top',
        'name': 'Top',
        'extra': [
          {'name': 'skip', 'isRequired': false, 'options': <String>[]},
        ],
      },
    ],
    'behaviorHints': {
      'configurable': false,
      'configurationRequired': false,
      'adult': false,
      'p2p': false,
    },
  };

  const sky = ExtensionSystem.skystream;
  const cs = ExtensionSystem.cloudstream;
  const nuvio = ExtensionSystem.nuvio;
  const stremio = ExtensionSystem.stremio;
  final nuvioOneCheck = DateTime.utc(2025, 3, 2, 10);
  final nuvioOneUpdate = DateTime.utc(2025, 3, 2, 8);
  return V2ExtensionExpect(
    repositories: [
      // Saved first, then the collections, then what was removed; an address
      // both saved and removed stays saved.
      repository(sky, _skyRepoOne, 0),
      repository(sky, _skyRepoTwo, 1),
      repository(sky, _skyRepoBoth, 2),
      repository(
        sky,
        _skyCollection,
        3,
        kind: 'collection',
        listing: [_skyRepoOne, _skyRepoTwo],
      ),
      repository(sky, _skyRepoGone, 4, state: 'removed'),
      repository(
        cs,
        _csRepoOne,
        0,
        name: 'Repository One',
        listing: {
          'url': _csRepoOne,
          'name': 'Repository One',
          'description': 'A synthetic repository.',
          'iconUrl': null,
          'plugins': [csInfo(_csRepoOne, 5)],
        },
      ),
      repository(
        cs,
        _csRepoTwo,
        1,
        name: 'Repository Two',
        listing: {
          'url': _csRepoTwo,
          'name': 'Repository Two',
          'description': null,
          'iconUrl': null,
          'plugins': [csInfo(_csRepoTwo, 7)],
        },
      ),
      repository(cs, _csRepoGone, 2, state: 'removed'),
      repository(
        nuvio,
        _nuvioOne,
        0,
        addedAt: DateTime.utc(2025, 3, 1, 9),
        lastCheckedAt: nuvioOneCheck,
        lastUpdatedAt: nuvioOneUpdate,
        listing: nuvioManifest(
          'Nuvio One',
          '1.2.0',
          ['s-alpha', 's-beta', 's-shared'],
          manifestOff: ['s-beta'],
        ),
      ),
      repository(
        nuvio,
        _nuvioTwo,
        1,
        addedAt: DateTime.utc(2025, 3, 5, 9),
        listing: nuvioManifest('Nuvio Two', '0.4.0', ['s-shared']),
      ),
      repository(
        stremio,
        _addonOne,
        0,
        kind: 'addon',
        addedAt: DateTime.utc(2025, 4, 1, 12),
        listing: addonManifest('org.example.one', 'Add-on One'),
      ),
      repository(
        stremio,
        _addonTwo,
        1,
        kind: 'addon',
        enabled: false,
        addedAt: DateTime.utc(2025, 4, 2, 12),
        listing: addonManifest('org.example.two', 'Add-on Two'),
      ),
    ],
    plugins: [
      plugin(
        ExtensionIds.skyStream('com.example.alpha'),
        name: 'Alpha Sample',
        repositoryUrl: _skyRepoOne,
        installedVersion: '3',
        // The settings step imported `custom_base_url_com.example.alpha`.
        customBaseUrl: 'https://alpha.example.test/',
        seen: true,
      ),
      plugin(
        ExtensionIds.skyStream('com.example.beta'),
        name: 'Beta Sample',
        repositoryUrl: _skyRepoTwo,
        installedVersion: '2',
        customBaseUrl: 'https://beta.example.test:8443/api',
        seen: true,
      ),
      plugin(
        ExtensionIds.skyStream('com.example.delta'),
        name: 'Delta Sample',
        installedVersion: '1',
      ),
      // Listed by two repositories: the first one is where it was seen.
      plugin(
        ExtensionIds.skyStream('com.example.seen'),
        repositoryUrl: _skyRepoOne,
        seen: true,
      ),
      plugin(
        ExtensionIds.cloudStream(_csRepoOne, 'SamplePlugin'),
        name: 'Sample Plugin',
        repositoryUrl: _csRepoOne,
        installedVersion: '5',
      ),
      plugin(
        ExtensionIds.cloudStream(_csRepoTwo, 'SamplePlugin'),
        name: 'Sample Plugin',
        repositoryUrl: _csRepoTwo,
        installedVersion: '7',
      ),
      // A switch v2 kept: off, on against its manifest, and off in the second
      // repository only.
      plugin(
        ExtensionIds.nuvio(_nuvioOne, 's-alpha'),
        repositoryUrl: _nuvioOne,
        enabled: false,
      ),
      plugin(ExtensionIds.nuvio(_nuvioOne, 's-beta'), repositoryUrl: _nuvioOne),
      plugin(
        ExtensionIds.nuvio(_nuvioTwo, 's-shared'),
        repositoryUrl: _nuvioTwo,
        enabled: false,
      ),
    ],
    failureIds: [ExtensionIds.cloudStream(_csRepoOne, 'SamplePlugin')],
    failureVersions: const ['2.9.1'],
    secrets: const [_addonSecret, _loadErrorSecret],
    data: const {
      'nuvio/s-alpha': {'region': 'xx', 'quality': 2},
      'nuvio/s-shared': {
        'verbose': true,
        'label': 'shared by two repositories',
      },
    },
    cloudStreamEnabled: false,
    nuvioEnabled: false,
    cloudStreamHomeProvider: 'cs3:0123456789/SamplePlugin/Sample Provider',
    nuvioTmdbApiKey: 'fixture-tmdb-key-0123456789',
  );
}
