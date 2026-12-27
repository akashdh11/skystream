/// Which audio and which subtitle play: what the settings ask for, what the
/// viewer picks, and what goes back on after a reopen.
library;

import 'dart:async';

import 'package:clock/clock.dart' show clock;
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../../settings/settings.dart'
    show SubtitleDefault, playerSettingsProvider;
import '../domain/playback_value.dart';
import '../domain/side_car_subtitles.dart';
import '../domain/stream_resolver.dart' show ProviderReader;
import '../domain/subtitle_cues.dart' show SubtitleParts, webVttOf;
import '../domain/track_language.dart';
import '../domain/track_memory.dart';
import 'playback_notifier.dart';
import 'player_notice.dart';
import 'player_track_actions.dart' show FileAdded;
import 'side_car_fetch.dart';
import 'subtitle_folder.dart';
import 'subtitle_languages_provider.dart' show subtitleLanguagesProvider;

/// The open that is going on, as far as the tracks' rules have to know it.
abstract interface class PlayingAttempt {
  /// Counts up with each open. What was asked for under an earlier one isn't
  /// this one's any more.
  int get generation;

  /// Whether the engine has this open's media. Until then its reports are
  /// about the media on its way out.
  bool get handedToEngine;

  /// Whether this open has shown a picture.
  bool get sawFrames;

  /// The source this open is for, by its URL; null before there is one.
  String? get attemptStreamUrl;
}

/// The rules that choose tracks, and what they remember of the ones that were
/// on.
///
/// The owner says what happens: an open is prepared ([arm]), its media is the
/// engine's ([engineHas]), the engine reports ([onReport]), the viewer picks.
/// An answer of the engine that comes for an earlier open is dropped.
///
/// What the viewer [chose] in this title before goes on as what they picked an
/// episode ago does: before the settings, where a source has it. Each choice they
/// make here is told ([onChosen]), and none that these rules or the engine made.
final class TrackPolicy {
  TrackPolicy({
    required PlaybackNotifier playback,
    required PlayingAttempt attempt,
    required ProviderReader read,
    ValueChanged<PlayerNotice>? say,
    ChosenTracks? chose,
    ValueChanged<ChosenTracks>? onChosen,
  }) : _playback = playback,
       _attempt = attempt,
       _read = read,
       _say = say,
       _onChosen = onChosen {
    _sound.goOnFrom(chose?.audio, canBeNone: false);
    _text.goOnFrom(chose?.subtitle, canBeNone: true);
    sideCars.addListener(_onSideCars);
  }

  final PlaybackNotifier _playback;
  final PlayingAttempt _attempt;
  final ProviderReader _read;

  /// Tells the viewer that what they picked didn't come on.
  final ValueChanged<PlayerNotice>? _say;

  /// Hears what the viewer has chosen by now, to keep it with the title: of the
  /// sound or of the subtitles alone, whichever it is about.
  final ValueChanged<ChosenTracks>? _onChosen;

  void _soundIsChosen() =>
      _onChosen?.call((audio: _sound.kept, subtitle: null));
  void _textIsChosen() => _onChosen?.call((audio: null, subtitle: _text.kept));

  PlayerEngine get _engine => _playback.engine;
  bool _disposed = false;

  /// What the viewer picked of the tracks of this media, by its kind, whether the
  /// engine has said that it is on ([_noticeLost]), and what they had picked
  /// before it.
  final Map<TrackType, ({TrackRef ref, bool wasOn, TrackPick? before})>
  _watched = {};

  /// The subtitle files of what is playing - the source's and any the viewer
  /// added - which SkyStream draws itself. See [SideCarSubtitles].
  late final SideCarSubtitles sideCars = SideCarSubtitles(
    fetch: (url, headers) => _read(sideCarFetchProvider)(url, headers),
    onUnreadable: _handSideCarToEngine,
    // The session keeps it in step with the setting, which reads the files
    // already fetched again when it changes.
    encoding:
        _read(playerSettingsProvider).asData?.value.subtitleEncoding ?? '',
  );

  /// The subtitle playlists that have been joined, by their own address: the
  /// files the engine got for them. No engine joins the parts of one, so the
  /// app does, and draws the lines itself for as long as that takes. A file is
  /// the engine's until its next open, and each open of a source that names the
  /// playlist takes it along ([joinedFor]).
  final Map<Uri, ExternalSubtitle> _joined = {};

  /// Whether the engine has a file in the viewer's language from the source
  /// itself. It may list it after the first picture, so until then Auto takes no
  /// playlist in its place.
  bool _leftToEngine = false;

  /// The open whose files are listed. Until the next one's are, those of the film
  /// before still are.
  int? _listedFor;

  /// What the engine has of each playlist.
  final Expando<_HandOver> _handOvers = Expando();

  late final SubtitleFolder _folder = _read(subtitleFolderProvider)();
  bool _hasWritten = false;

  /// Whether [SubtitleDefault.off] still applies to the media this attempt
  /// opened. The whole rule is at [_applySubtitleDefault]. Always false under
  /// [SubtitleDefault.auto].
  bool _subtitlesOffPending = false;

  /// The subtitle id the Off rule last asked the engine to drop. A run of
  /// ticks still naming it is the same fact restated, not a second one to act
  /// on - without this the rule would re-send `disableSubtitle` four times a
  /// second at an engine that is ignoring it.
  String? _subtitleOffAsked;

  /// What goes back on at each open, of the sound and of the subtitles.
  final TrackChoice _sound = TrackChoice();
  final TrackChoice _text = TrackChoice();

  /// The source this attempt opens, by its URL: which copy of the film the picks
  /// are looked for on.
  String _copy = '';

  /// The source of the media the engine was last handed, by its URL - what is
  /// playing, through the setup of the next attempt as well.
  String? _engineStreamUrl;

  /// Whether [_audioToRestore] is the viewer's own pick, and goes back on
  /// ahead of the audio language setting: the pick names its language, or
  /// this media is the very copy it was picked on. Elsewhere a pick that
  /// names none cannot be told - `Track 2` is any track at all on another
  /// copy - so it counts for nothing there. Per attempt.
  bool _viewerAudioOutranks = false;

  /// What the media this attempt opened is put back on once it lists its
  /// audio: the viewer's own pick, or failing one what the film began with.
  /// Taken per attempt, and spent by the first look.
  RememberedTrack? _audioToRestore;

  /// The audio track these rules put on - or found on and kept - for the
  /// media this attempt opened ([_switchAudio]). Any other track playing is the
  /// engine's own choice. Cleared per attempt.
  String? _audioPutOn;

  /// The audio language setting, while it still owes the media this attempt
  /// opened its look ([_pickPreferredAudio]). Armed per attempt, and spent
  /// once the media is on its track in the language or on the viewer's own
  /// pick - or the viewer picks one on it.
  String? _preferredAudioToPick;

  /// The track list revision the last look for [_preferredAudioToPick] read:
  /// the next look waits for the list to change, not for the next tick.
  int? _preferredAudioCheckedRevision;

  /// Set while a look for [_preferredAudioToPick] is in flight.
  bool _pickingPreferredAudio = false;

