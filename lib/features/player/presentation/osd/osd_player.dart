import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show TextDirection, TextScaler;
import 'package:nightfall/nightfall.dart' show NfToast;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineOsd, TextCue;

import '../../../../common/playback/window_party.dart' show PartyGlimpse;
import '../../../../l10n/generated/app_localizations.dart';
import '../../../settings/settings.dart' show PlayerSettings;
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../../application/player_notice.dart';
import '../../domain/subtitle_style.dart'
    show SubtitleRoom, subtitleRelativeSize;
import '../film_prompts.dart';
import '../input/player_readout.dart' show PlayerSaid;
import '../seek_bar_controller.dart';
import '../view_models/player_bar.dart';
import '../view_models/player_clock.dart' show FilmClock, LiveClock;
import '../view_models/player_metrics.dart';
import '../view_models/player_panel_metrics.dart';
import '../view_models/player_places.dart';
import '../view_models/player_prompts.dart';
import '../view_models/player_seek_bar.dart';
import '../view_models/player_stats.dart' show PlayerStatsModel;
import '../view_models/player_stops.dart';
import '../view_models/said_look.dart';
import '../view_models/torrent_stats.dart';
import 'bars_scene.dart';
import 'feedback_scene.dart';
import 'figures_scene.dart';
import 'lines_scene.dart';
import 'osd_dial.dart';
import 'osd_host.dart';
import 'osd_look.dart';
import 'osd_menu.dart';
import 'osd_motion.dart';
import 'osd_news.dart';
import 'osd_parts.dart';
import 'osd_party_room.dart';
import 'panel/osd_panel.dart';
import 'party/osd_party_panel.dart';
import 'party/party_over_scene.dart';
import 'prompts_scene.dart';
import 'spinner_scene.dart';
import 'tip_scene.dart';
import 'toast_scene.dart';
import 'torrent_scene.dart';
import 'window_band.dart';
import 'window_corner.dart';

/// The viewer's language, which way it is written, and how large they want
/// letters. [back] is what the system calls that button.
typedef OsdWords = ({
  AppLocalizations l10n,
  String back,
  TextDirection direction,
  TextScaler scaler,
});

/// What the player's controls show, each as it is now. All of it is told
/// directly and not by a build of the app's, which has no window meanwhile.
final class OsdFacts {
  const OsdFacts({
    required this.mode,
    required this.lines,
    required this.settings,
    required this.bar,
    required this.remaining,
    required this.waits,
    required this.seekBar,
    required this.touch,
    required this.pointer,
    required this.said,
    required this.maxVolume,
    required this.prompts,
    required this.window,
    required this.torrent,
    required this.notice,
    required this.toast,
    required this.panelUp,
    required this.figures,
    this.party,
  });

  final ValueListenable<ChromeMode> mode;

  /// What is due now of a subtitle that the app draws itself, and the viewer's
  /// settings, which say how it looks.
  final ValueListenable<List<TextCue>> lines;
  final ValueListenable<PlayerSettings> settings;

  /// The buttons, and the title over them.
  final ValueListenable<(BarFacts, PlayerHeading)> bar;

  /// Whether the clock counts down.
  final ValueListenable<bool> remaining;

  /// Whether the film stands still for want of data.
  final ValueListenable<bool> waits;
  final SeekBarController seekBar;

  /// What the mouse and the keys are at, and where on the seek bar the mouse is,
  /// in dp from the left of the window.
  final ValueListenable<OsdTouch> touch;
  final ValueListenable<double?> pointer;

  /// What has just changed, and the top of the volume in percent.
  final ValueListenable<PlayerSaid?> said;
  final int Function() maxVolume;

  /// What the viewer is asked.
  final FilmPrompts prompts;

  /// The film's window, whose own buttons take the top of it.
  final ValueListenable<WindowLooks> window;

  /// The card of the torrent that plays, while it is up.
  final ValueListenable<TorrentStats?> torrent;

  /// What the film waits for, such as its connection, and what the player says
  /// in passing.
  final ValueListenable<PlayerNotice?> notice;
  final ValueListenable<NfToast?> toast;

  /// Whether the options panel or the party's is open.
  final ValueListenable<bool> panelUp;

