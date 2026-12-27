// Everything the player draws on mpv's screen, in English and in Arabic, with a
// usual title and with one of about 120 characters, in small and in wide windows:
// it stays in the window and in its box, nothing lies on anything else, what is
// too long ends in "…", and in Arabic all of it is mirrored but what follows the
// film.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfToast, NfToastKind;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineCapabilities, PlaybackStats, VideoFit;
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/osd/bars_scene.dart';
import 'package:skystream/features/player/presentation/osd/feedback_scene.dart';
import 'package:skystream/features/player/presentation/osd/figures_scene.dart';
import 'package:skystream/features/player/presentation/osd/osd_between.dart';
import 'package:skystream/features/player/presentation/osd/osd_dial.dart';
import 'package:skystream/features/player/presentation/osd/osd_focus.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_menu.dart';
import 'package:skystream/features/player/presentation/osd/osd_parts.dart';
import 'package:skystream/features/player/presentation/osd/prompts_scene.dart';
import 'package:skystream/features/player/presentation/osd/spinner_scene.dart';
import 'package:skystream/features/player/presentation/osd/tip_scene.dart';
import 'package:skystream/features/player/presentation/osd/toast_scene.dart';
import 'package:skystream/features/player/presentation/osd/torrent_scene.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_clock.dart';
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_messages.dart'
    show describePlayerNotice;
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stats.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/said_look.dart';
import 'package:skystream/features/player/presentation/view_models/torrent_stats.dart';
import 'package:skystream/features/player/presentation/view_models/value_dial.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/osd_corner.dart';
import 'osd_long_words.dart';

const _touch = OsdTouch();

/// What the window's own buttons keep clear, where the system has no title bar for
/// them.
final _strip = WindowStrip.windows.height;

/// The smallest window with the bars under those.
final _least = Size(least.width, least.height + _strip);

/// One picture: the scenes that are up together, the lowest first.
typedef _Scenes = List<OsdScene?> Function(
  OsdLook look,
  AppLocalizations l10n,
  String title,
);

BarFacts _facts(OsdLook look, String title, {bool live = false}) => BarFacts(
  device: look.metrics.device,
  engine: const EngineCapabilities(
    name: 'fake',
    maxRate: 4,
    videoFits: {VideoFit.fit, VideoFit.crop, VideoFit.stretch},
  ),
  hasPrevious: true,
  hasNext: true,
  live: live,
  torrent: true,
  torrentFiles: 4,
  canFullscreen: true,
  playing: true,
  rate: 1.25,
  subtitle: title,
);

SeekBarModel _bar(OsdLook look, {bool live = false}) => SeekBarModel(
  value: PlaybackValue(
    phase: PlaybackPhase.playing,
    position: const Duration(minutes: 72),
    duration: const Duration(hours: 2, minutes: 11),
    windowStart: live ? Duration.zero : null,
    windowFraction: live ? 0.6 : null,
  ),
  facts: SeekFacts(device: look.metrics.device, live: live),
  loaded: const [(0.5, 0.8)],
);

BarsLayout _layout(
  OsdLook look,
  AppLocalizations l10n,
  String title, {
  bool live = false,
  PlaceHint? hint,
  Rect? corner,
  String? focused,
}) => BarsLayout(
  look,
  facts: _facts(look, title, live: live),
  clock: _bar(look, live: live).clock(l10n, remaining: true),
  l10n: l10n,
  hint: hint,
  corner: corner,
  focused: focused,
);

/// The bars as they come up together.
List<OsdScene> _bars(
  OsdLook look,
  AppLocalizations l10n,
  String title, {
  bool live = false,
  double? pointer,
  PlaceHint? hint,
  Rect? corner,
  String? focused,
}) {
  final bar = _bar(look, live: live);
  final layout = _layout(
    look,
    l10n,
    title,
    live: live,
    hint: hint,
    corner: corner,
    focused: focused,
  );
  final touch = OsdTouch(focused: focused);
  return [
    scrimsScene(look, title: true),
    titleScene(look, (
      title: title,
      rest: '${l10n.playerSeasonEpisode(2, 4)} · $title',
    ), corner: corner),
    buttonsScene(look, layout, touch: touch),
    timesScene(
      look,
      bar: bar,
      l10n: l10n,
      clock: bar.clock(l10n, remaining: true),
      layout: layout,
      touch: touch,
      pointer: pointer,
    ),
  ];
}

