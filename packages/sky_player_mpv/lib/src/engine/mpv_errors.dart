import 'dart:io' show HttpStatus;

import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_error.dart';
import '../client/mpv_event.dart';

/// What a line of mpv's log says about the source that is open.
enum MpvSign {
  /// The server said no. Not with 408 and 429: those mean "later".
  refused,

  /// No answer, one that broke off, or one that means "later".
  lost,

  /// As [lost], and mpv asks again by itself.
  lostButTriesAgain,

  /// As [lost], and mpv waits for the server until it says [isBack] or
  /// [givenUp]. Ours alone does that.
  lostAndWaits,

  /// As [lostAndWaits]: the server refuses a film in parts altogether, not one
  /// part that isn't there.
  refusesAll,

  /// The server that was lost answers again.
  isBack,

  /// mpv doesn't wait for the server any longer, and has given up what it asked
  /// for.
  givenUp,

  /// As [givenUp], but only the part that mpv asked for is missing: the server had
  /// others meanwhile.
  partGivenUp,

  /// As [lost], and the rest of what was being read is gone with it.
  lostAndLeftOut,

  /// mpv asks for the rest of an answer that came in part. By itself that is no
  /// trouble.
  triesAgain,

  /// mpv gets the rest over another connection, since the one it had fell silent
  /// or had to wait for long. By itself that is no trouble either.
  goesOnAnew,

  /// Asked for a part of a film that has come as a whole, the server has sent it.
  sendsParts,

  /// As [sendsParts], and it has not.
  sendsNoParts,

  /// What failed was the start of a request, not the rest of one that had
  /// begun. Comes right behind [refused] or [lost].
  notOpened,

  /// What failed was a piece of the film: a segment, a fragment or a key. Comes
  /// behind [refused] or [lost].
  partFailed,

  /// The same, and mpv has given that piece up.
  partLeftOut,

  /// FFmpeg did read a playlist of HLS or DASH, but its first segment is no
  /// film: a web page that says no, or nothing at all.
  emptyStream,

  /// It is a playlist of HLS by what stands in it, but neither its address nor its
  /// type says so. FFmpeg leaves it alone then.
  unnamedPlaylist,

  /// The rest of the file, or of a playlist, isn't read any more. A file that
  /// is cut off says so too, with nothing about the connection before it.
  restLeftOut,

  /// A piece of sound or a picture made no sense to its decoder.
  undecoded,

  /// Nothing here can decode the picture or the sound.
  noDecoder,

  /// The next picture is seconds later than the last one, so something may be
  /// missing between them: see [leapIn].
  leap,

  /// A live playlist has begun anew, and mpv gets nothing more from it.
  newEncoder,
}

/// What [line] says about the source, or null.
///
/// A server that is gone brings three thousand lines in a second, so this looks
/// at who wrote the line first.
MpvSign? signOf(MpvLogMessage line) => switch (line.prefix) {
  'curl' => _signOfCurl(line),
  'ffmpeg/demuxer' => _signOfReader(line.text),
  'ffmpeg' =>
    line.text.startsWith('Not detecting m3u8/hls with non standard extension')
        ? MpvSign.unnamedPlaylist
        : null,
  'stream' =>
    line.text.startsWith('Failed to open ') ? MpvSign.notOpened : null,
  'vd' || 'ad' => _signOfDecoder(line.text),
  'cplayer' => leapIn(line.text) == null ? null : MpvSign.leap,
  _ => null,
};