  /// The engine's figures, while they are up.
  final ValueListenable<PlayerStatsModel?> figures;

  /// What people who watch together have over the film. Null without a party in
  /// this app: then no layer is there for it.
  final ValueListenable<PartyGlimpse>? party;

  bool get _bars => mode.value != ChromeMode.hidden;

  /// The seek bar alone comes up without the title.
  bool get _titleUp => mode.value == ChromeMode.full;

  /// How far the subtitles are pushed up, as a part of the height that [look] has,
  /// and how far they keep off its sides, as parts of its width: clear of the
  /// bars, and of the panel or the card of the next episode.
  ({double lift, LinesAside aside}) clear(OsdLook look, AppLocalizations l10n) {
    if (!look.hasBars) return (lift: 0, aside: _besidePanel(look));
    final metrics = look.metrics;
    final PlayerMetrics(:window, :seekTarget) = metrics;
    final bars = _bars ? window.height - seekTarget.top : 0.0;
    if (panelUp.value) {
      return (lift: bars / window.height, aside: _besidePanel(look));
    }
    final card = switch (prompts.prompt) {
      UpNextPrompt() => corner(look, l10n),
      _ => null,
    };
    if (card == null) return (lift: bars / window.height, aside: noLinesAside);
    final beside = metrics.linesBeside(
      // The lines keep clear of it with their box too.
      card.inflate(boxReach(settings.value, window.height)),
      lines: SubtitleRoom.mpv(settings.value, window),
      bars: bars,
      // Nobody touches this window.
      discsUp: false,
    );
    return (
      lift: beside.bars / window.height,
      aside: (
        left: beside.left / window.width,
        right: beside.right / window.width,
      ),
    );
  }

  /// How far the subtitles keep off the side where the panel stands, as a part of
  /// the width that [look] has. The panel lies over what is beside the film first.
  /// Where it leaves no room to read them, they stay as they are.
  LinesAside _besidePanel(OsdLook look) {
    if (!panelUp.value) return noLinesAside;
    final PlayerMetrics(:device, :window) = look.metrics;
    final panel = PanelMetrics(device: device, window: look.screen);
    if (panel.fromBelow) return noLinesAside;
    // A letter is about half as wide as it is high.
    final letter =
        window.height / subtitleRelativeSize(settings.value.subtitleSize) / 2;
    final width = math.max(0.0, panel.size.width - look.beside);
    if (window.width - width < _fewestLetters * letter) return noLinesAside;
    final part = width / window.width;
    return look.mirrored ? (left: part, right: 0) : (left: 0, right: part);
  }

  /// With fewer in a line, a long subtitle takes half of the screen's height.
  static const _fewestLetters = 16;

  /// How [said] is drawn: nothing while there is nothing to tell.
  List<SaidLook> _saidIn(AppLocalizations l10n) => switch (said.value) {
    null => const [],
    final said => SaidLook.of(
      said,
      l10n: l10n,
      seekBar: seekBar.value,
      maxVolume: maxVolume(),
      bars: _bars,
    ),
  };

  /// [touch] as far as it is about the parts [ids].
  Listenable _touching(Set<String> ids) =>
      Selection(touch, () => touch.value.where(ids.contains));

  /// Where the buttons, the clock and the offer of another place stand.
  BarsLayout layout(OsdLook look, AppLocalizations l10n) => BarsLayout(
    look,
    facts: bar.value.$1,
    clock: seekBar.value.clock(l10n, remaining: remaining.value),
    l10n: l10n,
    hint: prompts.hint,
    corner: corner(look, l10n),
    dragged: prompts.dragged,
    focused: touch.value.focused,
  );

  /// What of the clock and of the prompts moves the buttons: a clock that only
  /// counts doesn't. What is offered beside it stands after what it says now.
  Object roomFor(AppLocalizations l10n) {
    final clock = seekBar.value.clock(l10n, remaining: remaining.value);
    return (
      clock.runtimeType,
      clock.widest,
      clock.widestShort,
      switch (clock) {
        FilmClock(:final time) when prompts.hint != null => time.length,
        _ => 0,
      },
    );
  }

  /// The button that is wider than the others, while the keys are at it.
  String? get _wide =>
      bar.value.$1.device == DeviceClass.tv ? touch.value.focused : null;

