/// Carrying an audio or subtitle choice across a reopen, and to the next time the
/// title is opened.
///
/// A failover and a recovery re-open media under a viewer who did nothing. The
/// reopen restores the position and, until this existed, nothing else - so the
/// audio and subtitles went back to whatever the engine picks for itself, which
/// is what a viewer watching a dubbed film or reading subtitles notices
/// immediately.
///
/// Ids alone cannot carry the choice. A recovery of the same file keeps them,
/// but a failover moves to a different provider's file where id 3 means
/// something else entirely. So a remembered pick keeps the language and the name
/// too, and only the language and the kind go along to another copy or to the
/// next episode ([RememberedTrack.elsewhere]).
library;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'track_language.dart';

/// A track the viewer was listening to or reading before a reopen.
class RememberedTrack {
  /// Creates a remembered pick.
  const RememberedTrack({
    this.id,
    this.language,
    this.name,
    this.flags = const {},
  });

  /// Snapshots [track], or null when there is nothing selected.
  static RememberedTrack? of(TrackInfo? track) => track == null
      ? null
      : RememberedTrack(
          id: track.ref.id,
          language: track.language,
          name: track.label,
          flags: track.flags,
        );

  /// The engine id at the time it was chosen. Null where that means nothing.
  final String? id;

  /// The track's language: its own tag, or for a track snapshotted from
  /// [withTrackLanguage] the language its name gives.
  final String? language;

  /// The track's display name: what tells it from the other tracks in its
  /// language, and all there is to go on when it has none.
  final String? name;

  /// What the engine said of its kind: forced, a commentary, for people who
  /// hear badly, a file beside the film.
  final Set<TrackFlag> flags;

  /// What is left of it on another copy of the film, and in another episode: its
  /// language, with the region or the script, and its kind. Null when it names no
  /// language: `Audio 1` and `Stereo` are any sound at all there.
  RememberedTrack? get elsewhere => _primarySubtag(language) == null
      ? null
      : RememberedTrack(
          language: language,
          // What only its name said of its kind.
          flags: {
            if (_isCommentary(name ?? '', flags)) TrackFlag.commentary,
            if (_isForced(name ?? '', flags)) TrackFlag.forced,
            if (_isForHardOfHearing(name ?? '', flags))
              TrackFlag.hearingImpaired,
          },
        );

  /// What [elsewhere] leaves, as a text that can be kept with the title: `ja`, or
  /// `pt-BR forced`. Null where that is nothing.
  String? get kept {
    final left = elsewhere;
    final language = _primarySubtag(left?.language);
    if (left == null || language == null || !_oneWord.hasMatch(language)) {
      return null;
    }
    return [
      withLanguageVariant(language, tag: left.language),
      for (final MapEntry(:key, :value) in _keptKinds.entries)
        if (left.flags.contains(value)) key,
    ].join(' ');
  }

  /// The track that [text] says, or null where it says none. A word that isn't
  /// known is passed over: a later version may have more to say.
  static RememberedTrack? ofKept(String? text) {
    final [language, ...kinds] = (text ?? '').split(' ');
    return !_oneTag.hasMatch(language) || _primarySubtag(language) == null
        ? null
        : RememberedTrack(
            language: language,
            flags: {for (final kind in kinds) ?_keptKinds[kind]},
          );
  }

  /// The words for the kinds. They stand in people's histories and backups: none is
  /// ever changed.
  static const Map<String, TrackFlag> _keptKinds = {
    'commentary': TrackFlag.commentary,
    'forced': TrackFlag.forced,
    'hearing-impaired': TrackFlag.hearingImpaired,
  };

  /// A language's code, or its name where that is all there is.
  static final RegExp _oneWord = RegExp(
    r'^[\p{L}\p{M}\d]{2,35}$',
    unicode: true,
  );

  /// And with what may stand behind it, `zh-Hant`.
  static final RegExp _oneTag = RegExp(
    r'^[\p{L}\p{M}\d]{2,35}(?:-[a-zA-Z\d]{1,8})*$',
    unicode: true,
  );
}

/// Lowercased primary subtag, or null when the tag says nothing.
///
/// `und` is what sources emit for "unknown", so it matches nothing rather than
/// matching every other unknown track.
String? _primarySubtag(String? tag) {
  if (tag == null) return null;
  final primary = tag.trim().toLowerCase().split(RegExp('[-_]')).first;
  if (primary.isEmpty || primary == 'und') return null;
  // The same language may be tagged `tur` by one source and `tr` by the
  // next. Canonicalize recognized ISO codes before comparing them, while
  // preserving the old exact-tag behaviour for unknown languages.
  return languageCodeOf(primary) ?? primary;
}