MpvSign? _signOfCurl(MpvLogMessage line) {
  if (line.level != 'error' && line.level != 'warn') return null;
  final text = line.text;
  if (text.startsWith(_httpError)) {
    return MpvTrouble(text).isRefusal ? MpvSign.refused : MpvSign.lost;
  }
  if (text == _onlyRedirects) return MpvSign.refused;
  if (_causeOfWait(text) != null) {
    return text.startsWith(_refusesAll)
        ? MpvSign.refusesAll
        : MpvSign.lostAndWaits;
  }
  if (text.startsWith('The server is back after ')) return MpvSign.isBack;
  if (text.startsWith('Gave up on the server after ')) return MpvSign.givenUp;
  if (text.startsWith('Gave up on a single segment after ')) {
    return MpvSign.partGivenUp;
  }
  if (text == 'Going on over a new connection') return MpvSign.goesOnAnew;
  if (text == 'The server sends the file in parts, too') {
    return MpvSign.sendsParts;
  }
  if (text == 'The server sends the file only as a whole') {
    return MpvSign.sendsNoParts;
  }
  if (text.contains(', retrying (#')) {
    return text.startsWith('Transferred a partial file')
        ? MpvSign.triesAgain
        : MpvSign.lostButTriesAgain;
  }
  // At each request, once curl can't work. FFmpeg's own network takes over.
  if (text.startsWith('libcurl failed ')) return null;
  if (text.startsWith('transfer failed: ')) {
    // mpv breaks an answer off by itself once it has told its status. This is
    // the echo of that.
    return text.endsWith('Failed writing received data to disk/application')
        ? null
        : MpvSign.lostAndLeftOut;
  }
  return MpvSign.lost;
}

MpvSign? _signOfReader(String text) {
  if (text.startsWith('hls: ')) {
    // Subtitles say the same without a number, and the film goes on.
    if (text.startsWith('hls: Failed to open segment of ')) return null;
    if (text.startsWith('hls: Failed to open segment ') ||
        text.startsWith('hls: Unable to open key file ')) {
      return MpvSign.partFailed;
    }
    if (text.endsWith(' failed too many times, skipping') ||
        // The film was away for longer than a live playlist keeps its parts.
        text.endsWith(' segments ahead, expired from playlists') ||
        text.startsWith('hls: Failed to open an initialization section ')) {
      return MpvSign.partLeftOut;
    }
    if (text.startsWith('hls: Failed to reload playlist ')) {
      return MpvSign.restLeftOut;
    }
    if (text.startsWith('hls: Error when loading first segment ')) {
      return MpvSign.emptyStream;
    }
    return text.startsWith('hls: Media sequence changed unexpectedly: ')
        ? MpvSign.newEncoder
        : null;
  }
  // "… fragment of playlist" or "… an initialization section"
  if (text.startsWith('dash: Failed to open ')) return MpvSign.partLeftOut;
  if (text.startsWith('dash: Error when loading first fragment ')) {
    return MpvSign.emptyStream;
  }
  final isCutOff =
      text.endsWith(': partial file') ||
      text.startsWith('matroska,webm: File ended prematurely') ||
      text.startsWith('matroska,webm: Read error');
  return isCutOff ? MpvSign.restLeftOut : null;
}

MpvSign? _signOfDecoder(String text) {
  if (text.startsWith('Failed to initialize a decoder')) {
    return MpvSign.noDecoder;
  }
  return text.startsWith('Error decoding audio') ||
          text.startsWith('Error while decoding frame')
      ? MpvSign.undecoded
      : null;
}

/// From when to when the picture leaps in a line that means [MpvSign.leap], as
/// mpv counts the time. Null for any other line.
///
/// mpv says the same at a cut in a playlist, where the time stands still or
/// steps back. Nothing is missing there.
({Duration from, Duration to})? leapIn(String text) {
  if (!text.startsWith(_leap)) return null;
  final times = text.substring(_leap.length).split(' -> ');
  return switch (times.map(double.tryParse).toList()) {
    [final double from, final double to] when to > from => (
      from: _seconds(from),
      to: _seconds(to),
    ),
    _ => null,
  };
}

Duration _seconds(double seconds) =>
    Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round());

/// What went wrong between mpv and the server, in mpv's own words.
@immutable
final class MpvTrouble {
  const MpvTrouble(this._line);