  /// Where that stands which asks something at the end of the seek bar: the chip
  /// that skips, or the card of the next episode. Nobody could see the pictures
  /// they look for a place by, so it goes while the thumb is dragged.
  Rect? corner(OsdLook look, AppLocalizations l10n) =>
      prompts.dragged || !look.hasBars
      ? null
      : switch (prompts.prompt) {
          final ChipPrompt prompt => _chip(look, prompt).place,
          final UpNextPrompt prompt => _card(look, prompt, l10n).place,
          EndedPrompt() || null => null,
        };

  SkipLayout _chip(OsdLook look, ChipPrompt prompt) =>
      SkipLayout(look, prompt, bars: _bars, subtitles: prompts.subtitles);

  UpNextLayout _card(
    OsdLook look,
    UpNextPrompt prompt,
    AppLocalizations l10n,
  ) => UpNextLayout(
    look,
    prompt,
    l10n,
    bars: _bars,
    left: prompts.countdown?.value,
  );
}

/// The player's controls on mpv's screen, for as long as a player is open.
final class OsdPlayer {
  OsdPlayer(
    EngineOsd osd,
    OsdFacts facts,
    OsdWords words, {
    required OsdPanel panel,
    required OsdDial dial,
    required OsdMenu menu,
    WindowCorner? corner,
    OsdPartyPanel? partyPanel,
    OsdPartyRoom? room,
    bool Function(OsdMotion motion)? moves,
    void Function(OsdEvent event)? onEvent,
  }) : _words = words {
    _host = OsdHost(
      osd,
      moves: moves ?? (_) => false,
      onEvent: onEvent ?? (_) {},
      beside: () => room?.taken ?? 0,
      look: (screen, scale, measure) => OsdLook.onScreen(
        screen,
        device: facts.bar.value.$1.device,
        scale: scale,
        measure: measure,
        scaler: _words.scaler,
        direction: _words.direction,
        top: facts.window.value.strip?.height ?? 0,
      ),
      views: {
        OsdLayer.lines: _Lines(facts, () => _words.l10n),
        OsdLayer.figures: _Figures(facts, () => _words.l10n),
        OsdLayer.scrims: _Scrims(facts),
        OsdLayer.title: _Title(facts, () => _words.l10n),
        OsdLayer.buttons: _Buttons(facts, () => _words.l10n),
        OsdLayer.times: _Times(facts, () => _words.l10n),
        OsdLayer.spinner: _Spinner(facts),
        OsdLayer.feedback: _Feedback(facts, () => _words.l10n),
        OsdLayer.prompts: _Prompts(facts, () => _words.l10n),
        if (facts.party case final party?)
          OsdLayer.party: _Party(facts, () => _words.l10n, party, room),
        OsdLayer.torrent: _Torrent(facts, () => _words.l10n),
        OsdLayer.notice: _Notice(facts, () => _words.l10n),
        OsdLayer.tip: _Tip(facts, () => _words.l10n, () => _words.back),
        if (room != null) ...{
          OsdLayer.partyRoom: room,
          OsdLayer.partyRoomWaits: room.waits,
        },
        OsdLayer.panel: panel,
        OsdLayer.panelWaits: panel.waits,
        if (partyPanel != null) ...{
          OsdLayer.partyPanel: partyPanel,
          OsdLayer.partyWaits: partyPanel.waits,
        },
        OsdLayer.dial: dial,
        OsdLayer.menu: menu,
        OsdLayer.toast: _Toast(facts, () => _words.l10n),
        OsdLayer.corner: ?corner,
      },
    );
  }

  late final OsdHost _host;

  /// How all of the screen is drawn now, and how the film's part of it is, or null
  /// while there is nothing on it.
  OsdLook? get screenLook => _host.screenLook;
  OsdLook? get look => _host.look;

  /// Draws all anew: somebody has come beside the film, or gone, or the window's
  /// own buttons have.
  void reshape() => _host.reshape();

  /// What shows now, for a test.
  Map<OsdLayer, OsdScene> get scenes => _host.scenes;

  OsdWords get words => _words;
  OsdWords _words;
  set words(OsdWords words) {
    if (words == _words) return;
    _words = words;
    _host.drawAll();
  }

  void dispose() => _host.dispose();
}