/// What goes back on of one kind of track, the sound or the subtitles, each time
/// the player opens a source.
///
/// What the viewer picked by hand goes first, and "none" is a pick of the
/// subtitles too. It stands for as long as the player is open: on the copy of
/// the film it was picked on as that very track, and on every other one, and in
/// the next episodes, by its language and its kind. One that names no language
/// counts on its own copy alone, and the pick before it on all others.
///
/// What of it counts in the next episode is [kept] with the title too, and a player
/// that opens the title another day goes on from there ([goOnFrom]).
///
/// Where no pick says anything it is the language that the first source to name
/// one played ([cameOn]). A source that hasn't got that plays its own default,
/// and the one after it has the language again: a film doesn't change its
/// language because a server went away. The next episode begins with its own.
class TrackChoice {
  /// What the viewer picked by hand.
  TrackPick? picked;

  /// What came on by itself.
  TrackPick? _first;

  /// The viewer picked [track] on the copy of the film at [copy].
  void pick(TrackInfo track, {required String? copy}) {
    final own = RememberedTrack.of(withTrackLanguage(track))!;
    picked = TrackPick._(own, copy: copy, elsewhere: _elsewhere(own));
  }

  /// The viewer picked a file of their own, which every copy lists as [track]. In
  /// the next episode it counts for the language it came with. Its name can't say
  /// one there: it is the film's name as a rule, `The Spanish Princess`.
  void pickAdded(TrackInfo track) {
    picked = TrackPick._(
      RememberedTrack.of(withTrackLanguage(track)),
      elsewhere: _elsewhere(RememberedTrack.of(track)!),
      isAlong: true,
    );
  }

  RememberedTrack? _elsewhere(RememberedTrack own) =>
      own.elsewhere ?? picked?._elsewhere;

  /// The viewer picked none at all.
  void pickNone() => picked = const TrackPick._(null);

  /// What the viewer chose, as it is kept with the title: [RememberedTrack.kept],
  /// or [_none]. Empty where they chose nothing that says anything another day.
  String get kept => isNone ? _none : picked?._elsewhere?.kept ?? '';

  /// The viewer chose [kept] in this title before, in another player. Only of the
  /// subtitles there [canBeNone].
  void goOnFrom(String? kept, {required bool canBeNone}) {
    if (kept == _none && canBeNone) return pickNone();
    final left = RememberedTrack.ofKept(kept);
    if (left != null) picked = TrackPick._(left, elsewhere: left);
  }

  /// No subtitles. No language is called so.
  static const String _none = '-off';

  /// Whether none at all is what they picked last.
  bool get isNone => picked != null && picked!._track == null;

  /// [track] came on without the viewer, on the copy at [copy]. The file's
  /// default may be followed by the one the settings ask for, so the last one on
  /// the first copy counts.
  void cameOn(TrackInfo track, {required String copy}) {
    if (isNone || isPickedOn(copy)) return;
    if (_first != null && _first!._copy != copy) return;
    final own = RememberedTrack.of(withTrackLanguage(track))!;
    final left = own.elsewhere;
    if (left == null) return;
    // Nobody chose it for its kind.
    final elsewhere = RememberedTrack(language: left.language);
    _first = TrackPick._(own, copy: copy, elsewhere: elsewhere);
  }

  /// Whether what the viewer picked says which track it is on the copy at [copy].
  bool isPickedOn(String copy) => picked?._on(copy) != null;

  /// The track that goes back on, on the copy at [copy]: the one the viewer
  /// picked, or else the one that was on there. Null leaves it to the settings
  /// and to what the file has for its default.
  RememberedTrack? on(String copy) => isNone
      ? null
      : picked?._on(copy) ?? (_first?._copy == copy ? _first!._track : null);

  /// What came along to the copy at [copy] though nobody picked it: a language,
  /// and all that Settings ask for goes before it.
  RememberedTrack? alongTo(String copy) =>
      isNone || on(copy) != null ? null : _first?._elsewhere;

  /// The copy at [from] is at [to] now.
  void moved({required String from, required String to}) {
    picked = picked?._moved(from, to);
    _first = _first?._moved(from, to);
  }

  /// Another episode begins. What was picked by hand goes on by its language.
  void nextEpisode() {
    _first = null;
    if (isNone) return;
    final left = picked?._elsewhere;
    picked = left == null ? null : TrackPick._(left, elsewhere: left);
  }
}