OsdScene _said(
  OsdLook look,
  AppLocalizations l10n,
  PlayerSaid said, {
  required bool titleUp,
}) => feedbackScene(
  look,
  SaidLook.of(
    said,
    l10n: l10n,
    seekBar: _bar(look),
    maxVolume: 200,
    bars: false,
  ),
  titleUp: titleUp,
);

UpNextPrompt _next(AppLocalizations l10n, String title) => UpNextPrompt(
  title: title,
  number: l10n.playerSeasonEpisode(12, 104),
  length: l10n.playerRuntimeMinutes(148),
  rating: '8.1',
  about: '$title. $title.',
);

SkipPrompt _skip(String said) =>
    SkipPrompt(said: said, to: const Duration(seconds: 90));

TorrentStats _torrent(String title) => TorrentStats(
  name: title,
  speed: '1023.9 MB/s',
  peers: '1042 / 11380',
  amount: '1012.0 GB / 1023.2 GB',
  share: 0.34,
);

PlayerStatsModel _figures(AppLocalizations l10n, String title) =>
    PlayerStatsModel.of(
      PlaybackStats(
        route: 'mpv',
        videoDecoder: 'hevc (d3d11va-copy)',
        audioDecoder: 'eac3',
        hardwareVideo: true,
        videoBitrate: 84000000,
        audioBitrate: 640000,
        droppedFrames: 12,
        bufferedBytes: 380 << 20,
        extra: {
          'video-params': 'yuv420p10 bt.2020-ncl bt.2020 pq limited ' * 2,
          'media-title': title,
        },
      ),
      const PlaybackValue(
        buffered: Duration(seconds: 42),
        videoSize: Size(3840, 2160),
      ),
      l10n,
      framesPerSecond: 23.9,
    );

OsdScene? _menu(OsdLook look, AppLocalizations l10n, String title) {
  final layout = _layout(look, l10n, title);
  final anchor =
      layout.places.buttons[PlayerStop.more] ??
      layout.places.buttons.values.last;
  final menu = OsdMenu(onFilmKey: (_, _, _) {});
  unawaited(
    menu.open([
      for (final row in [...layout.bar.more, ...layout.bar.end])
        if (row.id != PlayerStop.more) row,
    ], anchor: (_) => anchor),
  );
  final scene = menu.scene(look);
  menu.dispose();
  return scene;
}

OsdScene? _dial(OsdLook look, AppLocalizations l10n, ValueDial? of) {
  final layout = _layout(look, l10n, 'Harbour Lights');
  final shown = ValueNotifier(of);
  final dial = OsdDial(l10n: () => l10n, onFilmKey: (_, _, _) {});
  unawaited(
    dial.open(
      PlayerDial(from: PlayerStop.speed, shown: shown, set: (_) async {}),
      device: look.metrics.device,
      anchor: (_) => layout.places.buttons.values.last,
      byKey: false,
    ),
  );
  final scene = dial.scene(look);
  dial.dispose();
  shown.dispose();
  return scene;
}

OsdScene _toast(
  OsdLook look,
  String said, {
  bool panel = false,
  ChromeMode mode = ChromeMode.hidden,
}) => toastScene(
  look,
  NfToast(said, kind: NfToastKind.error),
  mode: mode,
  panelUp: panel,
);