/// A part of the bars, which shows [_inMode] and changes with [of].
abstract base class _BarsView implements OsdMoves {
  _BarsView(this.facts, {List<Listenable> of = const []}) {
    news = OsdNews(
      always: [facts.mode],
      whileUp: of,
      isUp: () => _inMode(facts.mode.value),
    );
  }

  final OsdFacts facts;

  @override
  late final Listenable news;

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  @override
  OsdMotion get motion => OsdMotion.fade;

  @override
  OsdScene moved(OsdScene scene, double there) =>
      OsdScene([OsdGroup(scene.children, opacity: there)]);

  bool _inMode(ChromeMode mode) => mode == ChromeMode.full;

  @override
  OsdScene? scene(OsdLook look) =>
      _inMode(facts.mode.value) && look.hasBars ? _scene(look) : null;

  OsdScene _scene(OsdLook look);
}

final class _Scrims extends _BarsView {
  _Scrims(super.facts);

  @override
  bool _inMode(ChromeMode mode) => mode != ChromeMode.hidden;

  @override
  OsdScene _scene(OsdLook look) =>
      scrimsScene(look, title: facts.mode.value == ChromeMode.full);
}

final class _Title extends _BarsView {
  _Title(super.facts, this._l10n)
    : super(
        of: [
          Selection(facts.bar, () => facts.bar.value.$2),
          facts.prompts,
          facts._touching(_parts),
        ],
      );

  final AppLocalizations Function() _l10n;

  static final _parts = {PlayerStop.back.name};

  @override
  OsdScene _scene(OsdLook look) => titleScene(
    look,
    facts.bar.value.$2,
    touch: facts.touch.value,
    corner: facts.corner(look, _l10n()),
  );
}

final class _Buttons extends _BarsView {
  _Buttons(super.facts, this._l10n)
    : super(
        of: [
          Selection(facts.bar, () => facts.bar.value.$1),
          Selection(
            Listenable.merge([facts.seekBar, facts.remaining]),
            () => facts.roomFor(_l10n()),
          ),
          facts.prompts,
          facts._touching(_parts),
        ],
      );

  static final _parts = {
    for (final stop in PlayerStop.values)
      if (stop != PlayerStop.back && !_Times._parts.contains(stop.name))
        stop.name,
  };

  final AppLocalizations Function() _l10n;

  @override
  OsdScene _scene(OsdLook look) =>
      buttonsScene(look, facts.layout(look, _l10n()), touch: facts.touch.value);
}

final class _Times extends _BarsView {
  _Times(super.facts, this._l10n)
    : super(
        of: [
          // The clock stands beside the buttons, and goes where they leave it.
          Selection(facts.bar, () => facts.bar.value.$1),
          facts.seekBar,
          facts.remaining,
          facts.pointer,
          facts._touching(_parts),
          Selection(facts.touch, () => facts._wide),
        ],
      );

  static final _parts = {
    for (final stop in const [
      PlayerStop.seekBar,
      PlayerStop.clock,
      PlayerStop.goLive,
    ])
      stop.name,
  };

  final AppLocalizations Function() _l10n;

  @override
  bool _inMode(ChromeMode mode) => mode != ChromeMode.hidden;

  @override
  OsdScene _scene(OsdLook look) {
    final SeekBarModel bar = facts.seekBar.value;
    final l10n = _l10n();
    return timesScene(
      look,
      bar: bar,
      l10n: l10n,
      clock: bar.clock(l10n, remaining: facts.remaining.value),
      layout: facts.mode.value == ChromeMode.full
          ? facts.layout(look, l10n)
          : null,
      touch: facts.touch.value,
      pointer: facts.pointer.value,
    );
  }
}

final class _Spinner implements OsdView {
  _Spinner(this.facts);

  final OsdFacts facts;

  @override
  Listenable get news => facts.waits;

  /// As often as a layer is drawn at all.
  @override
  Duration? get beat => const Duration(milliseconds: 40);

  @override
  String? get barrier => null;

  @override
  OsdScene? scene(OsdLook look) {
    if (!facts.waits.value || !look.hasBars) return null;
    final turn = spinnerTurn.inMilliseconds;
    return spinnerScene(look, clock.now().millisecondsSinceEpoch % turn / turn);
  }
}