  /// The subtitle that is owed to the viewer after a reopen, from [arm] on: the
  /// new media may not list it yet - a reopened MKV lists its audio first. It is
  /// looked for again on each change to the list ([_maybeRestoreSubtitle]) until
  /// it is on, or until the viewer chooses for themselves.
  RememberedTrack? _subtitleToRestore;

  /// The language of the subtitles that the source before showed, though nobody
  /// picked them: the last one Auto looks for. Taken per attempt.
  String? _subtitleAlong;

  /// The track list revision the last look for [_subtitleToRestore] read.
  int? _subtitleRestoreRevision;

  /// The attempt a look for [_subtitleToRestore] is in flight for.
  int? _restoringSubtitle;

  /// The tracks of this media that were last seen on, so a change can be spotted
  /// without going through the engine's track list on every tick.
  String? _seenAudioTrackId;
  String? _seenSubtitleTrackId;

  /// Set by [arm], cleared once the picks have been put back.
  bool _restorePending = false;

  /// Whether Auto still owes this media its look for a subtitle in the
  /// viewer's language among the tracks inside the video - see
  /// [_pickPreferredSubtitle]. Armed per attempt, spent once the video has
  /// published its tracks.
  bool _autoPickPending = false;

  /// Whether the viewer has opened the panel on this media, which is where
  /// every subtitle choice is made. Auto never overrides one.
  bool _viewerChoseSubtitle = false;

  /// What Auto last looked at: the track list's revision, whether the media had
  /// begun to play, and whether the engine had chosen by then. A change to any
  /// of them brings another look - see [_pickPreferredSubtitle].
  (int, bool, bool)? _autoPickLook;

  /// Since the first picture of this media.
  Stopwatch? _sincePicture;

  /// So long after the first picture an engine has a subtitle on that it wants
  /// on, one that it has to fetch first included.
  static const Duration _engineChooses = Duration(seconds: 3);

  /// Set while one of Auto's looks is in flight, so a revision that moves
  /// meanwhile does not start a second.
  bool _autoPicking = false;

  /// Whether the media that is about to open starts without a subtitle.
  bool get subtitlesStartOff => _subtitlesOffPending;

  /// An open of the source at [streamUrl] begins, and with it everything the
  /// settings ask for.
  ///
  /// An open is what "a video" means to an engine: an episode advance, a
  /// failover, a recovery and a live reconnect all hand it media that will
  /// select a subtitle for itself, and one that does so behind a viewer who
  /// asked for none is the bug the Off setting exists to fix. See
  /// [_applySubtitleDefault] for what that costs and why it is the right trade.
  ///
  /// The settings are read here rather than watched: a change made while a
  /// player is open reaches the NEXT media, never the one already on screen.
  void arm(String streamUrl) {
    _copy = streamUrl;
    final settings = _read(playerSettingsProvider).asData?.value;
    _subtitlesOffPending =
        _text.isNone || settings?.subtitleDefault == SubtitleDefault.off;
    _subtitleOffAsked = null;
    _watched.clear();
    _seenAudioTrackId = null;
    _seenSubtitleTrackId = null;
    // Auto waits for what is put back, and picks where this media hasn't got it
    // ([_maybePickPreferredSubtitle]).
    _autoPickPending = !_subtitlesOffPending;
    _autoPickLook = null;
    _sincePicture = null;
    _viewerChoseSubtitle = false;
    // A file of the viewer's that the app draws is on all the while.
    _subtitleToRestore = sideCars.active?.origin == SideCarOrigin.viewer
        ? null
        : _text.on(streamUrl);
    _subtitleAlong = languageCodeOf(_text.alongTo(streamUrl)?.language);
    _subtitleRestoreRevision = null;
    // The audio language setting speaks for every media that opens, a reopen
    // included - see [_pickPreferredAudio]. A track the viewer picked on this
    // content outranks it wherever that track goes back on, and the setting is
    // the fallback where it does not.
    final audioLanguage = settings?.preferredAudioLanguage ?? '';
    _preferredAudioToPick = audioLanguage.isNotEmpty ? audioLanguage : null;
    _preferredAudioCheckedRevision = null;
    _pickingPreferredAudio = false;
    _audioPutOn = null;
    // Whatever the viewer was listening to and reading goes back on once the
    // new media has published its tracks. A reopen restores the position; it
    // has no business also changing the language. Under the setting the audio
    // half is its look's to do: the viewer's own pick first where it can be
    // told on this media, and otherwise this goes back only where the media
    // lacks the language.
    _audioToRestore = _sound.on(streamUrl) ?? _sound.alongTo(streamUrl);
    _viewerAudioOutranks = _sound.isPickedOn(streamUrl);
    _restorePending =
        (_preferredAudioToPick == null && _audioToRestore != null) ||
        _subtitleToRestore != null;
  }

  /// The engine has the media of the source at [streamUrl] now.
  void engineHas(String streamUrl) => _engineStreamUrl = streamUrl;

  /// The source at [from] is at [to] now: its link was asked for again. It is
  /// the same copy, so a pick that names no language still means a track there.
  void sourceMoved({required String from, required String to}) {
    _sound.moved(from: from, to: to);
    _text.moved(from: from, to: to);
    if (_engineStreamUrl == from) _engineStreamUrl = to;
    if (_filesOf == from) _filesOf = to;
  }

  /// The languages that Auto looks for a subtitle in, the best one first: the
  /// one the viewer has set, or the app's own and then English. Last comes what
  /// they have been reading for want of those.
  List<String> get subtitleLanguages =>
      <String>{..._read(subtitleLanguagesProvider), ?_subtitleAlong}.toList();

  /// The codes of the languages the engine is asked for a subtitle in, best
  /// first: that of the one that goes back on, then [subtitleLanguages]. It has
  /// it on as the film begins then, wherever the source says which it is.
  List<String> get subtitleLanguagesAsked => <String>{
    ...everyTagOf(_subtitleToRestore?.language),
    for (final language in subtitleLanguages) ...everyCodeOf(language),
  }.toList();

  /// The source whose files are listed, by its URL.
  String? _filesOf;

