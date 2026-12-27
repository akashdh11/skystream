// The subtitles that the app draws on mpv's screen stand where mpv has its own,
// and make room for the bars.

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/domain/subtitle_style.dart'
    show subtitleFontFamily;
import 'package:skystream/features/player/presentation/osd/lines_scene.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../support/osd_scene_painter.dart';

const _screen = Size(1920, 1080);

TextCue _cue(String text, {CuePlacement placement = CuePlacement.bottom}) =>
    TextCue([CueSpan(text)], placement: placement);

OsdScene _scene(
  List<TextCue> lines, {
  PlayerSettings settings = const PlayerSettings(),
  double lift = 0,
  double top = 0,
  LinesAside aside = noLinesAside,
  Size screen = _screen,
  double scale = 1.5,
}) => linesScene(
  OsdLook.onScreen(
    screen,
    device: DeviceClass.desktop,
    scale: scale,
    measure: const FakeOsdTextMeasurer(),
    scaler: const TextScaler.linear(2),
    direction: TextDirection.ltr,
  ),
  lines,
  settings,
  lift: lift,
  top: top,
  aside: aside,
);

/// What each text says, and from where to where it goes.
Map<String, (double, double)> _places(OsdScene scene) => {
  for (final (part, offset) in partsOf(scene))
    if (part is OsdText)
      part.more.map((span) => span.text).join(): (
        part.at.dy + offset.dy,
        part.at.dy +
            offset.dy +
            linesOf(part, const FakeOsdTextMeasurer()).length *
                part.lineHeight!,
      ),
};

