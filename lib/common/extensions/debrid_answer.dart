/// What debrid says of a torrent on its way to a direct link
/// (`DebridService.unrestrict`): its steps, its answer, and which file of the
/// torrent the link meant. Plain data: nothing here asks anybody.
library;

import 'package:flutter/foundation.dart' show immutable;

/// The debrid services SkyStream can unrestrict torrents through, the first two
/// by v2's labels and ids. The id is what the secure store keeps.
enum DebridProvider {
  none('None', ''),
  realDebrid('Real-Debrid', 'real-debrid'),
  allDebrid('AllDebrid', 'alldebrid'),
  torBox('TorBox', 'torbox');

  const DebridProvider(this.label, this.id);
  final String label;
  final String id;

  /// The provider whose [id] is [id], else [none].
  static DebridProvider fromId(String? id) {
    for (final provider in DebridProvider.values) {
      if (provider.id == id) return provider;
    }
    return DebridProvider.none;
  }
}

/// A link that is ready to hand to the player.
@immutable
class DebridLink {
  final String url;
  final String? filename;
  final int? sizeBytes;

  const DebridLink({required this.url, this.filename, this.sizeBytes});
}

/// A step of a torrent's way through debrid, in the order they come. A step
/// that isn't needed is left out: a file the service holds is never fetched.
enum DebridStep {
  /// The torrent's magnet goes to the service.
  sending,

  /// The service finds out what is in the torrent.
  reading,

  /// The service doesn't hold the file yet, and fetches it.
  fetching,

  /// It holds the file, and makes the link to it.
  unlocking,
}

/// Where a torrent is on its way: the step, the service, and how much of the
/// file that has fetched, 0 to 100, when it says so.
typedef DebridProgress = ({
  DebridStep step,
  DebridProvider service,
  int? percent,
});

/// What came of a torrent that went through debrid.
@immutable
sealed class DebridAnswer {
  const DebridAnswer();
}

/// The service holds the file, and [link] plays it.
final class DebridDirect extends DebridAnswer {
  const DebridDirect(this.link);

  final DebridLink link;
}

/// Debrid has no link: it is off, refused the torrent, failed, didn't hold the
/// file in time, or nobody could tell which file was meant. The torrent plays
/// as it is.
final class DebridNothing extends DebridAnswer {
  const DebridNothing([this.why]);

  /// Null when it is about this torrent or this file, or nobody knows: to ask
  /// again for it changes nothing.
  final DebridWhy? why;
}

/// Why debrid has nothing, though the torrent may be a good one.
enum DebridWhy {
  /// No service is set up.
  off,

  /// The service says that the person's code is wrong. Only [DebridService]
  /// tells that, by the one reading that Settings hears of too.
  signIn,

  /// The account takes no more: it has run out, is locked or full, or has
  /// reached a limit.
  account,

  /// The service works at it, and hasn't finished in time.
  fetching,

  /// The service is down or can't be reached, or was asked too often.
  busy,
}

/// What a refusal of Real-Debrid means, by its number: its words differ from one
/// address to the next. Where it gives none the answer's [status] says it. A
/// number that nobody knows means nothing, so that it never stops a whole season
/// by mistake. A wrong code (8) is read before this, by [DebridService], and is
/// [DebridWhy.signIn]. (Read at api.real-debrid.com on 2026-12-24.)
DebridWhy? whyRealDebridRefused(Object? answer, int? status) {
  if (answer case {'error_code': final int code}) {
    return switch (code) {
      >= 8 && <= 15 || 18 || 20 || 21 || 22 || 23 || 36 => DebridWhy.account,
      -1 || 5 || 19 || 25 || 34 => DebridWhy.busy,
      _ => null,
    };
  }
  return switch (status) {
    401 => DebridWhy.account,
    // A page in the place of an answer comes from somebody in between.
    403 => answer is Map ? DebridWhy.account : DebridWhy.busy,
    _ => _whyByStatus(status),
  };
}