  /// The subtitle files the source came with. One of them goes on, playing
  /// [from] there: the one the viewer was reading before a reopen, or under
  /// Auto the one in the first of their languages ([subtitleLanguages]). One in
  /// a later language waits: the video itself may have the first.
  ///
  /// [enginesOwn] are the languages of the files that the engine has from the
  /// source itself. Auto leaves a language among them to the engine's list.
  void listSourceFiles(
    List<SideCarSource> files, {
    required Duration from,
    List<String?> enginesOwn = const [],
  }) {
    final previous = sideCars.active;
    _listedFor = _attempt.generation;
    final listed = sideCars.replaceSourceTracks(files);
    final inFiles = [for (final track in listed) track.languageCode];
    final languages = subtitleLanguages;
    // Who has the best of them: whichever of the two lists has it first.
    final best = languages.firstWhereOrNull(
      (language) =>
          preferredSubtitleIndex(enginesOwn, language) != null ||
          preferredSubtitleIndex(inFiles, language) != null,
    );
    _leftToEngine = preferredSubtitleIndex(enginesOwn, best) != null;
    // The file the viewer was reading before a recovery goes back on, the way
    // [_restoreTracks] puts back a track inside the video, and on another copy
    // the one in its language, where that is what they had picked. Having been
    // reading it overrules the Off default for this media already.
    final isSameCopy = _filesOf == _copy;
    final wanted = languageCodeOf(_subtitleToRestore?.language);
    final carried =
        previous?.origin == SideCarOrigin.source &&
            (isSameCopy || wanted != null && wanted == previous!.languageCode)
        ? matchSideCar(listed, previous!, isSameCopy: isSameCopy)
        : null;
    _filesOf = _copy;
    if (carried != null) {
      _subtitlesOffPending = false;
      _autoPickPending = false;
      _subtitleToRestore = null;
      unawaited(sideCars.select(carried, from: from));
    } else if (_autoPickPending &&
        _subtitleToRestore == null &&
        sideCars.active == null) {
      // Auto: the source's file in the viewer's language, straight away. When
      // it ships none, the tracks inside the video are looked at once they
      // are known - see [_pickPreferredSubtitle].
      final preferred = _leftToEngine || best != languages.firstOrNull
          ? null
          : preferredSubtitleIndex(inFiles, best);
      if (preferred != null) {
        unawaited(_putOnForAuto(listed[preferred], from: from));
      }
    }
  }

  /// Auto's answer is [file]. One that can't be read was none: Auto looks on
  /// without it, unless the viewer has said what they want by then.
  Future<void> _putOnForAuto(
    SideCarTrack file, {
    required Duration from,
  }) async {
    final generation = _attempt.generation;
    _autoPickPending = false;
    if (await sideCars.select(file, from: from)) return;
    if (_disposed ||
        generation != _attempt.generation ||
        _viewerChoseSubtitle ||
        sideCars.active != null ||
        // The engine has it now, which may read it.
        !sideCars.tracks.contains(file)) {
      return;
    }
    _autoPickPending = true;
    _autoPickLook = null;
    _maybePickPreferredSubtitle(_playback.value);
  }

  /// The viewer's subtitle files that the engine draws. An open drops them, so
  /// they go along with each one of this title.
  List<ExternalSubtitle> get addedFiles => List.unmodifiable(_addedFiles);
  final List<ExternalSubtitle> _addedFiles = [];

  /// The file made of the subtitle playlist at [playlist], once there is one.
  ExternalSubtitle? joinedFor(Uri playlist) => _joined[playlist];

  /// Counts the titles, for what is still on its way to the engine when the
  /// next one begins.
  int _title = 0;

  /// The names the engine gave [_addedFiles] when it got them. It may leave some
  /// of a name out, and it may count, `English 2`.
  final Map<Uri, String> _addedAs = {};

  /// Which of the engine's tracks each of [_addedFiles] is. Every engine lists the
  /// files in the order it got them, the viewer's after the source's: two may
  /// have one name.
  Map<TrackRef, ExternalSubtitle> get _addedTracks {
    final files = [
      for (final track in _engine.tracks)
        if (track.ref.type == TrackType.text &&
            track.flags.contains(TrackFlag.external))
          track,
    ];
    final before = files.length - _addedFiles.length;
    return {
      for (final (index, added) in _addedFiles.indexed)
        if (before + index case final place when place >= 0)
          // One that couldn't be had may be missing.
          if (files[place] case TrackInfo(:final ref, :final label)
              when label == _addedAs[added.uri] ||
                  label.startsWith(added.label ?? ''))
            ref: added,
    };
  }

  /// The engine is asked to take a file of the viewer's. What comes back is told
  /// of the file once the engine has it, and keeps it for this title alone.
  /// Unless they have picked another one meanwhile, it is their pick then, on
  /// every copy of the film.
  FileAdded addingFile() {
    // It takes the place of the one that was picked, before the engine answers.
    _watched.remove(TrackType.text);
    final title = _title;
    return (file, {required track, required isPicked}) {
      if (title != _title) return;
      if (_addedFiles.every((added) => added.uri != file.uri)) {
        _addedFiles.add(file);
      }
      if (track != null) _addedAs[file.uri] = track.label;
      if (isPicked) _pickAdded(file);
    };
  }

  void _pickAdded(ExternalSubtitle file) {
    _text.pickAdded(
      TrackInfo(
        ref: TrackRef(TrackType.text, '${file.uri}'),
        label: file.label ?? '',
        language: file.language,
        flags: const {TrackFlag.external},
      ),
    );
    _textIsChosen();
  }

  /// The engine said [value]. A subtitle the media selected for itself is as
  /// much on during a stall, an error or the end of the file, so this hears
  /// every report, whatever else is going on.
  void onReport(PlaybackValue value) {
    _applySubtitleDefault(value);
    _noticeLost(value);
    _rememberTracks(value);
    _maybeRestoreSubtitle(value);
    _maybePickPreferredSubtitle(value);
    if (_attempt.sawFrames) sideCars.moveTo(value.position);
    _handJoined();
  }

  /// Says so where the engine has taken off again what the viewer had put on:
  /// a subtitle file that can't be had, which it finds out seconds later, or a
  /// sound that the device can't decode. It goes back to what was on before,
  /// and the viewer would look for the reason with themselves.
  void _noticeLost(PlaybackValue value) {
    for (final MapEntry(key: type, value: pick) in _watched.entries.toList()) {
      final on = switch (type) {
        TrackType.audio => value.activeAudioId,
        _ => value.activeTextId,
      };
      if (on == pick.ref.id) {
        _watched[type] = (ref: pick.ref, wasOn: true, before: pick.before);
        continue;
      }
      // Not yet on, or the list is being made anew: nothing is lost by that.
      final listed = _engine.tracks.any((track) => track.ref == pick.ref);
      if (!pick.wasOn || !listed) continue;
      // The next open would try it again, and stop the film for a sound.
      if (type == TrackType.audio) {
        if (on == null) continue;
        _sound.picked = pick.before;
        _soundIsChosen();
        _say?.call(const AudioNotPlayableNotice());
      } else {
        _text.picked = pick.before;
        _textIsChosen();
        subtitleLost();
      }
      _watched.remove(type);
    }
  }

  /// The viewer has picked a subtitle that can't be had.
  void subtitleLost() {
    if (!_disposed) _say?.call(const SubtitlesNotLoadedNotice());
  }

  /// A picture is up, so the video's tracks are as known as they will get: the
  /// report that brought it may be the last one for a while if nothing else
  /// changes.
  void onFirstFrame() {
    _rememberTracks(_playback.value);
    _restoreFromPlaylists();
    _maybePickPreferredSubtitle(_playback.value);
  }

