import 'dart:convert';
import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:sky_net/sky_net.dart'
    show
        ChallengeTriage,
        isPlaylist,
        isWebPage,
        readRetryAfter,
        triageChallengeBody,
        triageChallengeHeaders,
        triageChallengePage;

import 'ending.dart';

/// What came when a site was asked for a film.
sealed class Heard {
  const Heard();
}

/// Why there was no answer.
enum NoAnswerReason {
  /// No connection could be made.
  unreachable,

  /// The line broke, or fell silent, before the answer had begun.
  cut,

  /// Nobody was asked: the link has no address on the web.
  nowhere,
}

/// The site has said nothing.
final class NoAnswer extends Heard implements Exception {
  const NoAnswer(this.reason, {this.errorNumber});

  final NoAnswerReason reason;

  /// The system's number for the error, if it gave one.
  final int? errorNumber;

  @override
  String toString() => 'NoAnswer(${reason.name}, $errorNumber)';
}

/// The site's answer: its head, and the first bytes behind it.
///
/// It holds what a site has said, addresses and cookies among it, so its text
/// shows the status alone.
@immutable
final class SiteAnswer extends Heard {
  const SiteAnswer({
    required this.status,
    required this.headers,
    required this.first,
    required this.isAllHttps,
  });

  final int status;

  /// The headers, their names in small letters.
  final Map<String, String> headers;

  /// The answer's first kilobyte, or all of it when it is shorter.
  final List<int> first;

  /// Whether the link and every address it led to were https, so that nobody on
  /// the way can have answered in the site's place.
  final bool isAllHttps;

  @override
  String toString() => 'SiteAnswer($status)';
}

/// What is there of a film when its site is asked.
@immutable
final class Standing {
  /// Nothing yet.
  const Standing.nothing({this.least = 0, this.inCompany = false})
    : isPart = false,
      size = null,
      justChosen = false;

  /// A part of it.
  const Standing.part({
    this.size,
    this.least = 0,
    this.justChosen = false,
    this.inCompany = false,
  }) : isPart = true;

  final bool isPart;

  /// The size of the film that the part is of, when that is known. It is the
  /// journal's, and never the one that a new link brings along.
  final int? size;

  /// How long the film is at least, as far as anybody can say while [size] isn't
  /// known: what the link was asked for before, or what is there of the film. It
  /// can be a rough number, so it only tells a short clip from a film.
  final int least;

  /// Whether the person has just chosen the link, and it has brought nothing
  /// yet. Then another size means another film, however small that is.
  final bool justChosen;

  /// Whether another connection to the site is open. Some sites refuse a second
  /// one, so a refusal is then no verdict on the link.
  final bool inCompany;
}

/// What an answer means for a download.
///
/// Only [TheFilm] and [AnotherFilm] let bytes be written over a part or in its
/// place, and [ToCompare] only what differs from it. With every other verdict
/// the part stays as it is.
sealed class Verdict {
  const Verdict();
}

/// The film's own bytes follow.
sealed class FilmFollows extends Verdict {
  const FilmFollows({
    required this.from,
    required this.until,
    required this.size,
    required this.ranges,
  });

  /// The place in the film at which the answer begins.
  final int from;

  /// The place in the film behind the answer's last byte, when the site says
  /// it. It can lie before the film's end: some sites give only so much at a
  /// time, and such an end is no cut.
  final int? until;

  /// The film's size, when the site says it.
  final int? size;

  /// Whether the site gave the stretch that it was asked for.
  final bool ranges;

  @override
  String toString() => '$runtimeType($from to $until of $size, $ranges)';
}

/// Nothing is there yet, and this is the film, from its first byte on.
final class TheFilm extends FilmFollows {
  const TheFilm({
    required super.until,
    required super.size,
    required super.ranges,
  }) : super(from: 0);
}

/// Perhaps the film that is there in part: what comes is compared with it from
/// [from] on.
///
/// With [ranges], the stretch before the first gap is all there is to compare:
/// when it is the same, the film goes on; when not, it is compared further
/// back. Without, the film comes from an earlier place, most often the first
/// byte: what is the same isn't written again, and at the first byte that
/// differs the journal is cut back to it.
final class ToCompare extends FilmFollows {
  const ToCompare({
    required super.from,
    required super.until,
    required super.size,
    required super.ranges,
  });
}

/// Another film than the one that is there in part, from its first byte on. The
/// part is given up for it.
///
/// That verdict is only ever given with the new film in the hand: its size
/// isn't ours, and its first bytes are no text.
final class AnotherFilm extends FilmFollows {
  const AnotherFilm({
    required super.until,
    required super.size,
    required super.ranges,
  }) : super(from: 0);
}

/// The answer settles nothing: the site is asked once more at once, from the
/// place [from], or without a range at all when that is null.
///
/// Whoever asks through `Asker` never sees it.
final class AskAgain extends Verdict {
  const AskAgain({required this.from});

  final int? from;

  @override
  String toString() => 'AskAgain($from)';
}

