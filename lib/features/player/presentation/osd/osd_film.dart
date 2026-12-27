import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nightfall/nightfall.dart' show NfToast;
import 'package:sky_player_mpv/osd.dart'
    show OsdEvent, OsdKeyEvent, OsdScene, OsdScreenChange;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineOsd, EngineWindow, OsdKeyPhase;

import '../../../../common/desktop/window_strip.dart' show WindowStrip;
import '../../../../common/playback/running_film.dart' show RunningFilm;
import '../../../../common/playback/window_party.dart'
    show PartyGlimpse, WindowParty;
import '../../application/panel_data.dart' show PlayerPanelTab;
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../film_controls.dart';
import '../due_lines.dart';
import '../film_figures.dart';
import '../screen/panel/panel_host.dart' show PanelParts;
import '../view_models/player_dial.dart';
import '../view_models/player_stops.dart';
import '../wait_sign.dart';
import 'bars_scene.dart' show BarsLayout;
import 'lines_scene.dart' show LinesAside, noLinesAside;
import 'osd_dial.dart';
import 'osd_focus.dart';
import 'osd_hands.dart';
import 'osd_host.dart' show OsdLayer;
import 'osd_look.dart';
import 'osd_menu.dart';
import 'osd_motion.dart';
import 'osd_news.dart';
import 'osd_party_room.dart';
import 'osd_player.dart';
import 'overlay_words.dart';
import 'panel/osd_panel.dart';
import 'panel/panel_pane.dart' show PanelApp;
import 'party/osd_party_panel.dart';
import 'window_band.dart';
import 'window_corner.dart';

/// All that lies over a film in mpv's own window: [FilmControls], drawn and
/// worked there.
///
/// No widget and no frame of the app's has a part in it. It is there for as long
/// as the film's picture, and also when that has come to its end.
final class OsdFilm {
  OsdFilm(
    this._film,
    this._focus, {
    required this._osd,
    required EngineWindow? window,
    required OsdWords words,
    required WindowActions app,
    required bool Function(OsdMotion motion) moves,
    this._onKey,
    this._party,
    this._running,
    this._say,
    this._room,
  }) : _window = WindowBand(window, app, up: _osd.size),
       _words = ValueNotifier(words) {
    _player = OsdPlayer(
      _osd,
      _facts,
      words,
      panel: _panel,
      dial: _dial,
      menu: _menu,
      partyPanel: _partyPanel,
      corner: _corner,
      room: _room,
      moves: moves,
      onEvent: _onEvent,
    );
    _steps.addListener(_present);
    _mode.addListener(_onMode);
    _film.prompts
      ..addListener(_mindPointer)
      ..addListener(_onPrompts);
    _menu.addListener(_mindPointer);
    _panel.addListener(_mindPointer);
    _partyPanel?.addListener(_mindPointer);
    _dial.addListener(_mindPointer);
    _facts.panelUp.addListener(_liftLines);
    _facts.settings.addListener(_liftLines);
    _strip = _window.value.strip;
    _window.addListener(_onWindow);
    _corner.hasMouse.addListener(_onCorner);
    _film.figures.addListener(_onFigures);
    _room?.addListener(_onRoom);
    _taken = _room?.taken ?? 0;
    _onFigures();
    _present();
    _hands.areAway = _room?.hasKeys ?? false;
    _mindPointer();
    _liftLines();
  }

  final FilmControls _film;
  final OsdFocus _focus;
  final EngineOsd _osd;

  /// A key has gone down, or is held, and hasn't done anything yet.
  final void Function()? _onKey;

  /// The watch party, the film that one begins with, and what says a word in
  /// passing. Null where this app has no party.
  final WindowParty? _party;
  final RunningFilm? Function()? _running;
  final void Function(NfToast toast)? _say;

  /// Where the party's panel stands beside the film. Null without a party.
  final OsdPartyRoom? _room;
  final WindowBand _window;
  late final _menu = OsdMenu(
    onFilmKey: (key, phase, mods) => _film.input.press(key, phase, mods: mods),
  );
  late final _panel = OsdPanel(
    l10n: () => _player.words.l10n,
    back: () => _player.words.back,
    onFilmKey: (key, phase, mods) => _film.input.press(key, phase, mods: mods),
  );
  late final OsdPartyPanel? _partyPanel = switch (_party) {
    null => null,
    final party => OsdPartyPanel(
      party,
      l10n: () => _words.value.l10n,
      film: () => _running?.call(),
      onFilmKey: (key, phase, mods) =>
          _film.input.press(key, phase, mods: mods),
      onCopied: () =>
          (_say ?? toast)(NfToast(_words.value.l10n.titleNameCopied)),
    ),
  };
  late final _dial = OsdDial(
    l10n: () => _player.words.l10n,
    onFilmKey: (key, phase, mods) => _film.input.press(key, phase, mods: mods),
  );
  late final OsdPlayer _player;
  late final _hands = OsdHands(
    _film,
    _focus,
    look: () => _player.look,
    onMore: ({required byKey}) => unawaited(_more(byKey: byKey)),
  );
  late final _wait = WaitSign(_film.seekBar.playback);