  /// The viewer opened the panel. Every route they have to a subtitle track is
  /// in there, so this is where "the media chose it" stops being the only
  /// explanation, and the subtitle default stands down for this media. See
  /// [_applySubtitleDefault].
  void panelOpened() {
    _subtitlesOffPending = false;
    // The same goes for Auto's pick: whatever the viewer does from here is
    // theirs. Not for the audio language setting: audio is only ever chosen
    // from a row, so it stands down when the viewer picks one
    // ([audioPicked]), and a panel opened for anything else leaves it be. Nor
    // for what is owed after a reopen: that is the viewer's own.
    _viewerChoseSubtitle = true;
    _autoPickPending = false;
  }

  /// The viewer chose a subtitle, or none: no rule may undo it on this media,
  /// and none is owed any more.
  void _subtitleChosen() {
    panelOpened();
    _watched.remove(TrackType.text);
    _subtitleToRestore = null;
  }

  /// Another episode begins. The languages the viewer picked by hand go on, and
  /// so do no subtitles at all; what else was on was the last one's default. The
  /// subtitle files were the last one's too, the source's and the viewer's.
  void nextEpisode() {
    _watched.clear();
    _sound.nextEpisode();
    _text.nextEpisode();
    _subtitleToRestore = null;
    _subtitleAlong = null;
    _viewerAudioOutranks = false;
    _audioToRestore = null;
    _preferredAudioToPick = null;
    _seenAudioTrackId = null;
    _seenSubtitleTrackId = null;
    _restorePending = false;
    _title += 1;
    _addedFiles.clear();
    _addedAs.clear();
    _joined.clear();
    sideCars.clear();
  }

  /// The player closes. The engine isn't asked for anything any more.
  void dispose() {
    _disposed = true;
    sideCars
      ..removeListener(_onSideCars)
      ..dispose();
    if (_hasWritten) unawaited(_folder.delete());
  }

  /// Keeps the media this attempt opened from starting with a subtitle on,
  /// while the Subtitles setting says [SubtitleDefault.off].
  ///
  /// A standing rule on the tick rather than a single call in the open chain:
  /// an engine may choose an embedded track for itself as the media opens, or
  /// later, and says so only with a report that names it.
  ///
  /// The rule stands down for this media the moment the viewer opens the side
  /// panel ([panelOpened]), and that bound is the whole design. The Subtitles
  /// tab, the device file picker and the online search all live inside the
  /// panel and the panel has exactly one entry point, so until it has been
  /// opened the viewer has no way to select a subtitle at all: anything
  /// selected in that window is the media selecting for itself, and turning it
  /// off cannot be overruling anybody. From the moment it opens, nothing here
  /// touches the subtitle track again, so a pick stands.
  ///
  /// Each open arms it again, for the next episode too. What the viewer has
  /// picked by hand goes back on all the same, and ends it for that media
  /// ([_restoreTracks]).
  ///
  /// The same rule keeps the engine's own subtitle off while SkyStream draws a
  /// side-car: two subtitles on screen at once is never what anyone chose,
  /// and the media can put an embedded track on at any time - when its
  /// streams appear, after a seek, at an HLS discontinuity. Picking a track
  /// inside the video from the panel takes the side-car off first, so this
  /// never undoes that pick.
  void _applySubtitleDefault(PlaybackValue value) {
    if (!_subtitlesOffPending && sideCars.active == null) return;
    // What goes on now is the file on screen, from the engine.
    if (_handOverOf(sideCars.active)?.isUnderWay ?? false) return;
    final active = value.activeTextId;
    if (active == null) {
      // Nothing is selected, so the last request landed. Forget which id it
      // was: the latch exists only to stop one request per tick while it is in
      // flight, and holding a spent id means the same track being selected
      // again - an es-out reset, an HLS discontinuity, a seek - reads as a
      // request already made and is never turned off. That left subtitles on
      // under Off, permanently, with the rule silently retired.
      _subtitleOffAsked = null;
      return;
    }
    if (active == _subtitleOffAsked) return;
    _subtitleOffAsked = active;
    unawaited(_disableSubtitles());
  }

  /// Watches which tracks are on, and puts them back after a reopen.
  ///
  /// Two jobs, one tick, because both hang off the same two ids.
  ///
  /// REMEMBERING looks an id up only when it changes - a few times a session
  /// rather than four times a second. The language a film began with is
  /// remembered, not only what the viewer chose ([TrackChoice.cameOn]): after a
  /// failover it goes on in that, whoever picked it.
  ///
  /// RESTORING waits for the new media to publish tracks: the list arrives some
  /// ticks after the open completes, and a pick before that is refused. A
  /// non-null active id is the proof that it is there. The audio language
  /// setting's look waits on the same proof ([_maybePickPreferredAudio]).
  ///
  /// Neither job starts until the engine has been handed this attempt's media
  /// ([PlayingAttempt.handedToEngine]). Before then every tick describes the
  /// media on its way out - an episode advance plays the last one on through
  /// the whole of the next one's resolve - and what it says is not this
  /// media's to remember, restore or pick for.
  void _rememberTracks(PlaybackValue value) {
    if (!_attempt.handedToEngine) return;
    final audioId = value.activeAudioId;
    final subtitleId = value.activeTextId;

    if (_restorePending) {
      // Nothing to match against yet. An engine may list what has no sound, and
      // then nothing is on once the picture is up.
      final listed = _attempt.sawFrames && _engine.tracks.isNotEmpty;
      if (audioId == null && subtitleId == null && !listed) return;
      _restorePending = false;
      unawaited(_restoreTracks());
      return;
    }

    _maybePickPreferredAudio(value);
    if (audioId != _seenAudioTrackId) {
      if (_listed(TrackType.audio, audioId) case final track?) {
        _seenAudioTrackId = audioId;
        _sound.cameOn(track, copy: _copy);
      }
    }
    // What the media put on goes off again by the Off rule, or for a file.
    if (_subtitlesOffPending) return;
    if (sideCars.active case final file?) {
      _seenSubtitleTrackId = null;
      _text.cameOn(_trackOf(file), copy: _copy);
    } else if (subtitleId != _seenSubtitleTrackId) {
      if (_listed(TrackType.text, subtitleId) case final track?) {
        _seenSubtitleTrackId = subtitleId;
        // Who gets only the lines in another language isn't reading that one.
        if (!isForced(track)) _text.cameOn(track, copy: _copy);
      }
    }
  }

  TrackInfo? _listed(TrackType type, String? id) => _engine.tracks
      .firstWhereOrNull((track) => track.ref == TrackRef(type, id ?? ''));

  /// The audio languages the engine is asked for with the media this attempt
  /// opens, best first: none while there is nothing to put back and the audio
  /// language setting is on Auto.
  ///
  /// With them the engine selects the language's track itself as it opens,
  /// wherever the source declares which track is in it, so nothing is switched
  /// and nothing goes silent. They are, in the order the look puts them on, the
  /// language of the viewer's own pick where that goes back on
  /// ([_viewerAudioOutranks]), the setting's, and the one the film began with -
  /// each by every code a source may file it under ([everyTagOf]). Not on the
  /// very copy it began on: that begins with it by itself, and a code may stand
  /// for several of its tracks, `es` for `es-419` too.
  /// [_pickPreferredAudio] and [_restoreTracks] still look once the tracks are
  /// listed, for the tracks whose language only their name tells.
  List<String> get audioLanguages {
    final back = _audioToRestore?.id == null || _viewerAudioOutranks
        ? everyTagOf(_audioToRestore?.language)
        : const <String>[];
    return <String>{
      if (_viewerAudioOutranks) ...back,
      ...everyCodeOf(_preferredAudioToPick),
      ...back,
    }.toList();
  }