/// The same for AllDebrid, which can also refuse one magnet inside an answer
/// that says "success"; its word for a wrong code is `AUTH_BAD_APIKEY`. (Read at docs.alldebrid.com on 2026-12-24.)
DebridWhy? whyAllDebridRefused(Object? answer, int? status) {
  final code = switch (answer) {
    {'error': {'code': final String code}} => code,
    {'data': {'magnets': [{'error': {'code': final String code}}, ...]}} =>
      code,
    {'data': {'magnets': {'error': {'code': final String code}}}} => code,
    _ => null,
  };
  return switch (code) {
    'AUTH_MISSING_APIKEY' ||
    'AUTH_BAD_APIKEY' ||
    'AUTH_USER_BANNED' ||
    'AUTH_BLOCKED' ||
    'ACCOUNT_INVALID' ||
    'MAGNET_MUST_BE_PREMIUM' ||
    'MUST_BE_PREMIUM' ||
    'FREE_TRIAL_LIMIT_REACHED' ||
    'MAGNET_TOO_MANY_ACTIVE' ||
    'MAGNET_TOO_MANY' ||
    'LINK_HOST_LIMIT_REACHED' ||
    'LINK_TOO_MANY_DOWNLOADS' ||
    'NO_SERVER' ||
    'MAGNET_NO_SERVER' => DebridWhy.account,
    'MAINTENANCE' ||
    'GENERIC' ||
    'LINK_HOST_FULL' ||
    'LINK_HOST_UNAVAILABLE' ||
    'LINK_TEMPORARY_UNAVAILABLE' => DebridWhy.busy,
    null when status == 401 => DebridWhy.account,
    null => _whyByStatus(status),
    _ => null,
  };
}

/// The same for TorBox, by the word in `error`; its words for a wrong key are
/// `BAD_TOKEN` and `AUTH_ERROR`. A word that isn't here is read by the [status],
/// as each of its faults has its own. (Read at api.torbox.app/openapi.json on
/// 2026-12-28 and 29.)
DebridWhy? whyTorBoxRefused(Object? answer, int? status) => switch (answer) {
  {
    'error':
        'NO_AUTH' ||
        'BAD_TOKEN' ||
        'PLAN_RESTRICTED_FEATURE' ||
        'UPGRADE_REQUIRED' ||
        'MONTHLY_LIMIT' ||
        'COOLDOWN_LIMIT' ||
        'ACTIVE_LIMIT' ||
        'DAILY_BANDWIDTH_LIMIT_EXCEEDED',
  } =>
    DebridWhy.account,
  // "Checked and not accepted", though its words are "Please try again". With
  // another status the key wasn't checked.
  {'error': 'AUTH_ERROR'} when status == 403 => DebridWhy.account,
  {'error': 'AUTH_UNAVAILABLE' || 'RATE_LIMIT_EXCEEDED'} => DebridWhy.busy,
  // The torrent stands in the account's line already, or the line is full.
  {'error': 'DIFF_ISSUE', 'detail': final String said} =>
    said.contains('already queued')
        ? DebridWhy.fetching
        : said.contains('limit')
        ? DebridWhy.account
        : null,
  {'error': String()} => _whyByStatus(status),
  _ => switch (status) {
    401 => DebridWhy.account,
    // As at Real-Debrid.
    403 => answer is Map ? DebridWhy.account : DebridWhy.busy,
    _ => _whyByStatus(status),
  },
};

DebridWhy? _whyByStatus(int? status) =>
    status != null && (status == 429 || status >= 500) ? DebridWhy.busy : null;

/// Whoever asked waits no more: nothing is to play.
final class DebridCancelled extends DebridAnswer {
  const DebridCancelled();
}

/// A file of a torrent as a debrid service lists it: its path, its size, and
/// its number in the torrent, from 0, when the service says it.
typedef DebridFile = ({String path, int bytes, int? index});

const _videoEndings = [
  '.mkv', '.mp4', '.avi', '.mov', '.m4v', '.ts', '.webm', //
  '.m2ts', '.mts', '.wmv', '.flv', '.mpg', '.mpeg', '.divx', '.ogm', //
  '.rmvb', '.rm', '.vob', '.iso', '.3gp', '.asf', '.m2v', '.ogv', '.f4v',
];

/// A folder of trailers, in a path in lower case.
final RegExp _trailers = RegExp(r'(^|/)trailers?/');

