import 'dart:convert';
import 'dart:typed_data';

import '../files/stream_parts.dart';
import '../files/stream_wish.dart';
import '../hls/hls_choice.dart';
import '../hls/hls_list.dart';
import '../hls/hls_refusal.dart';
import '../hls/language_code.dart';
import 'answer.dart';
import 'asker.dart';
import 'site_cookies.dart';
import 'stop_sign.dart';

/// What the lists of a link have come to.
sealed class StreamLook {
  const StreamLook();
}

/// It is a stream that can be saved, from these [parts].
final class StreamFound extends StreamLook {
  const StreamFound(this.parts, {this.subtitles = const []});

  final StreamParts parts;

  /// Those that its list names for the chosen picture. They aren't in
  /// [parts].
  final List<HlsTrack> subtitles;

  @override
  String toString() => 'StreamFound($parts)';
}

/// The list has one part, and that is a whole film: [link] leads to it.
final class StreamIsFilm extends StreamLook {
  const StreamIsFilm(this.link);

  final SiteLink link;

  @override
  String toString() => 'StreamIsFilm';
}

/// It is a stream that can't be saved, for [why] where its lists say that. Else
/// they are of a kind that nobody here reads.
final class StreamRefused extends StreamLook {
  const StreamRefused([this.why]);

  final HlsRefusal? why;

  @override
  String toString() => 'StreamRefused(${why?.name})';
}

/// A list couldn't be read. The [verdict] is that on a film: with a
/// [FilmFollows] there was something else than a list at the link.
final class StreamNotRead extends StreamLook {
  const StreamNotRead(this.verdict, {this.isHeldBack = false});

  final Verdict verdict;

  /// Whether the site can have refused for want of an `Authorization` that it
  /// wasn't sent ([Answered.isHeldBack]).
  final bool isHeldBack;

  @override
  String toString() => 'StreamNotRead($verdict)';
}

/// Goes from a link through its lists to a stream's parts (plan 5D, R1 to R6),
/// for the engine and for the app's own check alike.
///
/// It fetches lists and nothing else, and it never throws.
final class StreamLists {
  const StreamLists(this._asker, {this._cookies});

  final Asker _asker;

  /// Those of the whole film: a list's answer can set some for its parts.
  final SiteCookies? _cookies;

  /// Reads the lists of [link], and chooses by the [wish]. [mark] is the link's
  /// (`Recipe.linkMark`).
  ///
  /// With a [text] that is the list itself, which exists nowhere on the web.
  /// [inCompany] is as in [Asker.whole], and a [stop] ends it.
  Future<StreamLook> look(
    SiteLink link,
    StreamWish wish, {
    required String mark,
    String? text,
    bool inCompany = false,
    StopSign? stop,
  }) async {
    final sign = stop ?? StopSign();
    Future<_Read> read(SiteLink from) => sign.during(
      (stopped) => _read(from, inCompany: inCompany, stopped: stopped),
    );

    final first = text == null
        ? await read(link)
        : _listIn(text, Uri.parse(link.address.trim()), link);
    final HlsMedia picture;
    final sounds = <StreamSound>[];
    var subtitles = const <HlsTrack>[];
    int? bandwidth;
    switch (first) {
      case _NotRead(:final look):
        return look;
      case _ReadList(list: final HlsMedia list):
        picture = list;
      case _ReadList(list: final HlsMaster film):
        HlsPicture choose({Duration? length}) => choosePicture(
          film,
          named: wish.named,
          atMost: wish.atMost,
          showsAtMost: wish.showsAtMost,
          hasRoom: length == null
              ? null
              : (picture) => _hasRoom(picture, length, wish.room),
        );
        var chosen = choose();
        var beside = const <HlsTrack>[];
        // One after the other: some sites allow one line, and refuse the rest.
        final media = <HlsMedia>[];
        final known = <Uri, HlsMedia>{};
        // How long the film is, and so how large, only its own list says.
        for (var isAgain = false; ; isAgain = true) {
          media.clear();
          beside = chooseSounds(film, chosen, languages: wish.languages);
          if (beside.isEmpty && isSoundLost(film, chosen)) {
            return const StreamRefused();
          }
          for (final address in [
            chosen.address,
            for (final sound in beside) sound.address!,
          ]) {
            // Two pictures mostly have the same sound.
            if (known[address] case final list?) {
              media.add(list);
              continue;
            }
            switch (await read(link.at(address))) {
              case _NotRead(look: StreamNotRead(verdict: FilmFollows())):
                // The link's own list is there, and names something else.
                return const StreamRefused();
              case _NotRead(:final look):
                return look;
              case _ReadList(list: final HlsMedia list):
                media.add(known[address] = list);
              case _ReadList():
                // A list of lists below the first one, or the first once more.
                return const StreamRefused();
            }
          }
          if (isAgain || wish.room == null) break;
          final fitting = choose(length: media.first.length);
          if (identical(fitting, chosen)) break;
          chosen = fitting;
        }
        picture = media.first;
        for (final (k, sound) in beside.indexed) {
          sounds.add((
            language: languageOfTrack(sound.language, sound.name),
            list: media[k + 1],
          ));
        }
        bandwidth = chosen.average ?? chosen.bandwidth;
        subtitles = [
          for (final track in film.tracks)
            // Some name them and forget to say which picture they belong to.
            if (track.kind == HlsTrackKind.subtitles &&
                (chosen.subtitles ?? track.group) == track.group)
              track,
        ];
    }
    final refusal = HlsRefusal.of(picture, [for (final it in sounds) it.list]);
    if (refusal != null) return StreamRefused(refusal);
    if (picture.parts case [final only]
        when only.range == null &&
            only.lock == null &&
            only.head == null &&
            sounds.isEmpty &&
            subtitles.isEmpty) {
      return StreamIsFilm(link.at(only.address));
    }
    return StreamFound(
      StreamParts(
        link: mark,
        picture: picture,
        sounds: sounds,
        bandwidth: bandwidth,
      ),
      subtitles: subtitles,
    );
  }