  /// Starts [_pickPreferredAudio] once the media has published its audio, and
  /// again on each change to the list until the setting has its answer.
  void _maybePickPreferredAudio(PlaybackValue value) {
    final preferred = _preferredAudioToPick;
    if (preferred == null ||
        value.activeAudioId == null ||
        _pickingPreferredAudio ||
        _preferredAudioCheckedRevision == value.trackRevision) {
      return;
    }
    _preferredAudioCheckedRevision = value.trackRevision;
    _pickingPreferredAudio = true;
    final generation = _attempt.generation;
    unawaited(
      _pickPreferredAudio(preferred).whenComplete(() {
        // A newer attempt has a latch of its own.
        if (generation == _attempt.generation) _pickingPreferredAudio = false;
      }),
    );
  }

  /// The audio language setting's look at the media this attempt opened.
  ///
  /// A track the viewer picked on this content goes back on first, where it
  /// can be told on this media ([_viewerAudioOutranks]), and that spends the
  /// setting. A pick this media does not have leaves the setting to decide,
  /// as though nobody had picked.
  ///
  /// The media's track in the language goes on - unless the one playing is in
  /// it already, which stays: a source playing Hindi DD 5.1 is not moved to
  /// its Hindi 2.0. That spends the setting for this media, and the pick is
  /// not the viewer's: the next reopen asks the setting again rather than
  /// putting this track back by number, which on another provider's copy is
  /// another language.
  ///
  /// Media with no track in the language - not listed yet, or not at all - is
  /// put back on what was playing before this reopen if it has that, and is
  /// otherwise left on its own default. The setting goes on watching the list
  /// meanwhile: the language can still arrive late, as a resumed MKV's tracks
  /// do.
  ///
  /// A commentary or an audio description the engine put on for itself is never
  /// left playing, though. Asked for a language ([audioLanguages]) it
  /// takes the first track the source declares in it, commentary or film, so
  /// one playing is no sign anybody chose it: the film's own track in the
  /// language goes on instead, and where the language has nothing else, the
  /// first track that is the film - the media's own default, as near as the
  /// list can tell.
  Future<void> _pickPreferredAudio(String preferred) async {
    final generation = _attempt.generation;
    bool superseded() =>
        _disposed ||
        generation != _attempt.generation ||
        _preferredAudioToPick != preferred;
    try {
      final tracks = await _tracksWithLanguages(TrackType.audio);
      if (superseded()) return;
      final active = _playback.value.activeAudioId;
      if (_viewerAudioOutranks) {
        final viewers = matchRememberedTrack(
          tracks,
          _audioToRestore,
          activeId: active,
        );
        if (viewers != null) {
          await _switchAudio(viewers.ref.id);
          if (superseded()) return;
          _preferredAudioToPick = null;
          _audioToRestore = null;
          return;
        }
        _viewerAudioOutranks = false;
      }
      final match = findPreferredAudioTrack(
        tracks,
        preferred,
        activeId: _isEnginesCommentary(active, tracks) ? null : active,
      );
      if (match != null) {
        await _switchAudio(match.ref.id);
        if (superseded()) return;
        // Spent once the engine has taken it: a refusal is looked at again
        // with the next change to the list.
        _preferredAudioToPick = null;
        _audioToRestore = null;
        return;
      }
      final carried = _audioToRestore;
      _audioToRestore = null;
      final back = _carriedOn(carried, tracks);
      if (back != null) await _switchAudio(back.ref.id);
    } on Object {
      // An engine that will not list or set keeps its own choice, which is
      // where the viewer would have been without the setting.
    }
  }

  /// Which of the sounds in [tracks] goes on for [carried]. Where none does and
  /// the engine has a commentary on, the first that is the film.
  TrackInfo? _carriedOn(RememberedTrack? carried, List<TrackInfo> tracks) {
    final active = _playback.value.activeAudioId;
    return matchRememberedTrack(tracks, carried, activeId: active) ??
        (_isEnginesCommentary(active, tracks)
            ? tracks.firstWhereOrNull(
                (track) => !isCommentaryOrDescription(track),
              )
            : null);
  }

  bool _isEnginesCommentary(String? active, List<TrackInfo> tracks) =>
      active != _audioPutOn &&
      tracks.any(
        (track) => track.ref.id == active && isCommentaryOrDescription(track),
      );

  /// Puts audio track [id] on, unless it is on already. Only selects, and
  /// nothing seeks. Throws the engine's refusal.
  Future<void> _switchAudio(String id) async {
    _audioPutOn = id;
    if (id == _playback.value.activeAudioId) return;
    await _engine.selectTrack(TrackRef(TrackType.audio, id));
  }

  /// The engine's tracks of [type], each with the language it is in: a pick
  /// that is carried to another provider's copy follows its language there, not
  /// its name or its number, which on that copy can be another language's. See
  /// [withTrackLanguages].
  ///
  /// Never at once: it is asked for in the midst of the engine's report, and
  /// what comes of it is asked of the engine.
  Future<List<TrackInfo>> _tracksWithLanguages(TrackType type) async =>
      withTrackLanguages([
        for (final track in _engine.tracks)
          if (track.ref.type == type) track,
      ]);

  /// Whether the viewer has picked the sound of this media by hand.
  bool get soundIsPicked => _watched.containsKey(TrackType.audio);

  /// The viewer picked [track] from the Audio tab. Reported before the engine is
  /// asked for it.
  ///
  /// It stands for as long as the player is open: nothing still due to this
  /// media - the setting's look, a reopen's restore - may undo it, and each
  /// later open puts it back, or its language ([TrackChoice]). It outranks the
  /// setting wherever it goes back on, and the setting is what is left where it
  /// does not. Only a row the viewer picks is one, never opening the panel.
  ///
  /// A pick made while this attempt's media is still opening was made on the
  /// media on its way out - a panel left up over a failover lists that
  /// media's tracks until the new one has its own. Nothing has been heard of
  /// the new media yet, so the pick is carried to it as a reopen carries one,
  /// with the setting still its fallback, rather than leaving it with
  /// neither.
  void audioPicked(TrackInfo track) {
    if (_disposed) return;
    final before = _pickedBefore(_sound, TrackType.audio);
    _sound.pick(track, copy: _engineStreamUrl);
    _soundIsChosen();
    if (!_attempt.handedToEngine || !_isListed(track)) {
      _audioToRestore = _sound.on(_copy);
      _viewerAudioOutranks = _sound.isPickedOn(_copy);
      if (_preferredAudioToPick == null) _restorePending = true;
      return;
    }
    _preferredAudioToPick = null;
    _audioToRestore = null;
    _watch(track, before: before);
  }