/// The site wants to see a browser first.
final class BotCheck extends Verdict {
  const BotCheck();

  @override
  String toString() => 'BotCheck';
}

/// The site refuses the link, or has something else than the film there.
final class Refused extends Verdict {
  const Refused({required this.status, required this.inCompany});

  final int status;

  /// Another connection to the site was open, so this is no verdict on the
  /// link: it has to be asked again when that one is alone.
  final bool inCompany;

  @override
  String toString() => 'Refused($status${inCompany ? ', in company' : ''})';
}

/// A playlist is there in place of a film.
final class PlaylistInstead extends Verdict {
  const PlaylistInstead();

  @override
  String toString() => 'PlaylistInstead';
}

/// Why a site is to be asked again later.
enum TryAgainReason {
  /// No connection could be made: the site's fault or the network's.
  unreachable,

  /// The line was cut before the answer had begun.
  cut,

  /// The site says that it is busy, or has a fault.
  busy,

  /// A page came over http, where a hotel's sign-in can stand in the place of
  /// any site.
  signIn,

  /// An answer that means nothing here: a redirect that leads nowhere, or one
  /// too many; no film, and no word on why.
  notUnderstood,
}

/// Nothing is known of the link: it is asked again later.
final class TryAgain extends Verdict {
  const TryAgain(this.why, {this.status, this.after});

  /// Whether the site means all its films by it.
  bool get isTheSites => status == 429 || status == 503;

  final TryAgainReason why;

  /// The answer's status, if there was one.
  final int? status;

  /// How long the site wants to be left alone, if it says so.
  final Duration? after;

  @override
  String toString() => 'TryAgain(${why.name}, $status)';
}

/// What [heard] means for a download that stands as [standing] says: plan 5B's
/// R7, from the top. The first line that fits counts.
///
/// [askedFrom] is the place from which the site was asked to send the film, or
/// null when it was asked for the whole without a range. A film of under
/// [clipShare] of our size is a clip in the place of one that is gone.
///
/// It looks at nothing but these values, so that the engine and the app's own
/// check always agree.
Verdict verdictOn(
  Heard heard,
  Standing standing, {
  required int? askedFrom,
  double clipShare = 0.5,
}) {
  assert(standing.isPart || (askedFrom ?? 0) == 0, 'Nothing is there before.');
  final SiteAnswer answer;
  switch (heard) {
    case NoAnswer(:final reason):
      return TryAgain(switch (reason) {
        NoAnswerReason.unreachable => TryAgainReason.unreachable,
        NoAnswerReason.cut => TryAgainReason.cut,
        NoAnswerReason.nowhere => TryAgainReason.notUnderstood,
      });
    case SiteAnswer():
      answer = heard;
  }
  final status = answer.status;
  final notUnderstood = TryAgain(TryAgainReason.notUnderstood, status: status);
  final refused = Refused(status: status, inCompany: standing.inCompany);

  if (_isBotCheck(answer)) return const BotCheck();
  if (status == 408 || status == 429 || status >= 500 && status < 600) {
    return TryAgain(
      TryAgainReason.busy,
      status: status,
      after: readRetryAfter(answer.headers['retry-after']),
    );
  }
  if (status >= 400 && status < 500 && status != 416) return refused;
  if (status != 200 && status != 206 && status != 416) return notUnderstood;

  final (:from, :until, :size) = _placeOf(answer, askedFrom: askedFrom);
  if (askedFrom == null && from != 0) return notUnderstood;
  if (status != 416 && answer.first.isEmpty) return notUnderstood;

  // What stands at a film's beginning says what it is. In its middle there is
  // nothing to see.
  if (from == 0) {
    switch (_lookAt(answer)) {
      case _Look.playlist:
        return const PlaylistInstead();
      case _Look.text:
        return answer.isAllHttps
            ? refused
            : TryAgain(TryAgainReason.signIn, status: status);
      case _Look.compressed:
        return notUnderstood;
      case _Look.film:
        break;
    }
  }

  final ranges = askedFrom == from && _namedStretch(answer) != null;
  final ours = standing.size;
  // Many a dead link brings a short clip. It mustn't take the film's place, also
  // where nothing is there yet, or only what v2 has left.
  if (size != null &&
      !standing.justChosen &&
      size < (ours ?? standing.least) * clipShare) {
    return refused;
  }
  if (ours != null && size != null && size != ours) {
    // The part is given up for a film, not for a number: that one is looked at
    // from its first byte before anybody touches ours.
    return from == 0
        ? AnotherFilm(until: until, size: size, ranges: ranges)
        : AskAgain(from: askedFrom == 0 ? null : 0);
  }
  if (from == null || from > (askedFrom ?? 0)) {
    return const AskAgain(from: null);
  }
  return standing.isPart
      ? ToCompare(from: from, until: until, size: size, ranges: ranges)
      : TheFilm(until: until, size: size, ranges: ranges);
}