  late final _lines = DueLines(
    _film.session.playback,
    _film.session.tracks.sideCars,
  );

  /// The engine's figures are asked for only while they are up.
  late final _asked = FilmFigures(
    _film.session.playback,
    l10n: () => _player.words.l10n,
  );
  late final _figures = Selection(
    Listenable.merge([_film.figures, _asked]),
    () => _film.figures.value ? _asked.value : null,
  );
  void _onFigures() => _film.figures.value ? _asked.start() : _asked.stop();

  /// They are there with the title, and as long as something stands over the film or
  /// beside it that keeps up without that.
  late final _corner = WindowCorner(
    _window,
    ground: Selection(
      Listenable.merge([
        _film.mode,
        _film.session.viewState,
        _panel,
        _partyPanel,
        _room,
      ]),
      () {
        // Its card has a ground of its own, over all of the picture.
        if (_film.session.viewState.value.ended != null) {
          return CornerGround.shade;
        }
        if (hasPanel) return CornerGround.panel;
        return _film.mode.value == ChromeMode.full || (_room?.isUp ?? false)
            ? CornerGround.shade
            : null;
      },
    ),
    look: () => _player.screenLook,
    l10n: () => _player.words.l10n,
  );

  /// What the player kept clear for them the last time.
  late WindowStrip? _strip;

  void _onWindow() {
    final strip = _window.value.strip;
    if (strip == _strip) return;
    _strip = strip;
    _player.reshape();
    _liftLines();
    _present();
  }

  void _onCorner() => _hands.keepFor(_corner, isThere: _corner.hasMouse.value);

  /// Nothing but its card is there once the film is over.
  late final _mode = Selection(
    Listenable.merge([_film.mode, _film.session.viewState]),
    () => _film.session.viewState.value.ended == null
        ? _film.mode.value
        : ChromeMode.hidden,
  );

  late final _notice = Selection(_film.session.viewState, () {
    final view = _film.session.viewState.value;
    return view.ended == null ? view.notice : null;
  });
  final _toast = ValueNotifier<NfToast?>(null);
  Timer? _toastEnds;

  /// What is drawn of it.
  NfToast? get debugToast => _toast.value;

  /// Says [toast] for as long as the app would.
  void toast(NfToast toast) {
    _toast.value = toast;
    _toastEnds?.cancel();
    _toastEnds = Timer(toast.effectiveDuration, () => _toast.value = null);
  }

  /// What people who watch together say over the film, and whom it waits for, or
  /// null where this app has no party. Once the film is over there is nothing, and
  /// a channel that is live has no place to be at together.
  late final ValueListenable<PartyGlimpse>? party = switch (_party) {
    null => null,
    final party => Selection(
      Listenable.merge([party, _film.session.viewState, _words]),
      () =>
          _film.session.viewState.value.ended != null ||
              (_running?.call()?.now.value.isLive ?? false)
          ? const PartyGlimpse()
          : party.glimpse(_words.value.l10n),
    ),
  };

  /// Whether the film waits for data. Who drags the thumb sees that it waits for
  /// them.
  late final ValueListenable<bool> waits = Selection(
    Listenable.merge([_wait, _film.seekBar]),
    () => _wait.value && !_film.seekBar.value.scrub.on,
  );

  late final _facts = OsdFacts(
    mode: _mode,
    lines: _lines,
    settings: _film.session.settings,
    bar: _film.bar,
    remaining: Selection(
      _film.session.settings,
      () => _film.session.settings.value.showRemainingTime,
    ),
    waits: waits,
    seekBar: _film.seekBar,
    touch: _hands.touch,
    pointer: _hands.overBar,
    said: _film.readout,
    maxVolume: () => _film.maxVolume,
    prompts: _film.prompts,
    window: _window,
    torrent: _film.torrent,
    notice: _notice,
    toast: _toast,
    panelUp: Selection(Listenable.merge([_panel, _partyPanel]), () => hasPanel),
    figures: _figures,
    party: party,
  );