  /// What the viewer had before the pick they make now. One that hasn't come on
  /// may yet be lost, and was never heard or read.
  TrackPick? _pickedBefore(TrackChoice choice, TrackType type) {
    final last = _watched[type];
    return last == null || last.wasOn ? choice.picked : last.before;
  }

  void _watch(TrackInfo track, {required TrackPick? before}) {
    _watched[track.ref.type] = (ref: track.ref, wasOn: false, before: before);
  }

  /// The viewer picked [track], a subtitle of the video, from the Subtitles
  /// tab. Reported before the engine is asked for it.
  ///
  /// One of the media before is looked for once this media lists its own. So is
  /// one picked before the engine has the next source, while it still lists the
  /// last one's.
  void subtitlePicked(TrackInfo track) {
    if (_disposed) return;
    final before = _pickedBefore(_text, TrackType.text);
    _subtitleChosen();
    if (_addedTracks[track.ref] case final file?) {
      _pickAdded(file);
    } else {
      _text.pick(track, copy: _engineStreamUrl);
      _textIsChosen();
    }
    if (!_attempt.handedToEngine || !_isListed(track)) {
      _subtitleToRestore = _text.on(_copy);
      _restorePending = true;
    } else {
      _watch(track, before: before);
    }
  }

  /// The viewer turned the subtitles off. Reported before the engine is asked.
  void subtitlesTurnedOff() {
    if (_disposed) return;
    _subtitleChosen();
    _text.pickNone();
    _textIsChosen();
    // One that is still opening may put its own on once it has the tracks. What
    // is on now goes off with the viewer's own request.
    _subtitlesOffPending = true;
    _subtitleOffAsked = _playback.value.activeTextId;
  }

  /// The viewer put on [file], which the app draws. Null for one that the engine
  /// has: [addingFile] hears of that.
  void subtitleFilePicked([SideCarTrack? file]) {
    if (_disposed) return;
    _subtitleChosen();
    if (file == null) return;
    if (file.origin == SideCarOrigin.viewer) {
      _text.pickAdded(
        TrackInfo(
          ref: TrackRef(TrackType.text, 'file:${file.id}'),
          label: file.label ?? '',
          language: file.language,
        ),
      );
      _textIsChosen();
      return;
    }
    _text.pick(_trackOf(file), copy: _engineStreamUrl);
    _textIsChosen();
    // One of the source before, from a panel that was left up: this one's files
    // are still to be listed.
    if (_listedFor != _attempt.generation) _subtitleToRestore = _text.on(_copy);
  }

  /// Whether what is open has [track]. A panel left up over a failover shows
  /// the last media's tracks until there are new ones, and an engine does
  /// nothing for one of those.
  bool _isListed(TrackInfo track) =>
      _engine.tracks.any((listed) => listed.ref == track.ref);

  /// Puts the remembered picks back on the media that has just opened.
  ///
  /// Each half is independent: a source that carries the right audio but not
  /// the right subtitle should still get the audio.
  Future<void> _restoreTracks() async {
    final generation = _attempt.generation;
    final subtitle = _subtitleToRestore;
    _restoringSubtitle = generation;
    bool superseded() =>
        _disposed ||
        generation != _attempt.generation ||
        _subtitleToRestore != subtitle;
    try {
      // Under the audio language setting the audio half is its look's.
      final audio = _preferredAudioToPick == null ? _audioToRestore : null;
      if (audio != null) {
        final match = _carriedOn(
          audio,
          await _tracksWithLanguages(TrackType.audio),
        );
        if (_disposed || generation != _attempt.generation) return;
        // Unless the viewer has picked meanwhile: theirs stands.
        if (_audioToRestore == audio) {
          _audioToRestore = null;
          if (match != null) await _switchAudio(match.ref.id);
        }
      }

      if (subtitle != null) {
        if (superseded()) return;
        final match = _subtitleFor(
          subtitle,
          await _tracksWithLanguages(TrackType.text),
        );
        if (superseded()) return;
        if (match != null) {
          // The viewer was reading subtitles, so the Off default has been
          // overruled for this media already; putting one back must not then
          // be undone by the standing rule.
          await _putSubtitleBack(match.ref);
        } else {
          // Most likely not listed yet: the audio being on is what brought
          // this look, and it can come before the subtitles are read. Looked
          // for again as the list fills in.
          _subtitleRestoreRevision = _playback.value.trackRevision;
          _restoreFromPlaylists();
        }
      }
    } on Object {
      // A refusal leaves the engine's own choice, which is where a viewer
      // would have been without any of this.
    } finally {
      _restored(generation);
    }
  }

  /// Which of [tracks] is [wanted].
  TrackInfo? _subtitleFor(RememberedTrack wanted, List<TrackInfo> tracks) {
    for (final MapEntry(key: ref, value: file) in _addedTracks.entries) {
      if ('${file.uri}' != wanted.id) continue;
      return tracks.firstWhereOrNull((track) => track.ref == ref);
    }
    return matchRememberedTrack(
      tracks,
      wanted,
      activeId: _playback.value.activeTextId,
    );
  }

  /// What was owed goes on. Nothing else is to be chosen for this media then.
  void _subtitleIsBack() {
    _subtitlesOffPending = false;
    _autoPickPending = false;
    _subtitleToRestore = null;
  }

  Future<void> _putSubtitleBack(TrackRef track) async {
    _subtitleIsBack();
    // Asked for at the open it may be on already, unless the Off rule has just
    // turned it off.
    final isOn = track.id == _playback.value.activeTextId;
    if (isOn && track.id != _subtitleOffAsked) return;
    await _engine.selectTrack(track);
  }

  void _restored(int generation) {
    if (_restoringSubtitle == generation) _restoringSubtitle = null;
  }

  /// Looks again for the subtitle [_restoreTracks] could not find, once for
  /// each change to the track list.
  void _maybeRestoreSubtitle(PlaybackValue value) {
    final wanted = _subtitleToRestore;
    final generation = _attempt.generation;
    if (wanted == null || _restorePending || !_attempt.handedToEngine) return;
    if (_restoringSubtitle == generation) return;
    if (value.trackRevision == _subtitleRestoreRevision) return;
    _subtitleRestoreRevision = value.trackRevision;
    _restoringSubtitle = generation;
    unawaited(
      _restoreSubtitle(wanted).whenComplete(() => _restored(generation)),
    );
  }

  /// Puts [wanted] on if the list now has it. Stands down for a newer media,
  /// for the viewer's own pick, and for a subtitle file on screen.
  Future<void> _restoreSubtitle(RememberedTrack wanted) async {
    final generation = _attempt.generation;
    bool superseded() =>
        _disposed ||
        generation != _attempt.generation ||
        _subtitleToRestore != wanted ||
        sideCars.active != null;
    try {
      final tracks = await _tracksWithLanguages(TrackType.text);
      if (superseded()) return;
      final match = _subtitleFor(wanted, tracks);
      if (match == null) return;
      // See [_restoreTracks].
      await _putSubtitleBack(match.ref);
    } on Object {
      // As in [_restoreTracks]: the engine's own choice stands.
    }
  }