/// A track in a [TrackChoice].
class TrackPick {
  const TrackPick._(
    this._track, {
    String? copy,
    RememberedTrack? elsewhere,
    bool isAlong = false,
  }) : _copy = copy,
       _elsewhere = elsewhere,
       _isAlong = isAlong;

  /// Null for none at all.
  final RememberedTrack? _track;

  /// Where it was on, by the source's URL.
  final String? _copy;

  /// What counts on other copies and in other episodes. Of the pick before it,
  /// where this one names no language.
  final RememberedTrack? _elsewhere;

  /// Whether every copy has it: a file of the viewer's own.
  final bool _isAlong;

  RememberedTrack? _on(String copy) =>
      _isAlong || _copy == copy ? _track : _elsewhere;

  TrackPick _moved(String from, String to) => _copy != from
      ? this
      : TrackPick._(_track, copy: to, elsewhere: _elsewhere, isAlong: _isAlong);
}

/// The track in [available] that best answers [remembered], or null when
/// nothing does.
///
/// It is one in the same language, where [remembered] names one, and never a
/// commentary for the film itself ([isCommentaryOrDescription]): a language
/// there are only commentaries in is gone from this copy, and nothing else that
/// shares a number stands in for it. Of several, each of these counts only as
/// far as it leaves any:
///
///  1. The same kind: a commentary for a commentary, full subtitles for full
///     ones ([isForced]), those for people who hear badly where they were.
///  2. The same region or script of the language, where [remembered] names one:
///     Brazil's Portuguese, traditional signs ([languageVariantIn]).
///  3. The same name, then the same id: the track itself on the same copy, where
///     both mean what they meant. On another copy there is neither
///     ([RememberedTrack.elsewhere]).
///  4. The one that is on, [activeId]: the engine was asked for the language, and
///     where it took none of the others it may have a reason.
///  5. The one its file marks as the default, then the first.
///
/// Without a language it is the same name, or else the same id: only ever asked
/// for on the copy that it was heard on, or for a file that goes along with the
/// film.
///
/// Deliberately no positional fallback. "Whatever is second in the list" is a
/// guess, and a wrong audio track is worse than the engine's own default -
/// which is what returning null leaves in place.
TrackInfo? matchRememberedTrack(
  List<TrackInfo> available,
  RememberedTrack? remembered, {
  String? activeId,
}) {
  if (remembered == null) return null;
  final RememberedTrack(:id, :flags) = remembered;
  final name = remembered.name?.trim() ?? '';
  bool isNamedSo(TrackInfo track) =>
      name.isNotEmpty && track.label.trim() == name;
  bool hasId(TrackInfo track) => track.ref.id == id;
  // A file beside the film may share its name with a track inside.
  bool isFileToo(TrackInfo track) =>
      !flags.contains(TrackFlag.external) ||
      track.flags.contains(TrackFlag.external);

  final wanted = _primarySubtag(remembered.language);
  if (wanted == null) {
    final named = available.where(isNamedSo).toList();
    return named.isEmpty
        ? available.where(hasId).firstOrNull
        : named.preferring(isFileToo).preferring(hasId).first;
  }

  final isTalk = _isCommentary(name, flags);
  final variant = languageVariantIn(remembered.language, wanted);
  return [
        for (final track in available)
          if (_primarySubtag(track.language) == wanted &&
              (isTalk || !isCommentaryOrDescription(track)))
            track,
      ]
      .preferring((track) => isCommentaryOrDescription(track) == isTalk)
      .preferring((track) => isForced(track) == _isForced(name, flags))
      .preferring(
        (track) =>
            _isForHardOfHearing(track.label, track.flags) ==
            _isForHardOfHearing(name, flags),
      )
      .preferring(
        (track) =>
            variant != null &&
            languageVariantIn(track.language, wanted) == variant,
      )
      .preferring(isFileToo)
      .preferring(isNamedSo)
      .preferring(hasId)
      .preferring((track) => track.ref.id == activeId)
      .preferring((track) => track.flags.contains(TrackFlag.isDefault))
      .firstOrNull;
}

extension on List<TrackInfo> {
  /// Those that [test] holds for, or all where it holds for none.
  List<TrackInfo> preferring(bool Function(TrackInfo) test) {
    final preferred = where(test).toList();
    return preferred.isEmpty ? this : preferred;
  }
}