/// What a release is packed in: an archive, or a volume of one.
final _archive = RegExp(r'\.(rar|zip|7z|[rsz]\d\d|\d{3})$');

/// The place in [files] of the video a link meant, or null when nobody can
/// tell which it is. What says it most surely goes first:
///
/// 1. the only file there is, whatever it is called;
/// 2. the file whose path ends with the link's [name], whole parts of it
///    ("Zodiac.mkv" isn't "The Making of Zodiac.mkv");
/// 3. the video with its [index], the number the link gave. Where several have
///    its name, as an "01.mkv" in each season's folder, it is one of those;
/// 4. the video that is called so ([_isCalled]);
/// 5. the only video;
/// 6. the film: the largest, when the link gives neither. One that gives a
///    name or a number means one file of several, and the largest is as likely
///    another episode; so then it has to be clearly the film beside its
///    extras, three times the next one and more than all the others together;
/// 7. the video with the number 0. It comes last, for some write it for "I
///    don't know".
///
/// For an episode ([isEpisode]) 6 says nothing: a pack may hold a film larger
/// than all of its episodes.
///
/// A [name] that [mayBeTitle] is what a magnet calls itself, which is the
/// film's title where the add-on named no file. If it has no video's ending and
/// no video is called so, then for 6 the link gives no name.
///
/// A sample is no choice, nor is what lies in a folder of trailers, unless the
/// link names it or nothing else is there.
///
/// A file that is no video and that 2 finds gives null: the link meant that
/// one, and no other. So does an archive whose number the link gave, and a
/// release that is packed, where what plays is a trailer or a sample: its
/// archives are larger, all together, than every video. Where a video is called
/// as the link says, only archives called so too count, against twice its size.
///
/// In 3 and 4 any other file says nothing, as the .nfo, the cover and the
/// subtitles of a release are called as it is; unless it is larger than every
/// video and none is called so.
int? debridFileOf(
  List<DebridFile> files, {
  String? name,
  int? index,
  bool isEpisode = false,
  bool mayBeTitle = false,
}) {
  if (files.length == 1) return 0;
  final wanted = name?.trim().toLowerCase() ?? '';
  final paths = [for (final file in files) file.path.toLowerCase()];
  bool isVideo(int at) => _videoEndings.any(paths[at].endsWith);
  bool isSample(int at) =>
      paths[at].contains('sample') || _trailers.hasMatch(paths[at]);
  bool isArchive(int at) => _archive.hasMatch(paths[at]);

  final named = [
    if (wanted.isNotEmpty)
      for (final (at, path) in paths.indexed)
        if ('/$path'.endsWith('/$wanted')) at,
  ];
  if (named case [final only]) return isVideo(only) ? only : null;

  final videos = [
    for (var at = 0; at < files.length; at++)
      if (isVideo(at)) at,
  ]..sort((a, b) => files[b].bytes.compareTo(files[a].bytes));
  if (videos.isEmpty) return null;
  final largest = files[videos.first].bytes;
  final own = wanted.substring(wanted.lastIndexOf('/') + 1);
  final called = named.isNotEmpty
      ? named
      : [
          for (final (at, path) in paths.indexed)
            if (_isCalled(path, own)) at,
        ];
  final its = videos.where(called.contains).toList();
  final film = its.where((at) => !isSample(at)).firstOrNull;

  final hit = index == null
      ? -1
      : files.indexWhere((file) => file.index == index);
  final counts = hit >= 0 && (named.isEmpty || named.contains(hit));
  if (counts && index != 0) {
    if (isVideo(hit)) return hit;
    if (isArchive(hit)) return null;
  }

  var packed = 0;
  for (var at = 0; at < files.length; at++) {
    if (isArchive(at) && (film == null || called.contains(at))) {
      packed += files[at].bytes;
    }
  }
  if (packed > (film == null ? largest : 2 * files[film].bytes)) return null;
  if (film == null) {
    for (final at in [...called, if (counts) hit]) {
      // An archive of another episode is about as large as the one that plays.
      final weight = isArchive(at) ? 2 : 1;
      if (!isVideo(at) && weight * files[at].bytes > largest) return null;
    }
  }

  final all = its.isEmpty ? videos : its;
  final films = [
    for (final at in all)
      if (!isSample(at)) at,
  ];
  final left = films.isEmpty ? all : films;
  if (left.length == 1) return left.single;
  // Two of one name: their sizes don't say which one was meant.
  if (its.isEmpty && !isEpisode) {
    final isTitle = mayBeTitle && !_videoEndings.any(wanted.endsWith);
    if ((wanted.isEmpty || isTitle) && index == null) return left.first;
    final [first, next, ...] = [for (final at in left) files[at].bytes];
    final others = left.skip(1).fold(0, (sum, at) => sum + files[at].bytes);
    if (first >= 3 * next && first > others) return left.first;
  }
  // The number 0, where nothing else says which.
  return counts && left.contains(hit) ? hit : null;
}