  /// Puts [_subtitleToRestore] on from the source's subtitle playlists, once
  /// the film shows a picture and so has listed what is inside it.
  void _restoreFromPlaylists() {
    final wanted = _subtitleToRestore;
    if (wanted == null || !_attempt.sawFrames) return;
    if (sideCars.active != null) return;
    final files = {
      for (final file in sideCars.tracks)
        if (file.origin == SideCarOrigin.source) _trackOf(file): file,
    };
    final match = matchRememberedTrack([...files.keys], wanted);
    if (match == null) return;
    _subtitleIsBack();
    unawaited(sideCars.select(files[match], from: _playback.value.position));
  }

  static TrackInfo _trackOf(SideCarTrack file) => TrackInfo(
    ref: TrackRef(TrackType.text, 'file:${file.id}'),
    label: file.label ?? '',
    language: file.languageTag,
  );

  /// Asks for no subtitle once, with the engine's refusal absorbed.
  ///
  /// Never allowed to throw: it is unawaited, so a refusal would reach the
  /// zone. A subtitle that would not turn off is a wrong default, not a dead
  /// player, and the viewer can still turn it off by hand.
  Future<void> _disableSubtitles() async {
    try {
      await _engine.selectTrack(const TrackRef.off(TrackType.text));
    } on Object {
      return;
    }
  }

  /// A side-car went on or off, or more of one came. On, the engine's own
  /// subtitle goes off now rather than at the next tick - see
  /// [_applySubtitleDefault].
  void _onSideCars() {
    if (_disposed) return;
    if (sideCars.active != null) _applySubtitleDefault(_playback.value);
    _handJoined();
  }

  _HandOver? _handOverOf(SideCarTrack? track) =>
      track == null ? null : _handOvers[track];

  /// Gives the engine the playlist that is on as one file, once its parts are
  /// here. One that misses parts isn't given: the engine would keep the gaps.
  ///
  /// Where the engine draws the controls, in a window of its own, the app can't
  /// draw the lines meanwhile. There the engine gets what is here as soon as that
  /// is enough for a while, and the whole file later, in the place of the first.
  void _handJoined() {
    if (_disposed || _playback.appDrawsFiles) return;
    if (_listedFor != _attempt.generation) return;
    for (final track in [?sideCars.active, ...sideCars.lent]) {
      final its = _handOvers[track] ??= _HandOver();
      if (its.isUnderWay || its.isOver) continue;
      final isWhole = sideCars.isWhole(track);
      if (!isWhole && !_isDue(track, its)) continue;
      // It wouldn't take the last one. Once more when it runs short of lines.
      if (its.isRefused && _hasEnough(its)) continue;
      its.isUnderWay = true;
      unawaited(
        _handOver(track, its, isWhole: isWhole).whenComplete(() {
          its.isUnderWay = false;
          // More may have come meanwhile.
          _handJoined();
        }),
      );
    }
  }

  /// With so much of a subtitle ahead of the picture, the rest is here long
  /// before it is wanted.
  static const Duration _enoughLines = Duration(minutes: 10);

  /// A viewer waits so long for a slow server's lines. Then the engine gets what
  /// there is.
  static const Duration _linesPatience = Duration(seconds: 3);

  /// The engine gets more when it has lines for no longer than this, and then at
  /// least for as long again.
  static const Duration _fewLines = Duration(minutes: 1);

  bool _hasEnough(_HandOver its) {
    final has = its.parts?.until(sideCars.place);
    return has != null && has - sideCars.place > _fewLines;
  }

  /// Whether the engine is to have [track] though parts are missing.
  bool _isDue(SideCarTrack track, _HandOver its) {
    if (!_playback.capabilities.controlsDrawnByEngine || its.isRefused) {
      return false;
    }
    if (_hasEnough(its)) {
      its.lacks.reset();
      return false;
    }
    final place = sideCars.place;
    final has = its.parts?.until(place);
    final parts = sideCars.partsOf(track);
    if (parts == null || !parts.hasClock || !parts.isMoreThan(its.parts)) {
      return false;
    }
    if (sideCars.timelineOf(track).cues.isEmpty) return false;
    // Every part was asked for, and some are lost.
    if (sideCars.statusOf(track) == SideCarStatus.ready) return true;
    final here = parts.until(place);
    if (here == null || has != null && here - has < _fewLines) return false;
    return here - place >= _enoughLines || its.lacks.elapsed >= _linesPatience;
  }

  /// Gives the engine what is here of [track]. The app goes on drawing it if the
  /// engine doesn't take it.
  Future<void> _handOver(
    SideCarTrack track,
    _HandOver its, {
    required bool isWhole,
  }) async {
    final generation = _attempt.generation;
    bool superseded() => _disposed || generation != _attempt.generation;
    final parts = sideCars.partsOf(track);
    final before = its.file;
    var isTaken = false;
    try {
      _hasWritten = true;
      final file = ExternalSubtitle(
        uri: await _folder.write(
          webVttOf(sideCars.timelineOf(track).cues),
          over: before?.uri,
        ),
        label: track.label,
        language: track.language,
        mimeType: 'text/vtt',
      );
      // Off again, or another one on.
      if (superseded() || before == null && sideCars.active != track) return;
      final known = {for (final track in _engine.tracks) track.ref};
      isTaken = await _engine.addSubtitle(file);
      if (superseded()) return;
      if (isTaken) {
        // Picked once more meanwhile, or taken off and picked: for the engine that
        // was "off", which came after the file.
        final added = _engine.tracks.firstWhereOrNull(
          (track) =>
              track.ref.type == TrackType.text && !known.contains(track.ref),
        );
        if (sideCars.active == track && added != null && !added.selected) {
          await _engine.selectTrack(added.ref);
          if (superseded()) return;
        }
        its
          ..file = file
          ..parts = parts
          ..lacks.reset();
        _subtitleToRestore = null;
        // The next open takes only a whole one along.
        if (isWhole) _joined[track.url] = file;
      }
    } on Object {
      // No room on the disk, or an engine that is gone: the app draws it.
    }
    if (superseded()) return;
    if (!isTaken) {
      its.isOver = isWhole && (its.isRefused || its.file == null);
      its.isRefused = true;
    }
    if (isWhole && its.file != null && (isTaken || its.isOver)) {
      sideCars.handedOver(track);
    } else if (isTaken) {
      sideCars.lend(track);
    }
  }

  /// Starts [_pickPreferredSubtitle] once the video has published tracks - an
  /// active track is the proof, as it is for [_rememberTracks] - or has begun
  /// to play without any; and again on each change to the list, and when it
  /// begins to play, until Auto has decided.
  void _maybePickPreferredSubtitle(PlaybackValue value) {
    if (!_autoPickPending || _autoPicking) return;
    // What is owed goes first. It may be listed as late as the first picture.
    if (_subtitleToRestore != null &&
        (_restoringSubtitle != null || !_attempt.sawFrames)) {
      return;
    }
    if (value.activeAudioId == null &&
        value.activeTextId == null &&
        !_attempt.sawFrames) {
      return;
    }
    if (_attempt.sawFrames) _sincePicture ??= clock.stopwatch()..start();
    final look = (value.trackRevision, _attempt.sawFrames, _engineHasChosen);
    if (look == _autoPickLook) return;
    _autoPickLook = look;
    _autoPicking = true;
    unawaited(
      _pickPreferredSubtitle().whenComplete(() => _autoPicking = false),
    );
  }