  /// The viewer's language, for what is listened to before there is a player.
  final ValueNotifier<OsdWords> _words;

  /// The viewer's language has changed, or how large they want letters.
  set words(OsdWords words) {
    _words.value = words;
    _player.words = words;
    _present();
    _liftLines();
  }

  /// What is drawn now, for the tests of the view.
  Map<OsdLayer, OsdScene> get scenes => _player.scenes;

  // Where the focus can be.

  late final _steps = OsdNews(
    always: [_mode],
    whileUp: [
      Selection(_film.bar, () => _film.bar.value.$1),
      Selection(
        _film.seekBar,
        () => (
          _clockStop,
          _film.seekBar.value.seekable,
          _facts.roomFor(_player.words.l10n),
        ),
      ),
    ],
    isUp: () => _mode.value == ChromeMode.full,
  );

  PlayerStop? get _clockStop => _film.seekBar.value
      .clock(_player.words.l10n)
      .stopOn(_film.bar.value.$1.device);

  BarsLayout? get _layout => switch (_player.look) {
    final OsdLook look => _facts.layout(look, _player.words.l10n),
    null => null,
  };

  void _present() {
    final isFull = _mode.value == ChromeMode.full;
    final layout = isFull ? _layout : null;
    final isInRow = layout?.places.offersInRow ?? false;
    _focus.present(
      device: _film.bar.value.$1.device,
      controls: isFull,
      rows: layout?.bar.stops(clock: _clockStop, offers: isInRow),
      seekable: _film.seekBar.value.seekable,
      // Without room for it nobody can go there either.
      startOver: layout?.offer != null && !isInRow,
    );
  }

  void _onPrompts() {
    _present();
    _liftLines();
  }

  // What the viewer does.

  void _onEvent(OsdEvent event) {
    if (event case OsdKeyEvent(:final key) when key.phase != OsdKeyPhase.up) {
      _onKey?.call();
    }
    if (_corner.takes(event)) return;
    // Another size can have room for other buttons.
    if (event is OsdScreenChange) {
      _liftLines();
      return _present();
    }
    // These two have all of the screen, and the others the film's part of it.
    final here = inFilmsRoom(event, _player.look?.from ?? 0);
    if (_menu.isOpen) return _menu.on(here);
    if (_dial.isOpen) return _dial.on(here);
    if (_panel.isOpen) return _panel.on(event);
    if (_partyPanel case final party? when party.isOpen) return party.on(event);
    if (!(_room?.takes(event) ?? false)) _hands.on(here);
  }

  /// What takes the film's keys, over it or beside it, and what a screen reader is
  /// told of it.
  Listenable get overlays =>
      Listenable.merge([_menu, _dial, _panel, _partyPanel, _room]);
  OverlayWords? get over =>
      _menu.spoken(_player.words.l10n) ??
      _dial.spoken ??
      _panel.spoken ??
      _partyPanel?.spoken ??
      _room?.spoken;

  /// How much of the screen the film had to leave the last time.
  late double _taken;

  void _onRoom() {
    final room = _room!;
    _hands.areAway = room.hasKeys;
    if (room.taken != _taken) {
      _taken = room.taken;
      _player.reshape();
      // As with a screen of another size.
      _liftLines();
      _present();
    }
    _mindPointer();
  }

  /// Whether a key was used last, and not the mouse.
  bool get isByKey => _hands.focusShows;

  /// Whether the options panel is open, or the party's.
  bool get hasPanel => _panel.isOpen || (_partyPanel?.isOpen ?? false);

  /// Opens the options panel, and ends as it closes.
  Future<void> openPanel(
    PanelParts parts, {
    required PanelApp app,
    PlayerPanelTab? tab,
  }) {
    final byKey = _hands.focusShows;
    _menu.close();
    _partyPanel?.close();
    _hands.letGo();
    return _panel.open(
      parts,
      app: app,
      device: _film.bar.value.$1.device,
      tab: tab,
      byKey: byKey,
    );
  }

  /// Opens the party's panel in the place of the options', and ends as it closes.
  /// Where this app has no party there is nothing to open.
  Future<void> openParty() async {
    final party = _partyPanel;
    if (party == null) return;
    final byKey = _hands.focusShows;
    _menu.close();
    _dial.close();
    _panel.close();
    _hands.letGo();
    await party.open(device: _film.bar.value.$1.device, byKey: byKey);
  }

