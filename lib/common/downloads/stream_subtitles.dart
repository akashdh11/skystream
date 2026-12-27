/// The subtitles that a stream's own list names (plan 5D, R5).
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;
import 'package:sky_downloads/sky_downloads.dart'
    show
        Asker,
        Came,
        CameDamaged,
        CameTooLarge,
        HlsTrack,
        NotCame,
        NotWanted,
        StopSign,
        StreamFound,
        StreamLists,
        StreamTexts,
        languageForFile;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_sites.dart';
import 'package:skystream/common/downloads/side_files.dart'
    show WantedSubtitle, kMostSubtitles;
import 'package:skystream/common/downloads/site_check.dart' show siteLinkOf;

/// Finds the subtitles of streams.
abstract interface class StreamSubtitles {
  /// Reads the lists of [link], the first of which is [text] where it stands
  /// nowhere on the web. Null when they can't be read now, or [cancel] ends it.
  /// It never throws.
  Future<StreamTracks?> open(
    SavedLink link, {
    required CancelToken cancel,
    String? text,
  });
}

/// The subtitles of one stream.
abstract interface class StreamTracks {
  /// Those to save, each a list ([WantedSubtitle.isList]), the person's
  /// languages first.
  List<WantedSubtitle> get wanted;

  /// The file of [wanted], or null when there is none to save: nobody speaks in
  /// it, it is no text, or it is in another language and in so many parts that
  /// they aren't worth it. Throws when it isn't there now.
  ///
  /// [wanted] can be from an earlier reading of the lists: their addresses change
  /// from day to day, so it is known by its name and its language too.
  Future<Uint8List?> read(WantedSubtitle wanted);

  /// Ends what is being read. Whoever has opened them calls it.
  Future<void> close();
}

/// The app's [StreamSubtitles].
final class AppStreamSubtitles implements StreamSubtitles {
  const AppStreamSubtitles({
    required this._asker,
    required this._sites,
    required this._appLanguage,
    required this._languageName,
  });

  final Asker _asker;
  final DownloadSites _sites;

  /// The app's language, a code such as `hi`.
  final String Function() _appLanguage;

  /// Names the language of a code or a label.
  final String? Function(String tag) _languageName;

  @override
  Future<StreamTracks?> open(
    SavedLink link, {
    required CancelToken cancel,
    String? text,
  }) async {
    await _sites.ready();
    final site = siteLinkOf(link, _sites, isForLists: true);
    final stop = StopSign();
    unawaited(cancel.whenCancel.then((_) => stop.give()));
    // The same wish as the download's finds the same picture, whose clock the
    // subtitles go by.
    final look = await StreamLists(
      _asker,
    ).look(site, link.wish, mark: '', text: text, inCompany: true, stop: stop);
    if (look is! StreamFound || stop.isGiven) return null;
    final texts = StreamTexts(
      _asker,
      site,
      picture: look.parts.picture,
      limits: _asker.limits,
    );
    unawaited(cancel.whenCancel.then((_) => texts.leave()));
    return _AppTracks(
      texts,
      _ranked(look.subtitles, [_appLanguage(), ...link.wish.languages, 'en']),
    );
  }

  /// Those of [tracks] that can be saved, by the person's [languages]: the first
  /// one's before the next one's. One that only has what is said in another
  /// language is left out where the same language has all of it.
  List<_Track> _ranked(List<HlsTrack> tracks, List<String> languages) {
    String? codeOf(HlsTrack track) => languageForFile(track.language);
    String keyOf(HlsTrack track) => codeOf(track) ?? track.name;
    final full = {
      for (final track in tracks)
        if (!track.isForced) keyOf(track),
    };
    final there = [
      for (final track in tracks)
        if (!track.isForced || !full.contains(keyOf(track))) track,
    ];
    final codes = [for (final it in languages) languageForFile(it)];
    final names = [for (final it in languages) _languageName(it)];
    int rankOf(HlsTrack track) {
      final code = codeOf(track);
      final name = code == null ? _languageName(track.name) : null;
      final at = code != null
          ? codes.indexOf(code)
          : name == null
          ? -1
          : names.indexOf(name);
      return at < 0 ? languages.length : at;
    }

    final ranked = [
      for (final track in there)
        (
          track: track,
          rank: rankOf(track),
          isAtAnyLength:
              there.length == 1 ||
              track.isDefault ||
              rankOf(track) < languages.length,
        ),
    ];
    return [
      for (var rank = 0; rank <= languages.length; rank++)
        for (final it in ranked)
          if (it.rank == rank) (it.track, isAtAnyLength: it.isAtAnyLength),
    ].take(kMostSubtitles).toList();
  }
}

/// A track, and whether it is worth however many parts it has.
typedef _Track = (HlsTrack track, {bool isAtAnyLength});

final class _AppTracks implements StreamTracks {
  const _AppTracks(this._texts, this._tracks);

  final StreamTexts _texts;
  final List<_Track> _tracks;

  @override
  List<WantedSubtitle> get wanted => [
    for (final (track, isAtAnyLength: _) in _tracks) _wantedOf(track),
  ];

  static WantedSubtitle _wantedOf(HlsTrack track) => WantedSubtitle(
    url: '${track.address}',
    label: track.name.isEmpty ? track.language ?? track.group : track.name,
    lang: track.language,
    isList: true,
  );

  @override
  Future<Uint8List?> read(WantedSubtitle wanted) async {
    _Track? same(bool Function(WantedSubtitle it) isIt) =>
        _tracks.where((it) => isIt(_wantedOf(it.$1))).firstOrNull;
    final found =
        same((it) => it.url == wanted.url) ??
        same((it) => it.label == wanted.label && it.lang == wanted.lang);
    if (found == null) return null;
    final (track, :isAtAnyLength) = found;
    final read = await _texts.read(
      track.address!,
      anyLength: isAtAnyLength,
      canLack: wanted.hasFailed,
    );
    return switch (read) {
      Came(:final it) => it,
      CameTooLarge() || CameDamaged() => null,
      NotCame() || NotWanted() => throw const _NotNow(),
    };
  }

  @override
  Future<void> close() => _texts.leave();
}

/// It says nothing of where.
final class _NotNow implements Exception {
  const _NotNow();
}