/// Something over the picture that comes and goes by itself, and shows whether
/// the bars are up or not.
abstract base class _OverView implements OsdView {
  const _OverView(this.facts, this._l10n);

  final OsdFacts facts;
  final AppLocalizations Function() _l10n;

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  @override
  OsdScene? scene(OsdLook look) => look.hasBars ? _scene(look) : null;

  OsdScene? _scene(OsdLook look);
}

/// The subtitles that the app draws. mpv draws its own, and those of a file as
/// soon as it has that: a playlist is the app's until its last part is here, and
/// for good where one of them never comes.
final class _Lines implements OsdView {
  _Lines(this.facts, this._l10n);

  final OsdFacts facts;
  final AppLocalizations Function() _l10n;

  @override
  late final Listenable news = OsdNews(
    always: [facts.lines],
    whileUp: [facts.mode, facts.settings, facts.panelUp, facts.prompts],
    isUp: () => facts.lines.value.isNotEmpty,
  );

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  /// Also where the screen has room for nothing else, as mpv does.
  @override
  OsdScene? scene(OsdLook look) {
    if (facts.lines.value.isEmpty) return null;
    final (:lift, :aside) = facts.clear(look, _l10n());
    return linesScene(
      look,
      facts.lines.value,
      facts.settings.value,
      lift: lift,
      aside: aside,
      top: facts._titleUp && look.hasBars ? look.metrics.titleBand.bottom : 0,
    );
  }
}

final class _Figures extends _OverView {
  _Figures(super.facts, super._l10n);

  @override
  Listenable get news => facts.figures;

  @override
  OsdScene? _scene(OsdLook look) => switch (facts.figures.value) {
    null => null,
    final figures => figuresScene(look, figures),
  };
}

final class _Feedback extends _OverView {
  _Feedback(super.facts, super._l10n);

  @override
  late final Listenable news = OsdNews(
    always: [facts.said],
    whileUp: [facts.mode],
    isUp: () => facts.said.value != null,
  );

  @override
  OsdScene? _scene(OsdLook look) {
    final said = facts._saidIn(_l10n());
    return said.isEmpty
        ? null
        : feedbackScene(look, said, titleUp: facts._titleUp);
  }
}

final class _Notice extends _OverView {
  _Notice(super.facts, super._l10n);

  @override
  late final Listenable news = OsdNews(
    always: [facts.notice],
    whileUp: [facts.mode, facts.said],
    isUp: () => facts.notice.value != null,
  );

  @override
  OsdScene? _scene(OsdLook look) {
    final notice = facts.notice.value;
    if (notice == null ||
        facts._saidIn(_l10n()).any((look) => look is SaidPill)) {
      return null;
    }
    return feedbackScene(look, [
      SaidPill.notice(notice, _l10n()),
    ], titleUp: facts._titleUp);
  }
}

final class _Toast extends _OverView {
  _Toast(super.facts, super._l10n);

  @override
  late final Listenable news = OsdNews(
    always: [facts.toast],
    whileUp: [facts.mode, facts.panelUp, facts.prompts],
    isUp: () => facts.toast.value != null,
  );

  @override
  OsdScene? _scene(OsdLook look) => switch (facts.toast.value) {
    null => null,
    final toast => toastScene(
      look,
      toast,
      mode: facts.mode.value,
      panelUp: facts.panelUp.value,
      corner: facts.corner(look, _l10n()),
    ),
  };
}

final class _Prompts extends _OverView implements OsdMoves {
  _Prompts(super.facts, super._l10n);

  /// Whether the chip was the last that showed. It comes and goes as the bars do;
  /// a card is there at once, in its place.
  bool _isChip = false;

  @override
  OsdMotion? get motion =>
      _isChip && !facts.prompts.dragged ? OsdMotion.fade : null;

  @override
  OsdScene moved(OsdScene scene, double there) =>
      OsdScene([OsdGroup(scene.children, opacity: there)]);

  @override
  late final Listenable news = OsdNews(
    always: [facts.prompts],
    whileUp: [
      facts.mode,
      Following(facts.prompts, () => facts.prompts.countdown),
      Selection(facts.touch, () => facts.touch.value.where(isOfPrompts)),
    ],
    isUp: () => facts.prompts.prompt != null,
  );

