import 'dart:async' show Timer, scheduleMicrotask;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:nightfall/nightfall.dart' show NfToast;

import '../../../../common/playback/window_party.dart' show PartyGlimpse;
import '../../../../l10n/generated/app_localizations.dart'
    show AppLocalizations;
import '../../application/player_session.dart' show PlayerSessionRunning;
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../../application/player_view_state.dart';
import '../../domain/playback_value.dart' show PlaybackPhase;
import '../film_controls.dart';
import '../input/player_readout.dart';
import '../view_models/player_bar.dart';
import '../view_models/player_prompts.dart';
import '../view_models/player_stops.dart';
import '../view_models/said_look.dart';
import '../view_models/startup_model.dart';
import 'osd_film.dart';
import 'osd_focus.dart';
import 'osd_news.dart';
import 'overlay_words.dart';

/// What a screen reader says while mpv's own window shows the player: nothing
/// that is drawn there can be read.
///
/// In the app's own window `SpokenMarks` says all this, in the same words. As
/// there, a thing that has just spoken speaks again only once its words have
/// stood still, and says the last ones.
///
/// **One message at a time.** A message that comes while another is read cuts it
/// off, and a screen reader never goes back to that. What is said in one go is
/// one message. So what belongs together goes out in one go, and what the film
/// says of itself and asks is read once before anything small is said. A key
/// ends that ([key]).
///
/// It says nothing by itself: a clock that runs, and the film as it goes on, are
/// not heard. A film that stops for want of data is.
final class OsdSpeech {
  OsdSpeech({required this._say, required this._back});

  final void Function(String words) _say;

  /// What the system calls the button Back.
  final String Function() _back;

  /// What was said last, and when. A chip that comes and takes the focus are two
  /// that say the same: it is heard once. Some moments later it is news again.
  ({String words, DateTime at})? _last;
  static const _moment = Duration(seconds: 1);

  void _once(String words) {
    final now = clock.now();
    if (_last case (words: final said, :final at)
        when said == words && now.difference(at) < _moment) {
      return;
    }
    _last = (words: words, at: now);
    _say(words);
  }

  /// Runs while words are read that have to be heard whole.
  Timer? _reading;
  bool _isReading() => _reading?.isActive ?? false;

  /// Somebody has pressed a key, and nobody has answered it yet: a screen reader
  /// stops in the middle of what it reads then, so nothing waits for that any
  /// more. What has waited goes with the answer.
  void key() {
    _opened = null;
    if (!_isReading()) return;
    _reading!.cancel();
    scheduleMicrotask(_sayDue);
  }

  /// How many of them there are in this go.
  int _inGo = 0;