/// How much of an answer has to be read before [verdictOn] can tell what it
/// is, from its [status] and [headers]: [usual], or [ofAPage] where only the
/// page itself says whether it is a bot check.
int bytesToLookAt(
  int status,
  Map<String, String> headers, {
  required int usual,
  required int ofAPage,
}) {
  final isOpen =
      triageChallengeHeaders(status, (name) => headers[name]) ==
      ChallengeTriage.unsure;
  final type = headers['content-type']?.toLowerCase() ?? '';
  final isPage = status == 200 && (type.isEmpty || type.contains('html'));
  return isOpen || isPage ? ofAPage : usual;
}

bool _isBotCheck(SiteAnswer answer) {
  String? header(String name) => answer.headers[name];
  final triage = triageChallengeHeaders(answer.status, header);
  final text = utf8.decode(answer.first, allowMalformed: true);
  return ChallengeTriage.challenge ==
      switch (triage) {
        ChallengeTriage.none => triageChallengePage(
          answer.status,
          header,
          text,
        ),
        ChallengeTriage.unsure => triageChallengeBody(text),
        ChallengeTriage.challenge || ChallengeTriage.block => triage,
      };
}

/// What stands at the beginning of a film's place.
enum _Look { film, playlist, text, compressed }

/// Looks at the first bytes of [answer]. What the site calls it counts for
/// nothing: many call every film a mere stream of bytes, some call it a text,
/// and an error's page often has the film's type.
_Look _lookAt(SiteAnswer answer) {
  final first = answer.first;
  if (isPlaylist(Uri(), null, first)) return _Look.playlist;
  if (isWebPage(null, first) || _isWideText(first) || !first.any(_isInNoText)) {
    return _Look.text;
  }
  final form = answer.headers['content-encoding']?.trim().toLowerCase();
  // Many a store says so of a film that isn't compressed at all.
  return _compressed.contains(form) && endingByBytes(first) == null
      ? _Look.compressed
      : _Look.film;
}

/// The forms of an answer in which no byte is the film's own.
const Set<String> _compressed = {
  'gzip',
  'x-gzip',
  'deflate',
  'br',
  'zstd',
  'compress',
  'x-compress',
};

/// Whether [first] begins as a page in UTF-16 does. Half of its bytes are zeros,
/// so it would look like a film's.
///
/// Its mark alone doesn't tell: of a stream's locked parts one in 32,768 begins
/// with the same two bytes.
bool _isWideText(List<int> first) {
  if (first.length < 2) return false;
  final isSmallFirst = first[0] == 0xff && first[1] == 0xfe;
  if (!isSmallFirst && !(first[0] == 0xfe && first[1] == 0xff)) return false;
  final letters = math.min(32, first.length ~/ 2 - 1);
  var zeros = 0;
  for (var k = 1; k <= letters; k++) {
    if (first[2 * k + (isSmallFirst ? 1 : 0)] == 0) zeros++;
  }
  return zeros * 2 >= letters;
}

/// Whether [byte] stands in no text: a control character, but for those that
/// end a line, set a tab or turn a page. A film's first kilobyte is full of
/// them.
bool _isInNoText(int byte) =>
    byte < 0x20 && !(byte >= 0x09 && byte <= 0x0d) && byte != 0x1b;

/// Which bytes of the film an answer holds: where it begins, null when nobody
/// knows; where it ends; and the size of the whole.
typedef _Place = ({int? from, int? until, int? size});

final RegExp _stretch = RegExp(
  r'^\s*bytes[\s=]+(\d+)\s*-\s*(\d+)\s*/\s*(\d+|\*)\s*$',
  caseSensitive: false,
);

final RegExp _noStretch = RegExp(
  r'^\s*bytes[\s=]+\*\s*/\s*(\d+)\s*$',
  caseSensitive: false,
);

/// The stretch that `Content-Range` names, or null when it names none, or one
/// that can't be.
_Place? _namedStretch(SiteAnswer answer) {
  final named = _stretch.firstMatch(answer.headers['content-range'] ?? '');
  if (named == null) return null;
  final from = int.tryParse(named[1]!);
  final last = int.tryParse(named[2]!);
  final size = int.tryParse(named[3]!);
  if (from == null || last == null || last < from) return null;
  if (named[3] != '*' && (size == null || last >= size)) return null;
  return (from: from, until: last + 1, size: size);
}

_Place _placeOf(SiteAnswer answer, {required int? askedFrom}) {
  if (answer.status == 416) {
    final said = _noStretch.firstMatch(answer.headers['content-range'] ?? '');
    return (from: null, until: null, size: int.tryParse(said?[1] ?? ''));
  }
  // Also of a 200: some answer so to a range.
  if (_namedStretch(answer) case final named?) return named;
  final length = int.tryParse(answer.headers['content-length'] ?? '');
  if (answer.status == 200) return (from: 0, until: length, size: length);
  final isWhole =
      askedFrom == null &&
      !(answer.headers['content-type'] ?? '').toLowerCase().contains(
        'multipart',
      );
  // The length of a 206 is the stretch's, never the film's.
  return (from: isWhole ? 0 : null, until: isWhole ? length : null, size: null);
}