  /// Whether a film of this [length] in this [picture] is no larger than [room],
  /// as far as its list says how fast it runs.
  static bool _hasRoom(HlsPicture picture, Duration length, int? room) {
    final bits = picture.average ?? picture.bandwidth;
    return room == null ||
        bits == null ||
        bits / 8 * length.inMilliseconds / 1000 <= room;
  }

  Future<_Read> _read(
    SiteLink link, {
    required bool inCompany,
    required Future<void> stopped,
  }) async {
    final whole = await _asker.whole(
      link,
      most: hlsBytesMost,
      isIt: beginsAsList,
      hasEnd: _hasEnd,
      inCompany: inCompany,
      cookies: _cookies,
      stopped: stopped,
    );
    switch (whole) {
      case WholeNot(verdict: PlaylistInstead()):
        // DASH.
        return const _NotRead(StreamRefused());
      case WholeNot(:final verdict, :final isHeldBack):
        return _NotRead(StreamNotRead(verdict, isHeldBack: isHeldBack));
      case WholeTooLong():
        return const _NotRead(StreamRefused());
      case WholeCame(:final bytes, :final from):
        return _listIn(utf8.decode(bytes, allowMalformed: true), from, link);
    }
  }

  static _Read _listIn(String text, Uri from, SiteLink link) {
    try {
      return _ReadList(listIn(text, from, link));
    } on HlsFault {
      return const _NotRead(StreamRefused());
    }
  }

  /// The list that [text] is, which came [from] there and belongs to the film of
  /// [link]. Throws an [HlsFault] when it is none.
  static HlsList listIn(String text, Uri from, SiteLink link) {
    final rules = link.rules;
    return readHls(
      text.startsWith('\ufeff') ? text.substring(1) : text,
      from,
      takesQuery: rules == null
          ? null
          : (address) =>
                address.host == from.host || rules.isMirror(address.host),
    );
  }

  /// Whether [first], the beginning of an answer, is that of a list. Some forget
  /// the first line, `#EXTM3U`.
  static bool beginsAsList(Uint8List first) => utf8
      .decode(first, allowMalformed: true)
      .replaceFirst('\ufeff', '')
      .trimLeft()
      .startsWith('#EXT');
}

/// Whether [all] of a list has its last line. A list of lists has none.
bool _hasEnd(Uint8List all) =>
    utf8.decode(all, allowMalformed: true).contains('#EXT-X-ENDLIST');

sealed class _Read {
  const _Read();
}

final class _ReadList extends _Read {
  const _ReadList(this.list);

  final HlsList list;
}

final class _NotRead extends _Read {
  const _NotRead(this.look);

  final StreamLook look;
}