  /// Japanese puts nothing between its words: up to three letters are one here.
  static final _word = RegExp(
    r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]{1,3}|'
    r'[^\s\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]+',
    unicode: true,
  );

  /// Says [words] at once, over others of their kind too: the newer are truer.
  void _whole(String words) {
    _once(words);
    if (_inGo == 0) scheduleMicrotask(() => _inGo = 0);
    _inGo += _word.allMatches(words).length;
    _reading?.cancel();
    _reading = Timer(
      const Duration(milliseconds: 500) +
          const Duration(milliseconds: 400) * _inGo,
      _sayDue,
    );
  }

  late final _notice = _important();
  late final _tries = _important();
  late final _asks = _important();
  late final _hint = _important();
  late final _readout = _small();
  late final _stands = _small();
  late final _data = _small();
  late final _sign = _small();
  late final _chats = _small();
  late final _focused = _small();
  late final _name = _small();
  late final _news = _small();
  late final _part = _small();

  /// In the order in which they are said in one go.
  late final _voices = [
    ...[_notice, _tries, _asks, _hint],
    ...[_readout, _stands, _data, _sign, _chats],
    ...[_focused, _name, _news, _part],
  ];

  _Voice _important() => _Voice(_whole, isKept: () => false, onRest: _sayDue);
  _Voice _small() => _Voice(_once, isKept: _isReading, onRest: _sayDue);

  /// Says in one go all that has stood still by now.
  void _sayDue() {
    for (final voice in _voices) {
      voice.sayDue();
    }
  }

  /// What it listens to, for as long as there is a film.
  final _heard = <(Listenable, VoidCallback)>[];

  void _hear(Listenable from, VoidCallback tell) {
    from.addListener(tell);
    _heard.add((from, tell));
  }

  void toast(NfToast toast) => _whole([?toast.title, toast.message].join(', '));

  /// What is tried between two videos. Of a line whose numbers run nothing is
  /// said.
  void tries(StartupModel tries) =>
      tries.counts ? _tries.drop() : _tries.tell(tries.line);

  /// Follows [film], which has just got its picture, with the [focus] on its
  /// buttons and what opens over it as [drawn], until [leave].
  void film(FilmControls film, OsdFocus focus, OsdFilm drawn) {
    assert(_heard.isEmpty, 'One film at a time.');
    _hear(film.readout, () => _tellReadout(film, drawn));

    final notice = Selection(film.session.viewState, () {
      final view = film.session.viewState.value;
      return view.ended == null ? view.notice : null;
    });
    void tellNotice() => _notice.tell(switch (notice.value) {
      null => null,
      final notice => SaidPill.notice(notice, film.l10n).spoken,
    });
    _hear(notice, tellNotice);
    tellNotice();

    final stands = Selection(
      Listenable.merge([film.session.playback, film.session.viewState]),
      () => _standsStill(film),
    );
    void tellStands() => _tellStands(film, stands.value);
    _hear(stands, tellStands);
    tellStands();

    void tellPrompts() {
      final prompts = film.prompts;
      _asks.tell(prompts.isNews ? prompts.prompt?.spoken(film.l10n) : null);
      _hint.tell(film.prompts.hint?.spoken(film.l10n));
    }

    _hear(film.prompts, tellPrompts);
    tellPrompts();

    void tellFocus() {
      // A card gives its first button the focus, and only then tells of itself.
      tellPrompts();
      _focused.tell(_wordsAt(focus.at, film), inGo: _inGo > 0);
    }

    _hear(focus, tellFocus);
    // What a press changes of the button itself. Of the others the film says it.
    final pressed = Selection(
      Listenable.merge([focus, film.bar, film.session.settings]),
      () {
        final (facts, _) = film.bar.value;
        return switch (focus.at) {
          PlayerStop.torrentStats => facts.statsShown,
          PlayerStop.rotate => facts.rotationHeld,
          PlayerStop.fullscreen => facts.fullscreen,
          PlayerStop.clock => film.session.settings.value.showRemainingTime,
          _ => null,
        };
      },
    );
    _hear(pressed, () {
      if (pressed.value != null) tellFocus();
    });

    _hear(drawn.waits, () => _tellData(film, waits: drawn.waits.value));

    if (drawn.party case final party?) {
      void tellParty() => _tellParty(party.value, film.l10n);
      _hear(party, tellParty);
      tellParty();
    }

    OverlayWords? before;
    _hear(drawn.overlays, () {
      final now = drawn.over;
      if (now != null) {
        if (before == null) _focused.drop();
        _tellOver(now, before);
      } else if (before != null) {
        for (final voice in [_name, _news, _part]) {
          voice.tell(null);
        }
        // The keys are back at the button, unless that has opened something else.
        _focused
          ..tell(null)
          ..tell(_wordsAt(focus.at, film), runs: true);
      }
      before = now;
    });
  }

  void _tellReadout(FilmControls film, OsdFilm drawn) {
    final said = film.readout.value;
    if (said == null) {
      return film.readout.hasPassed ? _readout.pass() : _readout.tell(null);
    }
    final looks = SaidLook.of(
      said,
      l10n: film.l10n,
      seekBar: film.seekBar.value,
      maxVolume: film.maxVolume,
      bars: film.mode.value != ChromeMode.hidden,
    );
    final words = [
      for (final look in looks) look.spoken,
      // Where all the steps lead. In the app the system reads the seek bar.
      if (said is SaidSeek) film.seekBar.value.spoken(film.l10n),
    ].join('\n');
    // The dial of the volume says it.
    if (words == drawn.over?.name) return _readout.knows(words);
    // Another fit or another track is a choice; the rest are steps.
    final isChoice = said is SaidFit || said is SaidTrack;
    _readout.tell(words, runs: !isChoice);
    // Of the menu, which has just closed: the button it hangs on goes with it.
    if (isChoice) _focused.hurry();
  }

  /// The numbers of the messages that were over the film the last time. They come
  /// and go by themselves, and each is heard once, also over two films.
  var _known = const <int>{};

  /// What people who watch together write, and whom the film waits for.
  void _tellParty(PartyGlimpse glimpse, AppLocalizations l10n) {
    _sign.tell(glimpse.sign);
    final known = _known;
    _known = {for (final said in glimpse.chats) said.number};
    final news = [
      for (final said in glimpse.chats)
        if (!known.contains(said.number))
          switch (said.name) {
            final name? => l10n.playerNameAndState(name, said.text),
            null => said.text,
          },
    ];
    if (news.isEmpty) return;
    // One that still waits is no older news than the next. And two can write the
    // same.
    final waits = _chats.waiting;
    _chats
      ..tell(null)
      ..tell([?waits, ...news].join('\n'));
  }

  /// Whether [film] is paused, or null while that is nobody's doing: it has no
  /// picture, or is over.
  static bool? _standsStill(FilmControls film) {
    final view = film.session.viewState.value;
    final playback = film.session.playback.value;
    final plays =
        view.stage == PlayerStage.playing &&
        view.pictureUp &&
        view.ended == null &&
        playback.phase != PlaybackPhase.ended;
    return plays ? playback.paused && !film.session.waitsForOthers : null;
  }

  /// Not at once: a seek and the first of two clicks pause for a moment.
  void _tellStands(FilmControls film, bool? stands) {
    if (stands == null) return _stands.drop();
    final words = stands ? film.l10n.paused : film.l10n.playing;
    // As the film starts, it is what everybody expects.
    _stands.hasSpoken ? _stands.tell(words, runs: true) : _stands.knows(words);
  }

  /// Runs while the film waits for data, until that is worth a word: the sound
  /// has stopped, and nothing else says why. A connection that is lost says so
  /// after two seconds, and that is the better word.
  Timer? _dry;
  static const _isDryAfter = Duration(seconds: 2);

  void _tellData(FilmControls film, {required bool waits}) {
    _dry?.cancel();
    if (!waits) return _data.tell(null);
    _dry = Timer(_isDryAfter, () {
      // A lost connection has said more by now.
      if (film.session.viewState.value.notice == null) {
        _data.tell(film.l10n.loading);
      }
    });
  }

  /// When something opened over the film. Null once a key was pressed in it.
  DateTime? _opened;

  /// How long it may take to have together what it shows.
  static const _gathers = Duration(milliseconds: 500);

  void _tellOver(OverlayWords now, OverlayWords? before) {
    final (:name, :runs, :isNamed, :news, :at, :says) = now;
    isNamed && name != null
        ? _name.knows(name)
        : _name.tell(name, runs: runs && before != null);
    _news.tell(news);
    final time = clock.now();
    if (before == null) _opened = time;
    final isSame = before != null && before.at == at;
    if (_opened case final opened?
        when isSame && time.difference(opened) < _gathers) {
      // To say the row anew for that would cut off the panel's name.
      return _part.becomes(says);
    }
    if (!isSame) {
      _part.tell(null);
      // Two rows can say the same, and both are heard.
      if (before != null) _last = null;
    }
    _part.tell(says, runs: isSame);
  }

  /// What the button that the keys have reached is called, with its state. The
  /// time is that of this moment: it runs on unheard.
  String? _wordsAt(PlayerStop? stop, FilmControls film) {
    final l10n = film.l10n;
    final (facts, _) = film.bar.value;
    final seekBar = film.seekBar.value;
    final prompt = film.prompts.prompt;
    final hint = film.prompts.hint?.face(l10n);
    String clock() {
      final remaining = film.session.settings.value.showRemainingTime;
      return [
        seekBar.spoken(l10n, remaining: remaining),
        seekBar.clockDoes(l10n, remaining: remaining),
      ].join(', ');
    }

    return switch (stop) {
      null => null,
      PlayerStop.back => _back(),
      PlayerStop.startOver => hint?.named ?? hint?.title,
      PlayerStop.skip => prompt is ChipPrompt ? prompt.said : null,
      PlayerStop.seekBar => seekBar.spoken(l10n),
      PlayerStop.clock || PlayerStop.goLive => clock(),
      PlayerStop.unlock => l10n.unlock,
      _ when stop.onCard =>
        prompt != null && prompt.answers.contains(stop)
            ? prompt.label(stop, l10n)
            : null,
      _ => PlayerBar.of(facts, l10n).button(stop)?.spoken(l10n),
    };
  }

  /// The film has gone, or the app's own window is in front: what still waits
  /// to be said is dropped.
  void leave() {
    for (final (from, tell) in _heard) {
      from.removeListener(tell);
    }
    _heard.clear();
    _reading?.cancel();
    _dry?.cancel();
    for (final voice in _voices) {
      voice.tell(null);
    }
  }
}

