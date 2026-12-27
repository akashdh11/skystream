// The player's row of buttons as a person sees it: which buttons a device has
// for a film, a series, a live channel and a torrent, what each is called, and
// which are behind "More" when the window is too narrow.
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_clock.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const _threeSizes = {VideoFit.fit, VideoFit.crop, VideoFit.stretch};

const _android = EngineCapabilities(
  name: 'Android',
  minRate: 0.25,
  maxRate: 4,
  videoFits: _threeSizes,
);
const _apple = EngineCapabilities(
  name: 'Apple',
  minRate: 0.5,
  maxRate: 2,
  videoFits: _threeSizes,
  pip: true,
);
const _mpv = EngineCapabilities(
  name: 'mpv',
  minRate: 0.25,
  maxRate: 4,
  videoFits: {..._threeSizes, VideoFit.original},
);

/// Each device with a film on, nothing before or after it.
const _phone = BarFacts(
  device: DeviceClass.phone,
  engine: _android,
  devicePip: true,
  canRotate: true,
);
const _ipad = BarFacts(device: DeviceClass.tablet, engine: _apple);
const _windows = BarFacts(
  device: DeviceClass.desktop,
  engine: _mpv,
  canFullscreen: true,
);
const _tv = BarFacts(device: DeviceClass.tv, engine: _android);

/// [facts] with something else on. What isn't given stays.
BarFacts _with(
  BarFacts facts, {
  EngineCapabilities? engine,
  BarSwitches? switches,
  bool series = false,
  bool live = false,
  bool torrent = false,
  int torrentFiles = 0,
  bool? devicePip,
  bool? canRotate,
  bool? canFullscreen,
  bool? canLock,
}) => BarFacts(
  device: facts.device,
  engine: engine ?? facts.engine,
  switches: switches ?? facts.switches,
  hasPrevious: series,
  hasNext: series,
  live: live,
  torrent: torrent,
  torrentFiles: torrentFiles,
  devicePip: devicePip ?? facts.devicePip,
  canRotate: canRotate ?? facts.canRotate,
  canFullscreen: canFullscreen ?? facts.canFullscreen,
  canLock: canLock ?? facts.canLock,
);

/// Every button the device can have at once: an episode in the middle of a
/// season that is one torrent.
BarFacts _full(BarFacts facts, {BarSwitches? switches}) => _with(
  facts,
  switches: switches,
  series: true,
  torrent: true,
  torrentFiles: 8,
);

final AppLocalizations _en = lookupAppLocalizations(const Locale('en'));

String _names(List<BarButton> buttons) =>
    buttons.map((button) => button.id.name).join(' ');

/// The bar as one line: "before the clock | after it".
String _bar(BarFacts facts) {
  final bar = PlayerBar.of(facts, _en);
  return '${_names(bar.start)} | ${_names(bar.end)}'.trim();
}

/// The bar as it fits, and what is behind "More": "… | … > …".
String _shown(FittedBar bar) =>
    '${_names(bar.start)} | ${_names(bar.end)} > ${_names(bar.more)}'.trim();

Set<PlayerStop> _all(FittedBar bar) => {
  for (final button in [...bar.start, ...bar.end, ...bar.more]) button.id,
};

BarButton _button(PlayerStop id, BarFacts facts, [AppLocalizations? l10n]) {
  final bar = PlayerBar.of(facts, l10n ?? _en);
  return [...bar.start, ...bar.end].singleWhere((button) => button.id == id);
}