OsdText _text(OsdScene scene) =>
    partsOf(scene).map((found) => found.$1).whereType<OsdText>().single;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('they are as large and as far from the bottom as those of mpv', () {
    const lined = PlayerSettings(subtitleOutline: SubtitleOutline.thin);
    final scene = _scene([_cue('One')], settings: lined);
    final text = _text(scene);
    // Of a picture with 720 lines: 30 high, 0.08 of it up, a stroke of 2, which
    // is 1 outside.
    expect(text.size, 1080 / 24);
    expect(_places(scene)['One']!.$2, closeTo(1080 * 0.92, 0.01));
    expect(text.outlineWidth, 1.5);
    expect(text.at.dx, 960);
    expect(text.more.single.weight, FontWeight.w600);
  });

  test('a screen of another scale has them no larger or smaller', () {
    expect(_text(_scene([_cue('One')], scale: 3)).size, 1080 / 24);
  });

  test('the settings of the viewer count', () {
    const settings = PlayerSettings(
      subtitleSize: 44,
      subtitleBold: true,
      subtitleColor: 0xFFFFFF00,
      subtitleTextOpacity: 0.5,
      subtitleOutline: SubtitleOutline.none,
      subtitleRaise: 0.1,
    );
    final scene = _scene([_cue('One')], settings: settings);
    final text = _text(scene);
    expect(text.size, 1080 / 12);
    expect(text.more.single.weight, FontWeight.w700);
    expect(text.color.toARGB32() & 0xFFFFFF, 0xFFFF00);
    expect(text.color.a, closeTo(0.5, 0.01));
    expect(text.outlineWidth, 0);
    expect(_places(scene)['One']!.$2, closeTo(1080 * 0.82, 0.01));
  });

  test('the font of the viewer is theirs too, in the weights that it has', () {
    final scene = _scene([
      const TextCue([CueSpan('She said '), CueSpan('no', bold: true)]),
    ], settings: const PlayerSettings(subtitleFont: SubtitleFont.serif));
    final text = _text(scene);
    expect(text.family, subtitleFontFamily(SubtitleFont.serif));
    expect(text.more.map((span) => span.weight), [
      FontWeight.w400,
      FontWeight.w700,
    ]);
    expect(text.size, 1080 / 24);
    // As far apart as libass has the lines of such a font.
    expect(text.lineHeight, closeTo(1080 / 24 * 1.115, 0.01));
    expect(_text(_scene([_cue('One')])).family, isNull);
  });

  test('a window higher than wide has them by its height, as mpv has', () {
    const lined = PlayerSettings(subtitleOutline: SubtitleOutline.thin);
    final text = _text(
      _scene([_cue('One')], settings: lined, screen: const Size(960, 1040)),
    );
    expect(text.size, closeTo(1040 / 24, 0.01));
    expect(text.outlineWidth, closeTo(1040 / 720, 0.01));
  });

  test('what has no room above the bars begins at the top', () {
    const settings = PlayerSettings(subtitleSize: 80, subtitleRaise: 0.2);
    final scene = _scene(
      [_cue('One\ntwo\nthree\nfour\nfive')],
      settings: settings,
      lift: 0.15,
    );
    expect(_places(scene).values.single.$1, 0);
  });

  test('the bars lift those at the bottom, and the title moves the others '
      'down', () {
    final lines = [
      _cue('Low'),
      _cue('Middle', placement: CuePlacement.middle),
      _cue('High', placement: CuePlacement.top),
    ];
    final alone = _places(_scene(lines));
    final under = _places(_scene(lines, lift: 0.2, top: 100));
    expect(under['Low']!.$2, closeTo(alone['Low']!.$2 - 0.2 * 1080, 0.01));
    expect(under['Middle'], alone['Middle']);
    expect(alone['Middle']!.$1 + alone['Middle']!.$2, closeTo(1080, 0.01));
    expect(alone['High']!.$1, closeTo(1080 * 0.06, 0.01));
    expect(under['High']!.$1, greaterThan(100 * 1.5));
  });

  test('the second one stands over the first', () {
    final places = _places(_scene([_cue('First'), _cue('Second\nof two')]));
    expect(places['First']!.$2, closeTo(1080 * 0.92, 0.01));
    expect(places['Second\nof two']!.$2, lessThan(places['First']!.$1));
    final height = places['First']!.$2 - places['First']!.$1;
    final (from, to) = places['Second\nof two']!;
    expect(to - from, closeTo(2 * height, 0.01));
  });

  test('a long one goes on below, inside the screen', () {
    final scene = _scene([_cue('word ' * 40)]);
    final text = _text(scene);
    final lines = linesOf(text, const FakeOsdTextMeasurer());
    expect(lines.length, greaterThan(1));
    // As much as mpv leaves free beside its own.
    expect(text.width, lessThanOrEqualTo(1920 - 2 * 19 * 1.5));
  });

  test('beside the panel it goes on below sooner, as large as before', () {
    final cue = _cue('word ' * 16);
    final alone = _text(_scene([cue]));
    List<Object> rows(OsdText text) =>
        linesOf(text, const FakeOsdTextMeasurer());
    // The panel stands at the right, or at the left where one reads from there.
    for (final (side, center) in const [
      ((left: 0.0, right: 0.5), 480.0),
      ((left: 0.5, right: 0.0), 1440.0),
    ]) {
      final aside = _text(_scene([cue], aside: side));
      expect(aside.size, alone.size);
      expect(aside.at.dx, center);
      expect(rows(aside).length, greaterThan(rows(alone).length));
      expect(aside.width, lessThanOrEqualTo(1920 / 2 - 2 * 19 * 1.5));
    }
  });

  group('one too long for the window goes on below at the word that mpv '
      'chooses', () {
    /// Its lines as they are drawn.
    List<String> drawn(TextCue cue, {Size screen = _screen}) => [
      for (final line in linesOf(
        _text(_scene([cue], screen: screen)),
        const FakeOsdTextMeasurer(),
      ))
        line.map((run) => run.text).join(),
    ];

    test('its lines are about as long as each other', () {
      // The first would have room for 82 letters.
      final cue = _cue('${'word ' * 16}end');
      expect(drawn(cue), ['${'word ' * 7}word', '${'word ' * 8}end']);
      expect(drawn(_cue('word ' * 40)), hasLength(3));
    });

    test('and with letters that lean in the middle of it', () {
      final cue = TextCue([
        CueSpan('word ' * 8),
        CueSpan('lean ' * 8, italic: true),
        const CueSpan('and stand'),
      ]);
      final lines = drawn(cue);
      expect(lines, hasLength(2));
      expect(lines.join(' '), '${'word ' * 8}${'lean ' * 8}and stand');
      expect((lines.first.length - lines.last.length).abs(), lessThan(6));
    });

    test('and where a mark holds the comma at the end of a line', () {
      final lines = [
        for (final line in drawn(_cue('שלום ${'word, ' * 14}end')))
          line.replaceAll('\u200E', ''),
      ];
      expect(lines, hasLength(2));
      expect((lines.first.length - lines.last.length).abs(), lessThan(8));
    });

    test('what the file breaks stays broken there', () {
      final lines = drawn(_cue('Short\n${'word ' * 16}end'));
      expect(lines, ['Short', '${'word ' * 7}word', '${'word ' * 8}end']);
      expect(drawn(_cue('One\nof two')), ['One', 'of two']);
    });

    test('no word is taken apart that has room', () {
      // One that fills a line, with a short one behind it.
      final word = 'x' * 78;
      expect(drawn(_cue('$word and more')), [word, 'and more']);
      // And one that has no room at all.
      expect(drawn(_cue('x' * 100)).first, hasLength(82));
    });
  });

  test('with a box each has one behind it, and none touches another', () {
    const settings = PlayerSettings(
      subtitleBackgroundColor: 0xFF000000,
      subtitleBackgroundOpacity: 0.7,
    );
    final scene = _scene([_cue('First'), _cue('Second')], settings: settings);
    final boxes = [
      for (final (part, _) in partsOf(scene))
        if (part is OsdBox) part.rect,
    ];
    expect(boxes, hasLength(2));
    expect(boxes.first.overlaps(boxes.last), isFalse);
    final places = _places(scene);
    for (final (from, to) in places.values) {
      expect(
        boxes.where((box) => box.top < from && box.bottom > to),
        hasLength(1),
      );
    }
  });

  test('what leans in the file leans here', () {
    final scene = _scene([
      const TextCue([CueSpan('She said '), CueSpan('no', italic: true)]),
    ]);
    expect(_text(scene).more.map((span) => span.italic), [false, true]);
  });

  test('one that says nothing takes no room', () {
    final places = _places(_scene([_cue(' '), _cue('One')]));
    expect(places.keys, ['One']);
    expect(places['One']!.$2, closeTo(1080 * 0.92, 0.01));
  });
}