/// One thing that speaks: each of its words once, and none while they run.
final class _Voice {
  _Voice(this._say, {required this._isKept, required this._onRest});

  final void Function(String words) _say;

  /// Whether it is kept waiting now, by what is read and has to be heard whole.
  final bool Function() _isKept;

  /// Has every voice say what is due ([sayDue]).
  final void Function() _onRest;

  /// How long words have to stand still to be said after others.
  static const Duration _rest = Duration(milliseconds: 500);

  /// What stands still so soon after others goes with them.
  static const Duration _soon = Duration(milliseconds: 50);

  String? _said;
  DateTime? _at;

  /// What waits, and until when.
  String? _next;
  Timer? _waits;
  DateTime? _due;

  /// Whether that isn't there any more, and yet so.
  bool _hasPassed = false;

  bool get hasSpoken => _said != null;
  String? get waiting => _next;

  /// [words] are what stands there anyway.
  void knows(String words) {
    drop();
    _said = words;
  }

  /// [words] are what stands there by now, and no news. What still waits is said
  /// as they are.
  void becomes(String? words) {
    if (words == null || words.isEmpty) return tell(words);
    _next == null ? _said = words : _next = words;
  }

  /// Says [words], or once they have stood still if they are of what [runs] or
  /// come right after others. Null: it has nothing to say any more. What is
  /// [inGo] with words that others wait for is said with them.
  void tell(String? words, {bool runs = false, bool inGo = false}) {
    _hasPassed = false;
    if (words == null || words.isEmpty) {
      drop();
      _said = null;
      return;
    }
    if (words == (_next ?? _said)) return;
    drop();
    if (words == _said) return;
    final now = clock.now();
    final spoke = _at;
    final rests = spoke != null && now.difference(spoke) < _rest;
    if (inGo || !runs && !rests && !_isKept()) return _speak(words);
    _next = words;
    _due = now.add(_rest);
    _waits = Timer(_rest, _onRest);
  }

  /// Its time is over: what waits is still said.
  void pass() {
    if (_next == null) {
      _said = null;
    } else {
      _hasPassed = true;
    }
  }

  /// What waits needn't stand still.
  void hurry() {
    _due = clock.now();
    sayDue();
  }

  /// Says what waits, if it has stood still and may be said.
  void sayDue() {
    final words = _next;
    if (words == null || _isKept()) return;
    // Two that were told one after the other are due one after the other.
    final isDue = !_waits!.isActive || _due!.difference(clock.now()) <= _soon;
    if (!isDue) return;
    drop();
    _speak(words);
  }

  void _speak(String words) {
    _said = _hasPassed ? null : words;
    _at = clock.now();
    _say(words);
  }

  /// What waits isn't said.
  void drop() {
    _waits?.cancel();
    _next = null;
  }
}