  @override
  OsdScene? _scene(OsdLook look) {
    final l10n = _l10n();
    final touch = facts.touch.value;
    final prompt = facts.prompts.prompt;
    if (prompt != null) _isChip = prompt is ChipPrompt;
    return switch (prompt) {
      final EndedPrompt prompt => endedScene(
        look,
        prompt,
        touch: touch,
        l10n: l10n,
      ),
      _ when facts.prompts.dragged => null,
      final ChipPrompt prompt => facts._chip(look, prompt).scene(touch),
      final UpNextPrompt prompt => facts._card(look, prompt, l10n).scene(touch),
      null => null,
    };
  }
}

/// What people who watch together say, and whom the film waits for. Their panel
/// says all that, and under the options nobody would see it. With the panel beside
/// the film the sign alone stays over it.
final class _Party extends _OverView {
  _Party(super.facts, super._l10n, this._party, this._room);

  final ValueListenable<PartyGlimpse> _party;
  final OsdPartyRoom? _room;

  @override
  late final Listenable news = OsdNews(
    always: [_party],
    whileUp: [
      facts.mode,
      facts.panelUp,
      facts.prompts,
      Selection(Listenable.merge([facts.notice, facts.said]), () => _isTaken),
      if (_room case final room?) Selection(room, () => room.isUp),
    ],
    isUp: () => !_party.value.isEmpty,
  );

  /// Whether the player itself says something at the top, which stays there.
  bool get _isTaken => facts.notice.value != null || facts.said.value != null;

  @override
  OsdScene? _scene(OsdLook look) {
    final said = _party.value;
    final glimpse = _room?.isUp ?? false
        ? PartyGlimpse(sign: said.sign, signFace: said.signFace)
        : said;
    if (glimpse.isEmpty || facts.panelUp.value) return null;
    return partyOverScene(
      look,
      glimpse,
      bars: facts._bars,
      titleUp: facts._titleUp,
      isTaken: _isTaken,
      chip: facts.corner(look, _l10n()),
    );
  }
}

final class _Torrent extends _OverView {
  _Torrent(super.facts, super._l10n);

  @override
  late final Listenable news = OsdNews(
    always: [facts.torrent],
    whileUp: [
      facts.mode,
      Selection(facts.notice, () => facts.notice.value != null),
    ],
    isUp: () => facts.torrent.value != null,
  );

  @override
  OsdScene? _scene(OsdLook look) => switch (facts.torrent.value) {
    final stats? => torrentScene(
      look,
      stats,
      _l10n(),
      discsUp: facts._titleUp,
      noticeUp: facts.notice.value != null,
    ),
    null => null,
  };
}

/// The name of a button beside it. In a TV's layout the one with the focus says it
/// itself.
final class _Tip extends _OverView {
  _Tip(super.facts, super._l10n, this._back);

  final String Function() _back;

  @override
  late final Listenable news = OsdNews(
    always: [Selection(facts.touch, () => facts.touch.value.named)],
    whileUp: [
      facts.mode,
      facts.prompts,
      Selection(facts.bar, () => facts.bar.value.$1),
    ],
    isUp: () => facts.touch.value.named != null,
  );

  @override
  OsdScene? _scene(OsdLook look) {
    final named = facts.touch.value.named;
    final l10n = _l10n();
    final stop = PlayerStop.values.asNameMap()[named];
    if (stop == null || facts.mode.value != ChromeMode.full) return null;
    if (stop == PlayerStop.back) {
      final place = backPlace(look);
      return place == null ? null : tipScene(look, _back(), place);
    }
    final layout = facts.layout(look, l10n);
    final BarsLayout(:bar, :places) = layout;
    if (stop == PlayerStop.goLive) {
      final clock = facts.seekBar.value.clock(l10n);
      return clock is LiveClock && clock.goLive != null
          ? tipScene(look, clock.goLive!, clockTarget(look, clock, layout))
          : null;
    }
    final button = [
      ...bar.start,
      ...bar.end,
    ].where((button) => button.id == stop).firstOrNull;
    return button == null || look.metrics.device == DeviceClass.tv
        ? null
        : tipScene(look, button.label, places.buttons[stop]!);
  }
}