  /// Opens a dial over its button, and ends as it closes. A button that the bar
  /// has no room for is behind "More", and so the dial stands over that.
  Future<void> openDial(PlayerDial dial) {
    final byKey = _hands.focusShows;
    _menu.close();
    _hands.letGo();
    return _dial.open(
      dial,
      device: _film.bar.value.$1.device,
      anchor: (_) {
        final buttons = _layout?.places.buttons;
        return buttons?[dial.from] ?? buttons?[PlayerStop.more];
      },
      byKey: byKey,
    );
  }

  Future<void> _more({required bool byKey}) async {
    final bar = _layout?.bar;
    if (bar == null || bar.more.isEmpty) return;
    _hands.letGo();
    final picked = await _film.ui.chrome.whileHeld(
      () => _menu.open(
        bar.more,
        // Pulled wider, the window has room for them all.
        anchor: (_) => _layout?.places.buttons[PlayerStop.more],
        byKey: byKey,
      ),
    );
    if (picked != null && !_isDisposed) _film.press(picked);
  }

  /// mpv draws the film's own lines, and is told to keep them above the bars and
  /// clear of the panel and of the next episode's card.
  void _liftLines() {
    var (lift, aside) = (0.0, noLinesAside);
    if (_player.look case final look?) {
      final clear = _facts.clear(look, _player.words.l10n);
      // The engine counts from the edges of its window, and not of the film's
      // part of it.
      double whole(double part) => part == 0 || look.beside == 0
          ? part
          : (part * look.metrics.window.width + look.beside) /
                look.screen.width;
      lift = clear.lift;
      aside = (left: whole(clear.aside.left), right: whole(clear.aside.right));
    }
    if (lift == _lift && aside == _aside) return;
    _lift = lift;
    _aside = aside;
    unawaited(
      _film.session.playback.engine.setSubtitleInsets(
        bottomFraction: lift,
        leftFraction: aside.left,
        rightFraction: aside.right,
      ),
    );
  }

  double? _lift;
  LinesAside? _aside;

  // The pointer.

  void _onMode() {
    _liftLines();
    _mindPointer();
    // What hangs on a button goes with it.
    if (_mode.value != ChromeMode.full) {
      _menu.close();
      _dial.close();
    }
  }

  /// It goes with the controls, but not from a card that waits for its answer.
  /// Of a mouse that moves on the chip nothing else would be seen: elsewhere it
  /// brings the controls.
  void _mindPointer() {
    final prompt = _film.prompts.prompt;
    final isWanted =
        _mode.value != ChromeMode.hidden ||
        _menu.isOpen ||
        hasPanel ||
        _dial.isOpen ||
        (_room?.hasMouse ?? false) ||
        (prompt?.answers.isNotEmpty ?? false);
    final pointer = isWanted
        ? _Pointer.shows
        : prompt != null
        ? _Pointer.showsAsItMoves
        : _Pointer.hidden;
    if (pointer == _pointer) return;
    _pointer = pointer;
    unawaited(_osd.setPointerAutoHide(pointer.after));
  }

  _Pointer? _pointer;

  bool _isDisposed = false;

  /// Before the controls it draws.
  void dispose() {
    _isDisposed = true;
    _steps.removeListener(_present);
    _mode.removeListener(_onMode);
    _film.prompts
      ..removeListener(_mindPointer)
      ..removeListener(_onPrompts);
    _menu.removeListener(_mindPointer);
    _panel.removeListener(_mindPointer);
    _partyPanel?.removeListener(_mindPointer);
    _dial.removeListener(_mindPointer);
    _facts.panelUp.removeListener(_liftLines);
    _facts.settings.removeListener(_liftLines);
    _film.figures.removeListener(_onFigures);
    _room?.removeListener(_onRoom);
    _window.removeListener(_onWindow);
    _corner.hasMouse.removeListener(_onCorner);
    _hands.dispose();
    _player.dispose();
    _menu.dispose();
    _panel.dispose();
    _partyPanel?.dispose();
    _dial.dispose();
    _corner.dispose();
    _window.dispose();
    _wait.dispose();
    _asked.dispose();
    _lines.dispose();
    _toastEnds?.cancel();
    _toast.dispose();
    _words.dispose();
  }
}

/// How long the mouse's pointer is seen once it rests.
enum _Pointer {
  shows(null),
  showsAsItMoves(Duration(seconds: 3)),
  hidden(Duration.zero);

  const _Pointer(this.after);

  final Duration? after;
}