/// Everything that is drawn there, but for the options panel, which has a test of
/// its own, and the film's own lines, which go by mpv and not by the page.
final _all = <String, _Scenes>{
  'the bars': _bars,
  'the bars of a channel': (look, l10n, title) =>
      _bars(look, l10n, title, live: true),
  // The bars themselves come with the strip kept clear for these.
  "the bars and the window's own buttons": (look, l10n, title) => [
    ..._bars(look, l10n, title),
    cornerScene(look, l10n),
  ],
  "the bars and the window's own buttons under the mouse":
      (look, l10n, title) => [
        ..._bars(look, l10n, title),
        cornerScene(look, l10n, hovered: WindowButton.maximize),
      ],
  'the bars with the mouse on the line': (look, l10n, title) =>
      _bars(look, l10n, title, pointer: look.metrics.seekTrack.left + 1),
  // A TV's layout says it on the button.
  'the names of the buttons': (look, l10n, title) {
    final button = _layout(look, l10n, title).bar.end.first;
    return look.metrics.device == DeviceClass.tv
        ? _bars(look, l10n, title, focused: button.id.name)
        : [
            tipScene(
              look,
              button.label,
              _layout(look, l10n, title).places.buttons[button.id]!,
            ),
          ];
  },
  'the name of the subtitles': (look, l10n, title) {
    final stop = _layout(look, l10n, title).places.buttons.keys.last;
    return look.metrics.device == DeviceClass.tv
        ? _bars(look, l10n, title, focused: stop.name)
        : [
            tipScene(
              look,
              l10n.playerNameAndState(l10n.options, title),
              _layout(look, l10n, title).places.buttons[stop]!,
            ),
          ];
  },
  'the menu behind "More"': (look, l10n, title) => [_menu(look, l10n, title)],
  'the dial of the speed': (look, l10n, _) => [
    _dial(
      look,
      l10n,
      ValueDial.speed(l10n, rate: 1.25, minRate: 0.25, maxRate: 4),
    ),
  ],
  'the dial of the volume': (look, l10n, _) => [
    _dial(look, l10n, ValueDial.volume(l10n, level: 140, min: 0, max: 200)),
  ],
  'the figures': (look, l10n, title) => [
    figuresScene(look, _figures(l10n, title)),
  ],
  'what turns': (look, _, _) => [spinnerScene(look, 0.1)],
  'the chip': (look, l10n, title) => [
    SkipLayout(look, _skip(l10n.skipIntro), bars: false).scene(_touch),
  ],
  'the offer to begin again': (look, l10n, title) =>
      _bars(look, l10n, title, hint: StartOverHint(l10n.pausedAt('1:12:04'))),
  'the chip and the offer': (look, l10n, title) {
    final chip = SkipLayout(look, _skip(l10n.playerNextEpisode), bars: true);
    return [
      ..._bars(
        look,
        l10n,
        title,
        hint: GoOnHint(
          l10n.playerGoOnFrom('1:12:04'),
          does: l10n.playerGoOnFromOtherDevice('1:12:04'),
        ),
        corner: chip.place,
      ),
      chip.scene(_touch),
    ];
  },
  'the next episode': (look, l10n, title) => [
    UpNextLayout(
      look,
      _next(l10n, title),
      l10n,
      bars: false,
      left: 9,
    ).scene(_touch),
  ],
  'the next episode over the bars': (look, l10n, title) {
    final card = UpNextLayout(
      look,
      _next(l10n, title),
      l10n,
      bars: true,
      left: 9,
    );
    return [
      ..._bars(
        look,
        l10n,
        title,
        hint: StartOverHint(l10n.pausedAt('1:12:04')),
        corner: card.place,
      ),
      card.scene(_touch),
    ];
  },
  'the next episode that waits': (look, l10n, title) => [
    UpNextLayout(
      look,
      UpNextPrompt(title: title, counts: false),
      l10n,
      bars: false,
      left: null,
    ).scene(_touch),
  ],
  'the end': (look, l10n, title) => [
    endedScene(
      look,
      EndedPrompt(said: l10n.playerFinished(title)),
      touch: _touch,
      l10n: l10n,
    ),
  ],
  'the end of an episode': (look, l10n, title) => [
    endedScene(
      look,
      EndedPrompt(
        above: title,
        said: l10n.playerFinished(title),
        next: l10n.playEpisode(l10n.next, 12, 104),
      ),
      touch: _touch,
      l10n: l10n,
    ),
  ],
  'a track is on': (look, l10n, title) => [
    _said(look, l10n, SaidTrack(title, audio: false), titleUp: false),
  ],
  'a track is on, under the title': (look, l10n, title) => [
    ..._bars(look, l10n, title),
    _said(look, l10n, SaidTrack(title, audio: true), titleUp: true),
  ],
  'what the film waits for': (look, l10n, title) => [
    ..._bars(look, l10n, title),
    feedbackScene(look, [
      SaidPill.notice(const SourceRestoredNotice(), l10n),
    ], titleUp: true),
  ],
  'steps forward': (look, l10n, _) => [
    _said(look, l10n, const SaidSeek(Duration(seconds: 120)), titleUp: false),
  ],
  'the volume': (look, l10n, _) => [
    _said(look, l10n, const SaidVolume(130), titleUp: false),
  ],
  "the subtitles' delay": (look, l10n, _) => [
    _said(
      look,
      l10n,
      const SaidSubtitleDelay(Duration(milliseconds: -10050)),
      titleUp: false,
    ),
  ],
  'the torrent': (look, l10n, title) => [
    torrentScene(look, _torrent(title), l10n, discsUp: false, noticeUp: false),
  ],
  'a message': (look, l10n, title) => [_toast(look, title)],
  'a message over the bars': (look, l10n, title) => [
    ..._bars(look, l10n, title),
    _toast(
      look,
      describePlayerNotice(l10n, const SubtitlesNotLoadedNotice()),
      mode: ChromeMode.full,
    ),
  ],
  'a message beside the panel': (look, l10n, title) => [
    _toast(look, l10n.playerFinished(title), panel: true),
  ],
  'the line between two videos': (look, l10n, title) {
    final layout = BetweenLayout(look, '$title · 2160p');
    return [layout.scene(), layout.spinner(0.1)];
  },
};