/// How wide the clock's pill of a film of 1:52:10 is, in the font it is drawn
/// with.
double _clockWidth(PlayerMetrics metrics) {
  final clock = FilmClock(
    position: const Duration(minutes: 31, seconds: 4),
    length: const Duration(hours: 1, minutes: 52, seconds: 10),
  );
  final painter = TextPainter(
    text: TextSpan(text: clock.widest, style: metrics.clock),
    textDirection: TextDirection.ltr,
    textScaler: metrics.textScaler,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width + 2 * metrics.clockInset;
}

FittedBar _fit(
  BarFacts facts,
  Size window, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final metrics = PlayerMetrics(
    device: facts.device,
    window: window,
    textScaler: textScaler,
  );
  return fitBar(
    metrics.rows.first.width,
    PlayerBar.of(facts, _en),
    metrics: metrics,
    clockWidth: _clockWidth(metrics),
  );
}

void main() {
  // The font is read through it.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('packages/nightfall/Instrument Sans')
      ..addFont(
        rootBundle.load('packages/nightfall/fonts/InstrumentSans-Bold.ttf'),
      );
    await font.load();
  });

  group('the buttons there are:', () {
    final table = <String, (BarFacts, String)>{
      'phone, film': (_phone, '| options volume speed lock pip rotate resize'),
      'phone, series': (
        _with(_phone, series: true),
        'previous next | options volume speed lock pip rotate resize',
      ),
      'phone, live': (
        _with(_phone, live: true),
        '| options volume lock pip rotate resize',
      ),
      'phone, torrent': (
        _with(_phone, torrent: true, torrentFiles: 3),
        '| options volume torrentFiles speed lock pip torrentStats rotate '
            'resize',
      ),
      'tablet, film': (_ipad, '| options volume speed lock pip resize'),
      'tablet, series': (
        _with(_ipad, series: true),
        'previous next | options volume speed lock pip resize',
      ),
      'tablet, live': (
        _with(_ipad, live: true),
        '| options volume lock pip resize',
      ),
      'tablet, torrent': (
        _with(_ipad, torrent: true, torrentFiles: 3),
        '| options volume torrentFiles speed lock pip torrentStats resize',
      ),
      'desktop, film': (
        _windows,
        'playPause | options volume speed resize fullscreen',
      ),
      'desktop, series': (
        _with(_windows, series: true),
        'playPause previous next | options volume speed resize fullscreen',
      ),
      'desktop, live': (
        _with(_windows, live: true),
        'playPause | options volume resize fullscreen',
      ),
      'desktop, torrent': (
        _with(_windows, torrent: true, torrentFiles: 3),
        'playPause | options volume torrentFiles speed torrentStats resize '
            'fullscreen',
      ),
      'TV, film': (_tv, 'playPause | options volume speed resize'),
      'TV, series': (
        _with(_tv, series: true),
        'playPause previous next | options volume speed resize',
      ),
      'TV, live': (_with(_tv, live: true), 'playPause | options volume resize'),
      'TV, torrent': (
        _with(_tv, torrent: true, torrentFiles: 3),
        'playPause | options volume torrentFiles speed torrentStats resize',
      ),
      '"Full screen mode" on a Mac is the TV\'s bar, with the way out of it': (
        _with(_tv, engine: _apple, canFullscreen: true),
        'playPause | options volume speed resize fullscreen',
      ),
      'a tablet that turns with a button': (
        _with(_ipad, canRotate: true),
        '| options volume speed lock pip rotate resize',
      ),
      'a phone without picture-in-picture': (
        _with(_phone, devicePip: false),
        '| options volume speed lock rotate resize',
      ),
      'a device that is not known yet: a phone, but for its lock': (
        _with(_phone, canLock: false),
        '| options volume speed pip rotate resize',
      ),
      'a TV that could do picture-in-picture': (
        _with(_tv, devicePip: true),
        'playPause | options volume speed resize',
      ),
      'a torrent of one video has no list of files': (
        _with(_tv, torrent: true, torrentFiles: 1),
        'playPause | options volume speed torrentStats resize',
      ),
      'an engine with one speed and one picture size': (
        _with(_tv, engine: const EngineCapabilities(name: 'plain')),
        'playPause | options volume',
      ),
      'the original size is never offered, so it makes no second one': (
        _with(
          _tv,
          engine: const EngineCapabilities(
            name: 'two',
            videoFits: {VideoFit.fit, VideoFit.original},
          ),
        ),
        'playPause | options volume',
      ),
    };
    table.forEach((name, row) {
      test(name, () => expect(_bar(row.$1), row.$2));
    });

    test('the first episode has no Previous, the last no Next', () {
      const first = BarFacts(
        device: DeviceClass.tv,
        engine: _android,
        hasNext: true,
      );
      const last = BarFacts(
        device: DeviceClass.tv,
        engine: _android,
        hasPrevious: true,
      );
      expect(_bar(first), 'playPause next | options volume speed resize');
      expect(_bar(last), 'playPause previous | options volume speed resize');
    });
  });

  group('switched off in Settings, a button is gone, from "More" too:', () {
    final table = <String, (BarSwitches, Set<PlayerStop>)>{
      'Previous and Next': (
        const BarSwitches(episodes: false),
        {PlayerStop.previous, PlayerStop.next},
      ),
      'Volume': (const BarSwitches(volume: false), {PlayerStop.volume}),
      'Speed': (const BarSwitches(speed: false), {PlayerStop.speed}),
      'Picture-in-picture': (const BarSwitches(pip: false), {PlayerStop.pip}),
      'Rotate': (const BarSwitches(rotate: false), {PlayerStop.rotate}),
      'Resize': (const BarSwitches(resize: false), {PlayerStop.resize}),
    };
    table.forEach((name, row) {
      final (switches, gone) = row;
      test(name, () {
        const wide = Size(1200, 540);
        // So narrow that all that can go is behind "More".
        const narrow = Size(300, 200);
        for (final window in [wide, narrow]) {
          final on = _fit(_full(_phone), window);
          final off = _fit(_full(_phone, switches: switches), window);
          final where = window == wide ? [...on.start, ...on.end] : on.more;
          expect(where.map((button) => button.id), containsAll(gone));
          expect(_all(off), _all(on).difference(gone));
        }
      });
    });

    test('but a TV keeps its Volume button', () {
      expect(
        _bar(_with(_tv, switches: const BarSwitches(volume: false))),
        'playPause | options volume speed resize',
      );
    });
  });

  group('a button is called', () {
    BarFacts tv({
      bool playing = false,
      bool muted = false,
      double rate = 1,
      VideoFit fit = VideoFit.fit,
      String? subtitle,
    }) => BarFacts(
      device: DeviceClass.tv,
      engine: _mpv,
      playing: playing,
      muted: muted,
      rate: rate,
      fit: fit,
      subtitle: subtitle,
    );

    final table = <String, (PlayerStop, BarFacts, BarIcon)>{
      'Play': (PlayerStop.playPause, tv(), BarIcon.play),
      'Pause': (PlayerStop.playPause, tv(playing: true), BarIcon.pause),
      'Volume': (PlayerStop.volume, tv(), BarIcon.volume),
      'Volume: Off': (PlayerStop.volume, tv(muted: true), BarIcon.volumeOff),
      'Speed: 1x': (PlayerStop.speed, tv(), BarIcon.speed),
      'Speed: 1.25x': (PlayerStop.speed, tv(rate: 1.25), BarIcon.speed),
      'Speed: 1.5x': (PlayerStop.speed, tv(rate: 1.5), BarIcon.speed),
      'Speed: 0.9x': (PlayerStop.speed, tv(rate: 0.9), BarIcon.speed),
      'Resize: Fit': (PlayerStop.resize, tv(), BarIcon.resize),
      'Resize: Zoom': (
        PlayerStop.resize,
        tv(fit: VideoFit.crop),
        BarIcon.resize,
      ),
      'Resize: Stretch': (
        PlayerStop.resize,
        tv(fit: VideoFit.stretch),
        BarIcon.resize,
      ),
      'Options': (PlayerStop.options, tv(), BarIcon.options),
      'Options, subtitles: Off': (
        PlayerStop.options,
        tv(subtitle: 'Off'),
        BarIcon.options,
      ),
      'Options, subtitles: English': (
        PlayerStop.options,
        tv(subtitle: 'English'),
        BarIcon.options,
      ),
      'Fullscreen': (PlayerStop.fullscreen, _windows, BarIcon.fullscreen),
      'Windowed': (
        PlayerStop.fullscreen,
        const BarFacts(
          device: DeviceClass.desktop,
          engine: _mpv,
          canFullscreen: true,
          fullscreen: true,
        ),
        BarIcon.exitFullscreen,
      ),
    };
    table.forEach((name, row) {
      final (id, facts, icon) = row;
      test(name, () {
        final button = _button(id, facts);
        expect(button.label, name);
        expect(button.icon, icon);
      });
    });

    test('what it is in Hindi and Kannada too', () {
      final facts = tv(rate: 1.25, fit: VideoFit.crop, subtitle: 'English');
      List<String> says(String language) {
        final l10n = lookupAppLocalizations(Locale(language));
        return [
          for (final id in [
            PlayerStop.options,
            PlayerStop.speed,
            PlayerStop.resize,
          ])
            _button(id, facts, l10n).label,
        ];
      }

      expect(says('hi'), [
        'विकल्प, उपशीर्षक: English',
        'गति: 1.25x',
        'आकार बदलें: ज़ूम',
      ]);
      expect(says('kn'), [
        'ಆಯ್ಕೆಗಳು, ಉಪಶೀರ್ಷಿಕೆಗಳು: English',
        'ವೇಗ: 1.25x',
        'ಮರುಗಾತ್ರಗೊಳಿಸಿ: ಜೂಮ್',
      ]);
    });

    test('something, whichever it is, and no two the same', () {
      for (final device in [_phone, _ipad, _windows, _tv]) {
        final bar = PlayerBar.of(_full(device), _en);
        final buttons = [...bar.start, ...bar.end, bar.moreButton];
        final labels = buttons.map((button) => button.label).toSet();
        expect(labels, hasLength(buttons.length));
        expect(labels, isNot(contains('')));
        expect(
          buttons.map((button) => button.icon).toSet(),
          hasLength(buttons.length),
        );
      }
    });
  });

  group('drawn as on, and read out as a switch:', () {
    (Set<PlayerStop>, Map<PlayerStop, bool>) states({
      double rate = 1,
      bool statsShown = false,
      bool rotationHeld = false,
    }) {
      final bar = PlayerBar.of(
        BarFacts(
          device: DeviceClass.phone,
          engine: _android,
          torrent: true,
          canRotate: true,
          rate: rate,
          statsShown: statsShown,
          rotationHeld: rotationHeld,
        ),
        _en,
      );
      final buttons = [...bar.start, ...bar.end];
      return (
        {
          for (final button in buttons)
            if (button.on) button.id,
        },
        {for (final button in buttons) button.id: ?button.held},
      );
    }

    test('nothing, as a film starts', () {
      final (on, held) = states();
      expect(on, isEmpty);
      expect(held, {PlayerStop.torrentStats: false, PlayerStop.rotate: false});
    });

    test('Speed off 1x, which is no switch', () {
      final (on, held) = states(rate: 1.25);
      expect(on, {PlayerStop.speed});
      expect(held.keys, isNot(contains(PlayerStop.speed)));
    });

    test('the people while they watch together, first of the end', () {
      PlayerBar bar({bool? party}) => PlayerBar.of(
        BarFacts(device: DeviceClass.phone, engine: _android, party: party),
        _en,
      );
      expect(bar().button(PlayerStop.people), isNull);
      expect(bar(party: false).end.first.id, PlayerStop.people);
      expect(bar(party: false).end.first.on, isFalse);
      expect(bar(party: true).end.first.on, isTrue);
    });

    test('a speed that reads 1x is not on', () {
      // Seven presses of "faster by 0.1" from 0.3 stop a hair short of 1.
      final rate = List.filled(7, 0.1).fold(0.3, (sum, step) => sum + step);
      expect(rate, isNot(1));
      expect(states(rate: rate).$1, isEmpty);
    });

    test('Torrent stats while the card shows', () {
      final (on, held) = states(statsShown: true);
      expect(on, {PlayerStop.torrentStats});
      expect(held[PlayerStop.torrentStats], isTrue);
    });

    test('Rotate while it holds the picture', () {
      final (on, held) = states(rotationHeld: true);
      expect(on, {PlayerStop.rotate});
      expect(held[PlayerStop.rotate], isTrue);
    });
  });

  group('what fits', () {
    final table = <String, (BarFacts, Size, String)>{
      'upright phone of 360 dp, film': (
        _phone,
        const Size(360, 780),
        '| options volume speed lock pip rotate resize >',
      ),
      'upright phone of 360 dp, all there is': (
        _full(_phone),
        const Size(360, 780),
        'previous next | options volume torrentFiles speed lock pip more '
            '> torrentStats rotate resize',
      ),
      'phone of 640 dp on its side, series': (
        _with(_phone, series: true),
        const Size(640, 360),
        'previous next | options volume speed lock pip rotate resize >',
      ),
      'phone of 640 dp on its side, all there is': (
        _full(_phone),
        const Size(640, 360),
        'previous next | options volume torrentFiles speed lock pip more '
            '> torrentStats rotate resize',
      ),
      'phone of 667 dp on its side, all there is': (
        _full(_phone),
        const Size(667, 375),
        'previous next | options volume torrentFiles speed lock pip rotate '
            'more > torrentStats resize',
      ),
      'phone of 844 dp on its side, all there is': (
        _full(_phone),
        const Size(844, 390),
        'previous next | options volume torrentFiles speed lock pip '
            'torrentStats rotate resize >',
      ),
      'tablet of 1194 dp, all there is': (
        _full(_ipad),
        const Size(1194, 834),
        'previous next | options volume torrentFiles speed lock pip '
            'torrentStats resize >',
      ),
      'desktop window of 360 dp, film': (
        _windows,
        const Size(360, 480),
        'playPause | options more fullscreen > volume speed resize',
      ),
      'desktop window of 360 dp, all there is': (
        _full(_windows),
        const Size(360, 480),
        'playPause | options more fullscreen > previous next volume '
            'torrentFiles speed torrentStats resize',
      ),
      'desktop window of 480 dp, all there is': (
        _full(_windows),
        const Size(480, 480),
        'playPause previous next | options more fullscreen > volume '
            'torrentFiles speed torrentStats resize',
      ),
      'desktop window of 640 dp, all there is': (
        _full(_windows),
        const Size(640, 480),
        'playPause previous next | options volume torrentFiles speed more '
            'fullscreen > torrentStats resize',
      ),
      'desktop window of 667 dp, all there is': (
        _full(_windows),
        const Size(667, 480),
        'playPause previous next | options volume torrentFiles speed more '
            'fullscreen > torrentStats resize',
      ),
      'desktop window of 844 dp, all there is': (
        _full(_windows),
        const Size(844, 480),
        'playPause previous next | options volume torrentFiles speed '
            'torrentStats resize fullscreen >',
      ),
      'TV, all there is': (
        _full(_tv),
        const Size(960, 540),
        'playPause previous next | options volume torrentFiles speed '
            'torrentStats resize >',
      ),
    };
    table.forEach((name, row) {
      final (facts, window, bar) = row;
      test(name, () => expect(_shown(_fit(facts, window)), bar));
    });

    // Every width where the bar changes: what fits from there on, and one dp
    // below it what is next.
    const clock = 110.0;
    // A pill is 4 dp longer at both ends than the boxes on it, and between two
    // there are 8 dp. One button alone is on a disc: 36 dp on a phone, else 40.
    const two = 2 * 48 + 8, three = 3 * 48 + 8;
    const oneRow = Size(900, 360);
    final steps = <String, (BarFacts, List<(double, String)>)>{
      'on a phone': (
        _full(_phone),
        [
          (
            two + 8 + clock + 8 + 9 * 48 + 8,
            'previous next | options volume torrentFiles speed lock pip '
                'torrentStats rotate resize >',
          ),
          (
            two + 8 + clock + 8 + 8 * 48 + 8,
            'previous next | options volume torrentFiles speed lock pip '
                'rotate more > torrentStats resize',
          ),
          (
            two + 8 + clock + 8 + 7 * 48 + 8,
            'previous next | options volume torrentFiles speed lock pip more '
                '> torrentStats rotate resize',
          ),
          (
            two + 8 + clock + 8 + 6 * 48 + 8,
            'previous next | options torrentFiles speed lock pip more '
                '> volume torrentStats rotate resize',
          ),
          (
            two + 8 + clock + 8 + 5 * 48 + 8,
            'previous next | options torrentFiles speed lock more '
                '> volume pip torrentStats rotate resize',
          ),
          (
            two + 8 + clock + 8 + 4 * 48 + 8,
            'previous next | options torrentFiles lock more '
                '> volume speed pip torrentStats rotate resize',
          ),
          (
            two + 8 + clock + 8 + 3 * 48 + 8,
            'previous next | options lock more '
                '> volume torrentFiles speed pip torrentStats rotate resize',
          ),
          (
            36 + 8 + clock + 8 + 3 * 48 + 8,
            'next | options lock more > previous volume torrentFiles speed '
                'pip torrentStats rotate resize',
          ),
          (
            // The clock comes first now.
            clock + 8 + 3 * 48 + 8,
            '| options lock more > previous next volume torrentFiles speed '
                'pip torrentStats rotate resize',
          ),
        ],
      ),
      'on a desktop': (
        _with(_windows, series: true),
        [
          (
            three + 8 + clock + 8 + 5 * 48 + 8,
            'playPause previous next | options volume speed resize fullscreen >',
          ),
          (
            three + 8 + clock + 8 + 4 * 48 + 8,
            'playPause previous next | options speed more fullscreen '
                '> volume resize',
          ),
          (
            three + 8 + clock + 8 + 3 * 48 + 8,
            'playPause previous next | options more fullscreen '
                '> volume speed resize',
          ),
          (
            two + 8 + clock + 8 + 3 * 48 + 8,
            'playPause next | options more fullscreen '
                '> previous volume speed resize',
          ),
          (
            40 + 8 + clock + 8 + 3 * 48 + 8,
            'playPause | options more fullscreen '
                '> previous next volume speed resize',
          ),
        ],
      ),
    };
    steps.forEach((name, row) {
      final (facts, widths) = row;
      test('from each width on, and one dp below it, $name', () {
        final bar = PlayerBar.of(facts, _en);
        String at(double width) => _shown(
          fitBar(
            width,
            bar,
            metrics: PlayerMetrics(device: facts.device, window: oneRow),
            clockWidth: clock,
          ),
        );
        for (final (index, (width, shown)) in widths.indexed) {
          expect(at(width), shown, reason: 'from $width dp on');
          // Below the narrowest nothing is left to go.
          final next = widths.elementAtOrNull(index + 1)?.$2 ?? shown;
          expect(at(width - 1), next, reason: 'at ${width - 1} dp');
        }
      });
    });

    test('is never less when the window is pulled wider', () {
      for (final device in [_phone, _ipad, _windows, _tv]) {
        for (final facts in [_with(device, series: true), _full(device)]) {
          final bar = PlayerBar.of(facts, _en);
          var before = bar.start.length + bar.end.length;
          for (var width = 340.0; width < 1300; width++) {
            final metrics = PlayerMetrics(
              device: facts.device,
              window: Size(width, 339),
            );
            final behind = fitBar(
              metrics.rows.single.width,
              bar,
              metrics: metrics,
              clockWidth: clock,
            ).more.length;
            expect(
              behind,
              lessThanOrEqualTo(before),
              reason: '${facts.device.name}, a window of $width dp',
            );
            before = behind;
          }
          expect(before, 0, reason: 'all of it fits in the end');
        }
      }
    });

    test('is never less in a wider row, and no gap could take one more', () {
      for (final device in [_phone, _ipad, _windows, _tv]) {
        for (final facts in [
          device,
          _with(device, series: true),
          _with(device, live: true),
          _full(device),
        ]) {
          final metrics = PlayerMetrics(device: facts.device, window: oneRow);
          final bar = PlayerBar.of(facts, _en);
          final there = [...bar.start, ...bar.end];
          var before = there.length;
          for (var width = 0.0; width < 1200; width++) {
            final fitted = fitBar(
              width,
              bar,
              metrics: metrics,
              clockWidth: clock,
            );
            final reason = '${facts.device.name}, $width dp: ${_shown(fitted)}';
            final onBar = [...fitted.start, ...fitted.end];
            final more = onBar.where((b) => b.id == PlayerStop.more).length;

            // Each button is in one place, and "More" is there with something
            // in it: two at least, or the one could have stood in its place.
            expect(
              [...onBar, ...fitted.more]..remove(bar.moreButton),
              unorderedEquals(there),
              reason: reason,
            );
            expect(more, fitted.more.isEmpty ? 0 : 1, reason: reason);
            expect(fitted.more, hasLength(isNot(1)), reason: reason);
            expect(fitted.more.length, lessThanOrEqualTo(before));
            before = fitted.more.length;

            double ground(int count) =>
                count * metrics.button + 2 * metrics.groundOver(count);
            final startCount = fitted.start.length;
            final needed =
                (startCount == 0 ? 0 : ground(startCount) + metrics.groupGap) +
                clock +
                metrics.groupGap +
                ground(fitted.end.length);
            final canGo = onBar.any(
              (b) => !const {
                PlayerStop.playPause,
                PlayerStop.options,
                PlayerStop.lock,
                PlayerStop.more,
                PlayerStop.fullscreen,
              }.contains(b.id),
            );
            // It is never wider than its row while anything can still go.
            if (canGo) {
              expect(needed, lessThanOrEqualTo(width), reason: reason);
            }
            if (more == 1 && needed <= width) {
              // The second one before the clock makes a pill of the first's disc.
              final most = startCount == 1
                  ? ground(2) - ground(1)
                  : metrics.button;
              expect(width - needed, lessThan(most), reason: reason);
            }
          }
          expect(before, 0, reason: 'all of it fits in the end');
        }
      }
    });

    test('in the two rows of an upright phone, each by itself', () {
      const metrics = PlayerMetrics(
        device: DeviceClass.phone,
        window: Size(320, 568),
      );
      final bar = PlayerBar.of(_full(_phone), _en);
      String at(double width, double clock) {
        final fitted = fitBar(width, bar, metrics: metrics, clockWidth: clock);
        expect(fitted.twoRows, isTrue);
        return _shown(fitted);
      }

      // Six of nine in the second row, and one dp less. The boxes of the first and
      // the last may reach 6 dp out of the pill there: nobody sees them.
      expect(
        at(6 * 48 - 12, clock),
        'previous next | options torrentFiles speed lock pip more '
        '> volume torrentStats rotate resize',
      );
      expect(
        at(6 * 48 - 13, clock),
        'previous next | options torrentFiles speed lock more '
        '> volume pip torrentStats rotate resize',
      );
      // A clock in very large type pushes Previous out of the first row. The
      // second row only makes room for "More".
      expect(
        at(9 * 48, 9 * 48 - two - 8),
        'previous next | options volume torrentFiles speed lock pip '
        'torrentStats rotate resize >',
      );
      expect(
        at(9 * 48, 9 * 48 - two - 8 + 1),
        'next | options volume torrentFiles speed lock pip rotate resize more '
        '> previous torrentStats',
      );
    });

    test('says so where not even the clock fits', () {
      final phone = _full(_phone);
      expect(_fit(phone, const Size(360, 780)).fits, isTrue);
      expect(_fit(phone, const Size(640, 360)).fits, isTrue);
      // Half an upright phone, with the largest text.
      final half = _fit(
        phone,
        const Size(360, 340),
        textScaler: const TextScaler.linear(2),
      );
      expect(half.fits, isFalse);
      expect(half.more, isNotEmpty);
    });

    test('is the same in Arabic, where the row runs from the right', () {
      final arabic = lookupAppLocalizations(const Locale('ar'));
      for (final facts in [_full(_phone), _full(_windows)]) {
        for (var width = 200.0; width < 900; width += 7) {
          List<PlayerStop> ids(AppLocalizations l10n) {
            final fitted = fitBar(
              width,
              PlayerBar.of(facts, l10n),
              metrics: PlayerMetrics(device: facts.device, window: oneRow),
              clockWidth: clock,
            );
            return [
              for (final part in [fitted.start, fitted.end, fitted.more])
                for (final button in part) button.id,
            ];
          }

          expect(ids(arabic), ids(_en), reason: '$width dp');
        }
      }
    });

    test('is less beside a clock in large type, and nothing is cut', () {
      const window = Size(640, 360);
      final facts = _with(_phone, series: true);
      final large = _fit(facts, window, textScaler: const TextScaler.linear(2));
      expect(_fit(facts, window).more, isEmpty);
      expect(
        _shown(large),
        'previous next | options speed lock pip more '
        '> volume rotate resize',
      );
    });
  });

  test('"More" lists the buttons as they stood on the bar, by their names', () {
    final fitted = _fit(_full(_windows), const Size(360, 480));
    expect(fitted.more.map((button) => button.label), [
      'Previous',
      'Next',
      'Volume',
      'Torrent files',
      'Speed: 1x',
      'Torrent stats',
      'Resize: Fit',
    ]);
    expect(fitted.end.map((button) => button.label), [
      'Options',
      'More',
      'Fullscreen',
    ]);
  });

  test('the focus stops of the bar have the clock between the two groups', () {
    final onSide = _fit(_full(_windows), const Size(360, 480));
    expect(onSide.stops(clock: PlayerStop.clock), [
      [
        PlayerStop.playPause,
        PlayerStop.clock,
        PlayerStop.options,
        PlayerStop.more,
        PlayerStop.fullscreen,
      ],
    ]);
    // On a TV the clock of a film is none.
    final tv = _fit(_with(_tv, live: true), const Size(960, 540));
    expect(tv.stops(), [
      [
        PlayerStop.playPause,
        PlayerStop.options,
        PlayerStop.volume,
        PlayerStop.resize,
      ],
    ]);
    // An upright phone has two rows, and the clock is in the first.
    final upright = _fit(_with(_phone, live: true), const Size(360, 780));
    expect(upright.stops(clock: PlayerStop.goLive), [
      [PlayerStop.goLive],
      [
        PlayerStop.options,
        PlayerStop.volume,
        PlayerStop.lock,
        PlayerStop.pip,
        PlayerStop.rotate,
        PlayerStop.resize,
      ],
    ]);
  });

  test('a picture size the engine has not got is not gone through', () {
    expect(offeredFits(_mpv), [VideoFit.fit, VideoFit.crop, VideoFit.stretch]);
    expect(
      offeredFits(
        const EngineCapabilities(
          name: 'web',
          videoFits: {VideoFit.stretch, VideoFit.fit},
        ),
      ),
      [VideoFit.fit, VideoFit.stretch],
    );
  });

  test('there is no button for the small window while the film is in it', () {
    BarFacts facts({required bool inPip}) =>
        BarFacts(device: DeviceClass.tablet, engine: _apple, inPip: inPip);
    expect(_bar(facts(inPip: false)), contains('pip'));
    expect(_bar(facts(inPip: true)), isNot(contains('pip')));
    expect(facts(inPip: true), isNot(facts(inPip: false)));
    expect(
      _button(PlayerStop.pip, facts(inPip: false)).label,
      'Picture-in-picture',
    );
  });

  test('a TV whose engine makes nothing louder has no Volume button', () {
    List<PlayerStop> buttons({required bool volume}) {
      final bar = PlayerBar.of(
        BarFacts(device: DeviceClass.tv, engine: _android, hasVolume: volume),
        _en,
      );
      return [
        for (final button in [...bar.start, ...bar.end]) button.id,
      ];
    }

    expect(buttons(volume: true), contains(PlayerStop.volume));
    expect(buttons(volume: false), isNot(contains(PlayerStop.volume)));
  });

  test('all of it is equal by value', () {
    PlayerBar bar(BarFacts facts) => PlayerBar.of(facts, _en);
    expect(bar(_full(_phone)), bar(_full(_phone)));
    expect(bar(_full(_phone)).hashCode, bar(_full(_phone)).hashCode);
    expect(bar(_full(_phone)), isNot(bar(_phone)));

    const window = Size(640, 360);
    final fitted = _fit(_full(_phone), window);
    expect(fitted, _fit(_full(_phone), window));
    expect(fitted.hashCode, _fit(_full(_phone), window).hashCode);
    expect(fitted, isNot(_fit(_phone, window)));

    // One fact or one switch makes it another bar.
    const base = BarFacts(device: DeviceClass.phone, engine: _android);
    const others = [
      BarFacts(device: DeviceClass.tablet, engine: _android),
      BarFacts(device: DeviceClass.phone, engine: _apple),
      BarFacts(
        device: DeviceClass.phone,
        engine: _android,
        switches: BarSwitches(episodes: false),
      ),
      BarFacts(
        device: DeviceClass.phone,
        engine: _android,
        switches: BarSwitches(volume: false),
      ),
      BarFacts(
        device: DeviceClass.phone,
        engine: _android,
        switches: BarSwitches(speed: false),
      ),
      BarFacts(
        device: DeviceClass.phone,
        engine: _android,
        switches: BarSwitches(pip: false),
      ),
      BarFacts(
        device: DeviceClass.phone,
        engine: _android,
        switches: BarSwitches(rotate: false),
      ),
      BarFacts(
        device: DeviceClass.phone,
        engine: _android,
        switches: BarSwitches(resize: false),
      ),
      BarFacts(device: DeviceClass.phone, engine: _android, hasPrevious: true),
      BarFacts(device: DeviceClass.phone, engine: _android, hasNext: true),
      BarFacts(device: DeviceClass.phone, engine: _android, live: true),
      BarFacts(device: DeviceClass.phone, engine: _android, torrent: true),
      BarFacts(device: DeviceClass.phone, engine: _android, torrentFiles: 2),
      BarFacts(device: DeviceClass.phone, engine: _android, devicePip: true),
      BarFacts(device: DeviceClass.phone, engine: _android, canRotate: true),
      BarFacts(
        device: DeviceClass.phone,
        engine: _android,
        canFullscreen: true,
      ),
      BarFacts(device: DeviceClass.phone, engine: _android, canLock: false),
      BarFacts(device: DeviceClass.phone, engine: _android, playing: true),
      BarFacts(device: DeviceClass.phone, engine: _android, paused: true),
      BarFacts(device: DeviceClass.phone, engine: _android, muted: true),
      BarFacts(device: DeviceClass.phone, engine: _android, rate: 2),
      BarFacts(device: DeviceClass.phone, engine: _android, fit: VideoFit.crop),
      BarFacts(device: DeviceClass.phone, engine: _android, subtitle: 'Off'),
      BarFacts(device: DeviceClass.phone, engine: _android, statsShown: true),
      BarFacts(device: DeviceClass.phone, engine: _android, rotationHeld: true),
      BarFacts(device: DeviceClass.phone, engine: _android, fullscreen: true),
    ];
    expect({base, ...others}, hasLength(others.length + 1));
  });
}