/// The places in [files] of the season that the episode at [at] is of, as the
/// videos' names say it ("S01E02", "1x02"), itself among them. It is alone where
/// its name says no season.
List<int> debridSeasonOf(List<DebridFile> files, int at) {
  String? seasonOf(DebridFile file) {
    final path = file.path.toLowerCase();
    if (!_videoEndings.any(path.endsWith) ||
        path.contains('sample') ||
        _trailers.hasMatch(path)) {
      return null;
    }
    final said = _episode.firstMatch(path.substring(path.lastIndexOf('/') + 1));
    final season = said?[1] ?? said?[2];
    return season == null ? null : '${int.parse(season)}';
  }

  final season = seasonOf(files[at]);
  return [
    for (final (place, file) in files.indexed)
      if (place == at || season != null && seasonOf(file) == season) place,
  ];
}

final _episode = RegExp(
  r'(?<![a-z0-9])s(\d{1,3})[ ._-]*e\d{1,4}(?!\d)'
  r'|(?<![a-z0-9])(\d{1,2})x\d{2,3}(?!\d)',
);

/// The hash of the torrent that [magnet] names, in the form in which services
/// list it, or null when nobody can tell. Some magnets write it in base 32.
String? magnetHashOf(String magnet) {
  final said = _hash.firstMatch(magnet)?[1]?.toLowerCase();
  if (said == null || said.length == 40) return said;
  final bits = [
    for (final letter in said.codeUnits)
      // a to z, then 2 to 7.
      (letter >= 0x61 ? letter - 0x61 : letter - 0x32 + 26)
          .toRadixString(2)
          .padLeft(5, '0'),
  ].join();
  return [
    for (var at = 0; at < bits.length; at += 4)
      int.parse(bits.substring(at, at + 4), radix: 2).toRadixString(16),
  ].join();
}

final _hash = RegExp(
  '[?&]xt=urn:btih:([0-9a-f]{40}|[a-z2-7]{32})(?![0-9a-z])',
  caseSensitive: false,
);

/// Whether the file at [path] has the letters and digits of [name], with or
/// without its ending. An add-on may write a file's name in its own way: with
/// the torrent's folder ahead of it, with spaces for dots, or without the
/// ending, as a release is called. Both in lower case.
bool _isCalled(String path, String name) {
  final from = path.lastIndexOf('/') + 1;
  final dot = path.lastIndexOf('.');
  return _sameLetters(path, from, path.length, name) ||
      (dot > from && _sameLetters(path, from, dot, name));
}

/// Whether [text] from [from] to [to] has the letters and digits of [name], in
/// their order, whatever stands between them, and at least one. It reads no
/// further than the first that differs, so a pack of a thousand files costs
/// next to nothing.
bool _sameLetters(String text, int from, int to, String name) {
  var a = from, b = 0, any = false;
  while (true) {
    while (a < to && !_isLetter(text.codeUnitAt(a))) {
      a++;
    }
    while (b < name.length && !_isLetter(name.codeUnitAt(b))) {
      b++;
    }
    if (a == to || b == name.length) {
      return any && a == to && b == name.length;
    }
    if (text.codeUnitAt(a++) != name.codeUnitAt(b++)) return false;
    any = true;
  }
}

/// Whether [unit] is a small letter or a digit, or of any script but Latin's
/// plain one.
bool _isLetter(int unit) =>
    (unit >= 0x61 && unit <= 0x7a) ||
    (unit >= 0x30 && unit <= 0x39) ||
    unit >= 0x80;