  bool get _engineHasChosen =>
      (_sincePicture?.elapsed ?? Duration.zero) >= _engineChooses;

  /// Whether the engine knows [track] for one in [language] without the app: it
  /// was given each code of the viewer's languages with the open, and chooses by
  /// the tracks' own. A file of the source's is asked for from here all the same:
  /// it is no part of the video, and holds nothing up.
  bool _isForEngine(TrackInfo track, String language) {
    if (track.flags.contains(TrackFlag.external)) return false;
    final own = _engine.tracks
        .firstWhereOrNull((listed) => listed.ref == track.ref)
        ?.language;
    return own != null &&
        everyCodeOf(language)
            .contains(own.toLowerCase().split(RegExp('[-_]')).first);
  }

  /// Auto's look at the tracks inside the video, for media whose side-cars
  /// had none in the first of the viewer's languages.
  ///
  /// A track that says it is in the viewer's language is the engine's to turn
  /// on, by the same rule as here ([SubtitleSelection.auto]). Where it stays off,
  /// the server doesn't have it, and asking for it once more would hold the film
  /// up: it counts as not there. One whose language only its name tells goes on
  /// from here, or a film carrying English subtitles might start without them.
  ///
  /// With several languages ([subtitleLanguages]) the first one that the video or
  /// a side-car has counts. A forced track has only the lines in another language
  /// than the film's, so it comes after every whole one, whatever their languages.
  /// Whole and in the first language goes on at once, anything less only once the
  /// video plays: until then its list may still get a better one. Failing all
  /// that, the source's last side-car, which is what Auto always showed when
  /// nothing matched; and failing that, whatever the media chose for itself.
  ///
  /// Never over a viewer's own choice: opening the panel ends it, wherever it
  /// has got to.
  ///
  /// The list fills in as the demuxer reads the file - a resumed MKV lists
  /// its audio first and its subtitles after - so until the media plays,
  /// finding nothing in the viewer's language decides nothing: the next look
  /// comes with the next change to the list, or with the first picture.
  /// After that, with none of the source's files to fall back on, Auto goes
  /// on watching the list for a track in the viewer's language.
  Future<void> _pickPreferredSubtitle() async {
    final generation = _attempt.generation;
    bool superseded() =>
        _disposed ||
        generation != _attempt.generation ||
        _viewerChoseSubtitle ||
        sideCars.active != null;
    final sources = sideCars.tracks
        .where((track) => track.origin == SideCarOrigin.source)
        .toList();

    final languages = subtitleLanguages;
    if (languages.isNotEmpty) {
      try {
        final tracks = await _tracksWithLanguages(TrackType.text);
        if (superseded()) return;
        if (kDebugMode) {
          debugPrint(
            'Subtitles: Auto looks for $languages in '
            '${tracks.map((t) => '${t.ref.id}:${t.label}').toList()} '
            '(on: ${_playback.value.activeTextId})',
          );
        }
        final active = _playback.value.activeTextId;
        final readable = [
          for (final file in sources)
            if (sideCars.statusOf(file) != SideCarStatus.failed) file,
        ];
        for (final (:forced, :language) in [
          for (final language in languages) (forced: false, language: language),
          for (final language in languages) (forced: true, language: language),
        ]) {
          if ((forced || language != languages.first) && !_attempt.sawFrames) {
            return;
          }
          final matches = [
            for (final track in tracks)
              if (languageCodeOf(track.language) == language &&
                  isForced(track) == forced)
                track,
          ];
          // The engine's own choice among them is as good as any.
          if (matches.any((track) => track.ref.id == active)) {
            _autoPickPending = false;
            return;
          }
          final ours = [
            for (final track in matches)
              if (!_isForEngine(track, language)) track,
          ];
          // It may still turn one on.
          if (ours.length < matches.length && !_engineHasChosen) return;
          if (ours.isNotEmpty) {
            _autoPickPending = false;
            await _engine.selectTrack(ours.first.ref);
            return;
          }
          final file = forced || _leftToEngine
              ? null
              : preferredSubtitleIndex([
                  for (final track in readable) track.languageCode,
                ], language);
          if (file != null) {
            unawaited(
              _putOnForAuto(readable[file], from: _playback.value.position),
            );
            return;
          }
        }
      } on Object {
        // An engine that will not list or set is left to its own choice
        // below.
      }
    }
    if (superseded() || !_attempt.sawFrames) return;
    // One that nobody asked for is no stand-in for the language that is owed.
    if (_subtitleToRestore != null) return;
    if (!_playback.appDrawsFiles && await _pickLastFileOfEngine()) return;
    if (superseded() || sources.isEmpty || _leftToEngine) return;
    // The last one alone: none of the others is a better guess.
    if (sideCars.statusOf(sources.last) == SideCarStatus.failed) return;
    _autoPickPending = false;
    if (_playback.value.activeTextId != null) return;
    unawaited(_putOnForAuto(sources.last, from: _playback.value.position));
  }

  /// The same last resort where the engine lists the source's files itself. A
  /// file the viewer added is none of them. Whether there was one.
  Future<bool> _pickLastFileOfEngine() async {
    final added = _addedTracks;
    final last = _engine.tracks
        .where(
          (track) =>
              track.ref.type == TrackType.text &&
              track.flags.contains(TrackFlag.external) &&
              !added.containsKey(track.ref),
        )
        .lastOrNull;
    if (last == null) return false;
    _autoPickPending = false;
    if (_playback.value.activeTextId != null) return true;
    try {
      await _engine.selectTrack(last.ref);
    } on Object {
      // The engine's own choice stands.
    }
    return true;
  }

  /// A side-car in a format SkyStream does not read (MicroDVD, VobSub, TTML)
  /// goes to the engine. Its add selects what it adds, and it arrives as one of
  /// the video's own tracks.
  void _handSideCarToEngine(SideCarTrack track) {
    unawaited(() async {
      try {
        final headers = track.headersFor?.call(track.url);
        if (_disposed) return;
        await _engine.addSubtitle(
          ExternalSubtitle(uri: track.url, headers: headers ?? const {}),
        );
      } on Object {
        // Nothing more can show it.
      }
    }());
  }
}

/// What the engine has of a subtitle playlist, whose parts the app joins.
final class _HandOver {
  /// The file it has got, and the parts in that.
  ExternalSubtitle? file;
  SubtitleParts? parts;

  /// How long the lines at the film's place have been waited for.
  final Stopwatch lacks = clock.stopwatch()..start();

  /// The engine is about to take it: what goes on now is that.
  bool isUnderWay = false;

  /// It wouldn't take the last one. It is asked once more when all parts are here,
  /// and that is [isOver] then.
  bool isRefused = false;
  bool isOver = false;
}
