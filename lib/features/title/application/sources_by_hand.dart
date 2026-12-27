/// The search by hand of a sources panel (plan 4D, 4D-R14): a person says which
/// title Nuvio's scrapers are to be asked for, when they found the wrong one or
/// none.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, TmdbKind;
import 'package:sky_data/sky_data.dart' show TmdbListItem, TmdbNoKey;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, NuvioStreamRequest;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show withScopeToken;
import 'package:skystream/common/extensions/link_gatherer.dart'
    show scrapedEpisodeOf;
import 'package:skystream/common/extensions/sources_calls.dart'
    show sourcesCallsProvider;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;

part 'sources_by_hand.g.dart';

/// A title that Nuvio's scrapers are asked for by hand.
@immutable
final class NuvioAim {
  const NuvioAim({
    required this.id,
    this.kind,
    this.title,
    this.year,
    this.posterUrl,
  });

  /// Its TMDB id, or its IMDb one (`tt…`).
  final String id;

  /// What it is, where the panel's title may be either ([kindsByHand]). Null
  /// where that says it, or for an id that doesn't say.
  final TmdbKind? kind;

  /// What TMDB calls it, its year and its poster; null for one that was given
  /// by its id alone.
  final String? title;
  final int? year;
  final String? posterUrl;

  /// What the scrapers are asked for: this film, or of this series the
  /// [episode] that is to be played.
  NuvioStreamRequest requestFor(Episode? episode) {
    final asked = kind == TmdbKind.movie ? null : episode;
    return NuvioStreamRequest(
      tmdbId: id,
      mediaType: asked == null ? 'movie' : 'tv',
      season: asked?.season,
      episode: asked?.episode,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NuvioAim &&
      other.id == id &&
      other.kind == kind &&
      other.title == title &&
      other.year == year &&
      other.posterUrl == posterUrl;

  @override
  int get hashCode => Object.hash(id, kind, title, year, posterUrl);

  /// Its id alone: a title may be what someone typed.
  @override
  String toString() => 'NuvioAim($id)';
}

/// The kinds of title that can be named by hand for [request]'s panel, the
/// likelier first: a series for an episode, a film for a film. A show with one
/// entry so far may be either, since some providers list a film so.
Set<TmdbKind> kindsByHand(SourcesRequest request) => {
  if (scrapedEpisodeOf(request.title.item, request.episode) != null)
    TmdbKind.tv,
  if (request.episode == null) TmdbKind.movie,
};

/// What a text typed for the search by hand says.
@immutable
final class ByHandText {
  const ByHandText._({this.id, this.kind, this.isIdAlone = false});

  /// The id in it: a TMDB one, or an IMDb one (`tt…`). Null for a name.
  final String? id;

  /// The kind of title an address names, or null where it doesn't say.
  final TmdbKind? kind;

  /// Whether it can be nothing but an id: a number may be a name, as "1917" is.
  final bool isIdAlone;

  static final _tmdbAddress = RegExp(
    r'^(?:https?://)?(?:www\.)?themoviedb\.org/(movie|tv)/([1-9]\d{0,8})(?!\d)',
    caseSensitive: false,
  );
  static final _tmdbId = RegExp(
    r'^tmdb\s*[:/]\s*([1-9]\d{0,8})$',
    caseSensitive: false,
  );
  static final _imdbId = RegExp(
    r'^(?:(?:https?://)?(?:www\.|m\.)?imdb\.com/(?:[a-z-]{2,7}/)?title/)?'
    r'(tt\d{5,12})(?:[/?#].*)?$',
    caseSensitive: false,
  );
  static final _number = RegExp(r'^[1-9]\d{0,8}$');

  /// Reads [typed]: `603`, `tmdb:603`, an address of themoviedb.org, `tt0133093`
  /// or an address of imdb.com; anything else is a name.
  factory ByHandText.read(String typed) {
    final text = typed.trim();
    if (_tmdbAddress.firstMatch(text) case final match?) {
      return ByHandText._(
        id: match[2],
        kind: match[1]!.toLowerCase() == 'tv' ? TmdbKind.tv : TmdbKind.movie,
        isIdAlone: true,
      );
    }
    if ((_tmdbId.firstMatch(text) ?? _imdbId.firstMatch(text))
        case final match?) {
      return ByHandText._(id: match[1]!.toLowerCase(), isIdAlone: true);
    }
    return ByHandText._(id: _number.hasMatch(text) ? text : null);
  }

  bool get isImdb => id?.startsWith('tt') ?? false;
}

/// Why there is nothing to choose, or not all there could be.
enum ByHandNote {
  /// Names can't be looked up without a TMDB key: only an id works.
  needsKey,

  /// An IMDb id is looked up with a TMDB key, and there is none.
  imdbNeedsKey,

  /// The address is a film's for an episode, or a series' for a film.
  otherKind,

  /// TMDB knows no title of that name and kind.
  noMatch,

  /// TMDB couldn't be asked, or gave no answer that can be read.
  failed,
}

/// What the form of the search by hand shows for the text that is in it.
@immutable
final class ByHandView {
  const ByHandView({this.matches = const [], this.isAsking = false, this.note});

  /// The titles to choose from, the likeliest first. While TMDB is asked they
  /// are those of the text before.
  final List<NuvioAim> matches;

  /// Whether TMDB is asked about the text, or will be in a moment.
  final bool isAsking;
  final ByHandNote? note;

  /// What the form's own button takes: the likeliest title for the text as it
  /// stands, or null while there is none.
  NuvioAim? get first => isAsking ? null : matches.firstOrNull;

  @override
  bool operator ==(Object other) =>
      other is ByHandView &&
      listEquals(other.matches, matches) &&
      other.isAsking == isAsking &&
      other.note == note;

  @override
  int get hashCode => Object.hash(Object.hashAll(matches), isAsking, note);
}

/// The titles that what is typed can mean, for one open form over [request]'s
/// panel.
///
/// An id is known at once and asks nobody. A name is looked up at TMDB, 300 ms
/// after the last letter, and only the answer to the last question is shown.
/// Titles of the other kind are left out: a film has no episode to ask for.
/// Nothing typed is kept or logged, and what is still asked ends with the form.
@riverpod
class SourcesByHand extends _$SourcesByHand {
  /// How long no letter is typed before TMDB is asked.
  static const Duration pause = Duration(milliseconds: 300);

  /// How many titles there are to choose from at the most.
  static const int most = 6;

  late Set<TmdbKind> _kinds;
  Timer? _timer;
  CallScope? _question;

  @override
  ByHandView build(SourcesRequest request) {
    _kinds = kindsByHand(request);
    ref.onDispose(_stop);
    return const ByHandView();
  }

  void _stop() {
    _timer?.cancel();
    _question?.cancel();
  }

  /// [kind], where it isn't known without it.
  TmdbKind? _saidKind(TmdbKind? kind) => _kinds.length > 1 ? kind : null;

  /// The field says [text] now. With [atOnce] nobody types any more.
  void read(String text, {bool atOnce = false}) {
    _stop();
    final said = ByHandText.read(text);
    if (said case ByHandText(:final id?, isIdAlone: true)) {
      state = switch (said) {
        ByHandText(:final kind?) when !_kinds.contains(kind) =>
          const ByHandView(note: ByHandNote.otherKind),
        ByHandText(isImdb: true)
            when !ref.read(sourcesCallsProvider).hasTmdbKey =>
          const ByHandView(note: ByHandNote.imdbNeedsKey),
        _ => ByHandView(
          matches: [NuvioAim(id: id, kind: _saidKind(said.kind))],
        ),
      };
      return;
    }
    final byId = [if (said.id case final id?) NuvioAim(id: id)];
    if (!ref.read(tmdbClientProvider).hasKey) {
      state = ByHandView(matches: byId, note: ByHandNote.needsKey);
      return;
    }
    if (text.trim().isEmpty) {
      state = const ByHandView();
      return;
    }
    state = ByHandView(matches: state.matches, isAsking: true);
    if (atOnce) {
      unawaited(_ask(text.trim(), byId));
    } else {
      _timer = Timer(pause, () => unawaited(_ask(text.trim(), byId)));
    }
  }

  /// A year at the end of a name: "Low Orbit 2019", "Low Orbit (2019)".
  static final _yearAtTheEnd = RegExp(
    r'^(.*[^\s,])[\s,]+\(?((?:19|20)\d\d)\)?$',
  );

  /// Asks TMDB for the titles called [name], after which come [byId].
  Future<void> _ask(String name, List<NuvioAim> byId) async {
    final question = _question = CallScope();
    try {
      var found = await _named(name, question);
      // TMDB looks for a year in the name itself, where it hardly ever stands.
      if (found.isEmpty && !question.isCancelled) {
        if (_yearAtTheEnd.firstMatch(name) case final match?) {
          final year = int.parse(match[2]!);
          final all = await _named(match[1]!, question);
          found = [
            ...all.where((title) => title.year == year),
            ...all.where((title) => title.year != year),
          ];
        }
      }
      if (question.isCancelled) return;
      final matches = [
        for (final title in found.take(most))
          NuvioAim(
            id: '${title.id}',
            kind: _saidKind(title.kind),
            title: title.title,
            year: title.year,
            posterUrl: title.posterUrl,
          ),
        ...byId,
      ];
      state = ByHandView(
        matches: matches,
        note: matches.isEmpty ? ByHandNote.noMatch : null,
      );
    } on TmdbNoKey {
      _failed(question, byId, ByHandNote.needsKey);
    } on Object {
      // Offline, or an answer nobody can read. TMDB's client logs why, without
      // what was asked.
      _failed(question, byId, ByHandNote.failed);
    }
  }

  void _failed(CallScope question, List<NuvioAim> byId, ByHandNote why) {
    if (question.isCancelled) return;
    state = ByHandView(matches: byId, note: why);
  }

  Future<List<TmdbListItem>> _named(String name, CallScope question) async {
    final page = await withScopeToken(
      question,
      (token) => ref.read(tmdbClientProvider).search(name, cancelToken: token),
    );
    return [
      for (final title in page.items)
        if (_kinds.contains(title.kind)) title,
    ];
  }
}