/// The parts that may stand at one place in every language, and why.
bool Function(Shown part) _mayStayIn(String name, OsdLook look) {
  final seek = look.rect(look.metrics.seekTarget);
  // The line of the film, its thumb and the time over that follow the film.
  final film = Rect.fromLTRB(
    seek.left,
    seek.top - look.px(70),
    seek.right,
    seek.bottom,
  );
  // Those of a seek are on the side the film goes to, those of the volume where
  // the hand has them.
  final whole = name == 'steps forward' || name == 'the volume';
  return (part) => whole || film.contains(part.place.center);
}

/// Previous, Play and Next, which keep their order in every language: the group is
/// mirrored, and what is in it isn't (`BarPlaces`, with a test of its own).
bool Function(Shown part) _ofFilm(OsdLook look, AppLocalizations l10n) {
  final layout = _layout(look, l10n, 'Harbour Lights');
  final places = [
    for (final button in layout.bar.start)
      look.rect(layout.places.buttons[button.id]!),
  ];
  return (part) => places.any((place) => place.contains(part.place.center));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadAppTestFonts();
    await loadArabicForPictures();
    await OsdTextMeasurer.load();
  });
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  const languages = {'en': TextDirection.ltr, 'ar': TextDirection.rtl};

  /// Every scene in [windows], in both languages and with each title.
  void holds(
    String what,
    List<(Size, DeviceClass)> windows, {
    double text = 1,
    double scale = 1,
    Iterable<Words> words = Words.values,
    Set<String> but = const {},
  }) {
    for (final MapEntry(key: name, value: scenes) in _all.entries) {
      if (but.contains(name)) continue;
      test('$name $what', () {
        final faults = <String>{};
        for (final (window, device) in windows) {
          for (final MapEntry(key: language, value: direction)
              in languages.entries) {
            final look = lookFor(
              window,
              device: device,
              direction: direction,
              text: text,
              scale: scale,
              top: _strip,
            );
            for (final title in words) {
              final drawn = [
                ...scenes(
                  look,
                  lookupAppLocalizations(Locale(language)),
                  title.title,
                ).nonNulls,
              ];
              faults.addAll([
                for (final fault in [
                  // What the figures have no room for is cut off, as in the app: it
                  // is the engine's own, which comes last.
                  ...faultsOf(drawn, look, scrolls: name == 'the figures'),
                  for (final scene in drawn) ...missesOf(scene, look),
                ])
                  '${window.width.toInt()} x ${window.height.toInt()} '
                      '${device.name} $language ${title.name}: $fault',
              ]);
            }
          }
        }
        expect(faults.join('\n'), isEmpty);
      });
    }
  }

  // As in the tests beside this one, which hold it against the widgets: what is
  // said to be wrong here is wrong in the check.
  holds(
    'in a usual window',
    const [
      (Size(1440, 810), DeviceClass.desktop),
      (Size(960, 540), DeviceClass.tv),
    ],
    words: const [Words.usual],
  );
  holds('in a small window', const [(small, DeviceClass.desktop)]);
  holds('in a window in a corner of the screen', const [
    (Size(480, 270), DeviceClass.desktop),
  ]);
  // There is no room for two things at once there.
  holds(
    'in the smallest window',
    [(_least, DeviceClass.desktop)],
    but: const {
      'the bars of a channel',
      'the offer to begin again over the bars',
      'a track is on, under the title',
      'what the film waits for',
      'a message over the bars',
      'the torrent',
    },
  );
  holds('in a wide window', const [
    (wide, DeviceClass.desktop),
    (wider, DeviceClass.desktop),
  ]);
  holds('in a wide window that looks like a TV', const [
    (wide, DeviceClass.tv),
    (wider, DeviceClass.tv),
    (Size(1280, 720), DeviceClass.tv),
  ]);
  holds(
    'in a small window with letters twice as large',
    const [(small, DeviceClass.desktop)],
    text: 2,
    words: const [Words.usual, Words.latin, Words.arabic],
  );
  holds(
    'in a small window with a pixel and a half to a dp',
    const [(small, DeviceClass.desktop)],
    scale: 1.5,
    words: const [Words.usual, Words.latin, Words.arabic],
  );

  for (final MapEntry(key: name, value: scenes) in _all.entries) {
    test('$name is mirrored in Arabic', () {
      final faults = <String>{};
      for (final (window, device) in [
        (small, DeviceClass.desktop),
        (_least, DeviceClass.desktop),
        (wide, DeviceClass.desktop),
        (wide, DeviceClass.tv),
      ]) {
        for (final title in [Words.usual, Words.latin, Words.arabic]) {
          // The same words both ways, so only the side is another.
          final l10n = lookupAppLocalizations(const Locale('ar'));
          final [plain, mirrored] = [
            for (final direction in TextDirection.values.reversed)
              [
                ...scenes(
                  lookFor(
                    window,
                    device: device,
                    direction: direction,
                    top: _strip,
                  ),
                  l10n,
                  title.title,
                ).nonNulls,
              ],
          ];
          final look = lookFor(window, device: device, top: _strip);
          faults.addAll([
            for (final fault in unmirrored(
              plain,
              mirrored,
              look,
              mayStay: _mayStayIn(name, look),
              others: _ofFilm(look, l10n),
            ))
              '${window.width.toInt()} ${device.name} ${title.name}: $fault',
          ]);
        }
      }
      expect(faults.join('\n'), isEmpty);
    });
  }

  group('the keys go the way it looks', () {
    /// From each of [places] Left goes to one further left, if to any, and Right
    /// to one further right.
    void goes(
      OsdFocus focus,
      Map<PlayerStop, Rect> places, {
      required String reason,
    }) {
      var moved = 0;
      for (final from in places.keys) {
        for (final (key, way) in [(StopMove.left, -1), (StopMove.right, 1)]) {
          focus.returnTo(from);
          if (focus.at != from) continue;
          focus.move(key);
          final to = places[focus.at];
          if (to == null || focus.at == from) continue;
          // Under each other Left and Right go on to the one above and below.
          if ((to.center.dx - places[from]!.center.dx).abs() < 1) continue;
          moved++;
          expect(
            (to.center.dx - places[from]!.center.dx) * way,
            greaterThan(0),
            reason: '$reason: ${key.name} from ${from.name} to ${focus.at}',
          );
        }
      }
      if (places.values.map((it) => it.center.dx.round()).toSet().length > 1) {
        expect(moved, greaterThan(0), reason: reason);
      }
    }

    for (final MapEntry(key: language, value: direction) in languages.entries) {
      test('on the bars ($language)', () {
        final l10n = lookupAppLocalizations(Locale(language));
        for (final (window, device) in const [
          (small, DeviceClass.desktop),
          (wide, DeviceClass.desktop),
          (wide, DeviceClass.tv),
        ]) {
          final look = lookFor(window, device: device, direction: direction);
          final layout = _layout(look, l10n, 'Harbour Lights');
          final stop = _bar(look).clock(l10n).stopOn(device);
          final focus = OsdFocus(direction: () => direction)
            ..present(
              device: device,
              controls: true,
              rows: layout.bar.stops(clock: stop),
              seekable: true,
            );
          goes(focus, {
            ...layout.places.buttons,
            ?stop: layout.places.clock,
          }, reason: '$window ${device.name}');
          focus.dispose();
        }
      });

      test('on the cards ($language)', () {
        final l10n = lookupAppLocalizations(Locale(language));
        for (final (window, device) in const [
          (small, DeviceClass.desktop),
          (wide, DeviceClass.desktop),
          (wide, DeviceClass.tv),
        ]) {
          final look = lookFor(window, device: device, direction: direction);
          for (final title in [Words.usual, Words.latin]) {
            final next = _next(l10n, title.title);
            final ended = EndedPrompt(said: l10n.playerFinished(title.title));
            for (final (prompt, scene) in [
              (
                next as PlayerPrompt,
                UpNextLayout(
                  look,
                  next,
                  l10n,
                  bars: false,
                  left: 3,
                ).scene(_touch),
              ),
              (ended, endedScene(look, ended, touch: _touch, l10n: l10n)),
            ]) {
              final focus = OsdFocus(direction: () => direction)
                ..present(
                  device: device,
                  controls: false,
                  answers: prompt.answers,
                );
              goes(focus, {
                for (final it in shownIn([scene], look.measure))
                  for (final stop in prompt.answers)
                    if (it.part.id == stop.name) stop: it.place,
              }, reason: '$window ${device.name} $prompt');
              focus.dispose();
            }
          }
        }
      });
    }
  });

  test(
    'the clock and the figures run from left to right in every language',
    () {
      final l10n = lookupAppLocalizations(const Locale('ar'));
      final look = lookFor(small, direction: TextDirection.rtl);
      String read(OsdScene? scene, String has) => seenOf(
        shownIn([scene!], look.measure)
            .map((it) => it.part)
            .whereType<OsdText>()
            .firstWhere((text) => wholeOf(text).contains(has)),
        look.measure,
      ).toString();
      expect(
        read(_bars(look, l10n, 'Harbour').last, '2:11:00'),
        '-59:00/2:11:00 | none',
      );
      final live = _bars(look, l10n, 'Harbour', live: true).last;
      expect(PlayerClock.direction, TextDirection.ltr);
      expect(read(live, '−'), '−52:24 | none');
      final torrent = torrentScene(
        look,
        _torrent('Harbour'),
        l10n,
        discsUp: false,
        noticeUp: false,
      );
      expect(read(torrent, 'MB/s'), '1023.9MB/s | none');
      expect(read(torrent, '11380'), '1042/11380 | none');
      expect(read(torrent, 'GB'), '1012.0GB/1023.2GB | none');
      expect(read(torrent, '%'), '34% | none');
      final figures = figuresScene(look, _figures(l10n, 'Harbour'));
      expect(read(figures, 'kbit'), 'eac3·640kbit/s | none');
      expect(
        read(
          _said(
            look,
            l10n,
            const SaidSeek(Duration(seconds: -10)),
            titleUp: false,
          ),
          '10',
        ),
        '10s | none',
      );
    },
  );
}