  /// The first line of `[curl]` about it: those behind it are advice.
  final String _line;

  /// What went wrong. For the app it goes through [toFailure].
  String get text => _causeOfWait(_line) ?? _line;

  /// 403 in "HTTP error 403". Null when no answer came. mpv doesn't say the number
  /// of a redirect: 302 stands for all of them.
  int? get status => switch (text) {
    _onlyRedirects => HttpStatus.found,
    final text when text.startsWith(_httpError) => int.tryParse(
      text.substring(_httpError.length),
    ),
    _ => null,
  };

  /// The server said no. Else the connection was lost.
  bool get isRefusal => switch (status) {
    null || 408 || 425 || 429 => false,
    final status => status == HttpStatus.found || status ~/ 100 == 4,
  };

  /// Whether it is a refusal that may be over in a minute: some servers count what
  /// is asked of them. That a link has run out they say in the same way.
  bool get mayPass => status == HttpStatus.forbidden;

  /// The link is one that has run out.
  bool get isExpired => status == 403 || status == 410;

  Failed toFailure({bool recoverable = false}) => Failed(
    kind: isExpired ? FailureKind.expired : FailureKind.network,
    message: failureText(text),
    recoverable: recoverable,
    httpStatus: status,
  );
}

/// What it means that a file ended with [error], one of [MpvError].
///
/// [trouble] is what the log told before it, and [noDecoder] the line about a
/// missing decoder. Null: it may be a plain list of films. It was
/// [openedAsStream], as `demuxer=lavf` does, and FFmpeg can't read such a list.
/// Without that option mpv can. It is none when the log told of an
/// [MpvSign.emptyStream].
Failed? failureOfEnd(
  int error, {
  MpvTrouble? trouble,
  String? noDecoder,
  bool isLocal = false,
  bool hasKeys = false,
  bool openedAsStream = false,
  bool isEmptyStream = false,
}) {
  Failed failed(FailureKind kind, [String? text]) =>
      Failed(kind: kind, message: failureText(text ?? mpvErrorName(error)));
  return switch (error) {
    MpvError.loadingFailed ||
    MpvError.unknownFormat when trouble != null => trouble.toFailure(),
    MpvError.loadingFailed => failed(
      isLocal ? FailureKind.source : FailureKind.network,
    ),
    MpvError.unknownFormat when openedAsStream && !isEmptyStream => null,
    MpvError.unknownFormat => failed(FailureKind.source),
    MpvError.nothingToPlay when noDecoder != null => failed(
      FailureKind.decoder,
      noDecoder,
    ),
    MpvError.nothingToPlay => failed(
      hasKeys ? FailureKind.drm : FailureKind.source,
    ),
    MpvError.unsupported => failed(FailureKind.unsupported),
    _ => failed(FailureKind.unknown),
  };
}

/// [text] as a [Failed] may show it: without addresses, and not endless.
String failureText(String text) {
  final clean = withoutAddresses(text);
  return clean.length > _longest ? clean.substring(0, _longest) : clean;
}

/// "HTTP error 503" in "Lost the server (HTTP error 503), waiting for it", which
/// our mpv says of a film that is open. Null for any other line.
String? _causeOfWait(String text) {
  if (!text.endsWith(_waiting)) return null;
  for (final start in const [_lost, _refusesAll]) {
    if (text.startsWith(start)) {
      return text.substring(start.length, text.length - _waiting.length);
    }
  }
  return null;
}

const _httpError = 'HTTP error ';

/// The server has sent mpv on sixteen times, and never answered. It may wait for
/// a cookie that mpv doesn't give it.
const _onlyRedirects = 'error: Number of redirects hit maximum amount';
const _lost = 'Lost the server (';
const _refusesAll = 'The server refuses everything (';
const _waiting = '), waiting for it';
const _leap = 'Invalid video timestamp: ';
const _longest = 300;