/// [track] with the language it is in written into its [TrackInfo.language]:
/// the track's own tag, or else what its name says
/// ([languageCodeOfTrackName]), with the region or the script where one of them
/// names it: `pt-BR`. A track neither of them places is left as it was.
///
/// Written into the track rather than carried beside it so that everything
/// downstream - [RememberedTrack.of], [matchRememberedTrack],
/// [findPreferredAudioTrack] - reads one field.
TrackInfo withTrackLanguage(TrackInfo track) {
  final language =
      languageCodeOf(track.language) ?? languageCodeOfTrackName(track.label);
  return language == null
      ? track
      : _withLanguage(
          track,
          withLanguageVariant(language, tag: track.language, name: track.label),
        );
}

TrackInfo _withLanguage(TrackInfo track, String language) => TrackInfo(
  ref: track.ref,
  label: track.label,
  language: language,
  codec: track.codec,
  width: track.width,
  height: track.height,
  frameRate: track.frameRate,
  bitrate: track.bitrate,
  channels: track.channels,
  hdr: track.hdr,
  flags: track.flags,
  selected: track.selected,
);

/// The engine's [tracks] without the row that turns them off, where it has one,
/// each [withTrackLanguage].
List<TrackInfo> withTrackLanguages(List<TrackInfo> tracks) => [
  for (final track in tracks)
    if (!track.ref.isOff) withTrackLanguage(track),
];

/// A commentary or an audio description: in the language, but not the film.
///
/// Whole words only, in the languages releases label them in - `AD` is one
/// in `English (AD)`, and none in `Headphone`.
final RegExp _notTheFilm = RegExp(
  r'(?<![\p{L}\p{M}])(?:commentar(?:y|ies)|kommentare?|comentarios?|'
  r'commentaires?|comment[oi]|descriptions?|descriptive|described|ad|'
  r'audiodeskription|audiodescripci[oó]n|audiodescri[cç][aã]o|'
  r'audiodescription|hörfilm)(?![\p{L}\p{M}])',
  caseSensitive: false,
  unicode: true,
);

/// Whether [track] is a commentary or an audio description - over the film,
/// in its language, but not the film - by what the engine or its name says.
bool isCommentaryOrDescription(TrackInfo track) =>
    _isCommentary(track.label, track.flags);

bool _isCommentary(String name, Set<TrackFlag> flags) =>
    flags.contains(TrackFlag.commentary) || _notTheFilm.hasMatch(name);

/// Whether [track] carries only the lines in another language than the film's,
/// by what the engine or its name says.
bool isForced(TrackInfo track) => _isForced(track.label, track.flags);

bool _isForced(String name, Set<TrackFlag> flags) =>
    flags.contains(TrackFlag.forced) || name.toLowerCase().contains('forced');

/// Made for people who hear badly: who speaks and what else there is to hear is
/// in the lines.
final RegExp _hardOfHearing = RegExp(
  r'(?<![\p{L}\p{M}])(?:sdh|cc|hoh|hearing[ -]impaired|hard of hearing)(?![\p{L}\p{M}])',
  caseSensitive: false,
  unicode: true,
);

bool _isForHardOfHearing(String name, Set<TrackFlag> flags) =>
    flags.contains(TrackFlag.hearingImpaired) || _hardOfHearing.hasMatch(name);

/// The track in [tracks] in the [preferred] language, or null when there is
/// none - the engine's default then stands, which is better than a guess.
///
/// [tracks] are read by [withTrackLanguages]; a track passed as the engine
/// sent it is read by its own tag and its name.
///
/// The track [activeId] names is the answer whenever it is in the language: a
/// source that already plays Hindi DD 5.1 is not switched to its Hindi 2.0
/// for being listed first. Otherwise the first in the language that is the
/// film itself rather than a commentary or an audio description over it
/// ([isCommentaryOrDescription]). A language the media has only those in
/// counts as missing - a Japanese film with an English commentary goes on in
/// Japanese - unless one of them is already the one playing. The row that
/// turns the sound off never is.
TrackInfo? findPreferredAudioTrack(
  List<TrackInfo> tracks,
  String preferred, {
  String? activeId,
}) {
  final wanted = languageCodeOf(preferred);
  if (wanted == null) return null;
  final matches = <TrackInfo>[
    for (final track in tracks)
      if (!track.ref.isOff &&
          languageCodeOf(withTrackLanguage(track).language) == wanted)
        track,
  ];
  return matches.where((track) => track.ref.id == activeId).firstOrNull ??
      matches.where((track) => !isCommentaryOrDescription(track)).firstOrNull;
}
