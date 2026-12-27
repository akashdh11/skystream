import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/mpv_subtitles.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('the style maps to sub options', () {
    expect(subtitleStyleOptions(const SubtitleStyle()), {
      'sub-font': 'Instrument Sans SemiBold',
      'sub-font-size': 30 * 1.336,
      'sub-scale': 1.0,
      'secondary-sub-scale': 1.0,
      'sub-bold': false,
      'sub-italic': false,
      'sub-color': '#FFFFFFFF',
      'sub-outline-size': 0.0,
      'sub-outline-color': '#FF000000',
      'sub-shadow-offset': 4.0,
      'sub-border-style': 'background-box',
      'sub-back-color': '#BF000000',
      'sub-align-x': 'center',
      'sub-margin-y': 58,
      'sub-ass-override': 'scale',
    });
    expect(
      subtitleStyleOptions(
        const SubtitleStyle(
          fontFamily: 'Noto Serif',
          fontScale: 1.5,
          bold: true,
          italic: true,
          textArgb: 0x80FFFF00,
          backgroundArgb: 0,
          edge: SubtitleEdge.outline,
          edgeArgb: 0x0A0B0C0D,
          edgeSize: 3,
          alignment: SubtitleAlignment.left,
          bottomOffsetFraction: 0.25,
          assRendering: AssRendering.appStyle,
        ),
      ),
      {
        'sub-font': 'Noto Serif',
        'sub-font-size': 30 * 1.115,
        'sub-scale': 1.5,
        'secondary-sub-scale': 1.5,
        'sub-bold': true,
        'sub-italic': true,
        'sub-color': '#80FFFF00',
        'sub-outline-size': 1.0,
        'sub-outline-color': '#0A0B0C0D',
        'sub-shadow-offset': 0.0,
        'sub-border-style': 'outline-and-shadow',
        'sub-back-color': '#0A0B0C0D',
        'sub-align-x': 'left',
        'sub-margin-y': 120,
        'sub-ass-override': 'force',
      },
    );
  });

  test('without a font of the viewer the letters are the app\'s own', () {
    for (final bold in [false, true]) {
      final options = subtitleStyleOptions(SubtitleStyle(bold: bold));
      expect(options['sub-font'], 'Instrument Sans SemiBold');
      expect(options['sub-bold'], bold);
    }
  });

  test('that family has a bold of its own, or <b> would show nothing', () {
    // libass finds a font by its family and takes the nearest weight. From 600
    // to 700 it thickens nothing by itself.
    expect(
      [
        for (final file in [
          'InstrumentSans-SemiBold',
          'InstrumentSansSemiBold-Bold',
        ])
          _familyAndWeight('assets/osd_fonts/$file.ttf'),
      ],
      [('Instrument Sans SemiBold', 600), ('Instrument Sans SemiBold', 700)],
    );
  });

  test('a larger size moves no line and thickens no edge', () {
    // What mpv draws is each of these times the size.
    for (final scale in [0.5, 1.0, 2.0, 3.6]) {
      for (final (edge, size) in [
        // Half of an outline lies under the letter: the port's is a stroke.
        (SubtitleEdge.outline, 1.8),
        (SubtitleEdge.depressed, 3.6),
      ]) {
        final options = subtitleStyleOptions(
          SubtitleStyle(
            fontScale: scale,
            backgroundArgb: 0,
            edge: edge,
            edgeSize: 3.6,
            bottomOffsetFraction: 0.25,
          ),
        );
        expect((options['sub-margin-y']! as int) * scale, closeTo(180, 2));
        final drawn =
            (options['sub-outline-size']! as double).abs() +
            (options['sub-shadow-offset']! as double).abs();
        expect(drawn * scale, closeTo(size, 1e-9), reason: '$edge at $scale');
      }
    }
    // The room in a box grows with its text.
    expect(
      subtitleStyleOptions(
        const SubtitleStyle(fontScale: 2, backgroundArgb: 0x99112233),
      )['sub-shadow-offset'],
      4.0,
    );
  });

  test('an edge is an outline or a shadow', () {
    for (final (edge, outline, shadow) in [
      (SubtitleEdge.none, 0.0, 0.0),
      (SubtitleEdge.outline, 1.5, 0.0),
      (SubtitleEdge.dropShadow, 0.0, 3.0),
      (SubtitleEdge.raised, 0.0, 3.0),
      // From below, so its shadow falls up and to the left.
      (SubtitleEdge.depressed, 0.0, -3.0),
    ]) {
      final options = subtitleStyleOptions(
        SubtitleStyle(
          backgroundArgb: 0,
          edge: edge,
          edgeSize: 3,
          edgeArgb: 0xFF102030,
        ),
      );
      expect(options['sub-outline-size'], outline, reason: '$edge');
      expect(options['sub-shadow-offset'], shadow, reason: '$edge');
      expect(options['sub-back-color'], '#FF102030', reason: '$edge');
    }
  });

  test('a box behind the text takes the place of the shadow', () {
    final options = subtitleStyleOptions(
      const SubtitleStyle(
        backgroundArgb: 0x99112233,
        edge: SubtitleEdge.depressed,
        edgeSize: 3,
      ),
    );
    expect(options['sub-border-style'], 'background-box');
    expect(options['sub-back-color'], '#99112233');
    expect(options['sub-shadow-offset'], 4.0);

    // The outline stays, and a colour nobody can see is no box.
    expect(
      subtitleStyleOptions(
        const SubtitleStyle(
          backgroundArgb: 0x99112233,
          edge: SubtitleEdge.outline,
        ),
      )['sub-outline-size'],
      1.0,
    );
    expect(
      subtitleStyleOptions(
        const SubtitleStyle(backgroundArgb: 0x00112233),
      )['sub-border-style'],
      'outline-and-shadow',
    );
  });

  test('the controls lift subtitles by a fraction of the area', () {
    expect(subtitleInsetOptions(0), {'sub-pos': 100.0});
    expect(subtitleInsetOptions(0.25), {'sub-pos': 75.0});
    // mpv would refuse less than nothing.
    expect(subtitleInsetOptions(1.5), {'sub-pos': 0.0});
  });

  test('a line of a text file goes up by all of it, as far as it has room', () {
    double lifted(double part, {double offset = .08, double size = 1}) {
      final options = subtitleInsetOptions(
        part,
        lines: SubtitleStyle(bottomOffsetFraction: offset, fontScale: size),
      );
      // mpv lifts it by a part of what is above its margin.
      return (1 - (options['sub-pos']! as double) / 100) * (1 - offset);
    }

    expect(lifted(0), 0);
    expect(lifted(0, offset: .58), 0);
    expect(lifted(.19), closeTo(.19, 1e-9));
    expect(lifted(.42), closeTo(.42, 1e-9));
    expect(lifted(.16, offset: .3), closeTo(.16, 1e-9));
    // At the viewer's highest, two lines still end under the title.
    expect(lifted(.17, offset: .58), closeTo(.1587, 1e-3));
    // Where they have no room there, it is as before.
    expect(lifted(.17, offset: .58, size: 2), closeTo(.17 * .42, 1e-9));
    expect(lifted(1.5), closeTo(.92, 1e-9));
  });

  test('pictures and styled lines have places of their own', () {
    for (final codec in ['ass', 'ssa', 'hdmv_pgs_subtitle', 'dvd_subtitle']) {
      expect(hasOwnPlaces(codec), isTrue, reason: codec);
    }
    for (final codec in ['subrip', 'webvtt', 'mov_text', null]) {
      expect(hasOwnPlaces(codec), isFalse, reason: codec);
    }
  });

  test('lines stay off the sides, whatever the shape of the picture', () {
    const window = Size(1280, 720);
    // Measured on mpv 0.41: from where on it draws at the left with a margin of
    // 300, for a film of that size in that window.
    for (final (film, area, fit, drawn) in const [
      (Size(1280, 720), window, VideoFit.fit, 401),
      (Size(1280, 540), window, VideoFit.fit, 401),
      (Size(960, 720), window, VideoFit.fit, 302),
      (Size(960, 720), window, VideoFit.crop, 302),
      (Size(960, 720), window, VideoFit.stretch, 401),
      (Size(640, 360), window, VideoFit.original, 401),
      (Size(1280, 720), Size(960, 720), VideoFit.crop, 303),
    ]) {
      (double, double) margins({double left = 0, double right = 0}) {
        final options = subtitleMarginOptions(
          left: left / area.width,
          right: right / area.width,
          fit: fit,
          area: area,
          video: film,
        );
        double pixels(String name) => (options[name]! as int) * drawn / 300;
        return (pixels('sub-margin-x'), pixels('sub-margin-right'));
      }

      // A panel of 480, and what mpv leaves free anyway. The first letter has a
      // little room of its own.
      final reason = '$film in $area, $fit';
      final (own, ownRight) = margins();
      expect(ownRight, own);
      final (left, right) = margins(right: 480);
      expect(left, own, reason: reason);
      expect(right - own, closeTo(480, 5), reason: reason);
      expect(right, inExclusiveRange(490, 510), reason: reason);
      expect(margins(left: 480), (right, own), reason: reason);
    }
  });

  test('beside a picture with a part of the window, lines count by it', () {
    int margin(VideoFit fit) =>
        subtitleMarginOptions(
              left: 0,
              right: 0.25,
              fit: fit,
              area: const Size(1280, 720),
              video: const Size(1920, 1080),
              room: const Size(960, 720),
            )['sub-margin-right']!
            as int;
    expect(margin(VideoFit.fit), 19 + 240);
    expect(margin(VideoFit.crop), 19 + 240);
    // Its shape is that of its room: measured on a real mpv, as 240 left the
    // line 40 pixels off the middle.
    expect(margin(VideoFit.stretch), 19 + 320);
  });

  test('without a panel mpv has its own margin, and no size is needed', () {
    for (final size in const [Size(1280, 720), Size.zero]) {
      expect(
        subtitleMarginOptions(
          left: 0,
          right: 0,
          fit: VideoFit.fit,
          area: size,
          video: size,
        ),
        {'sub-margin-x': 19, 'sub-margin-right': 19},
      );
    }
    expect(
      subtitleMarginOptions(
        left: 0,
        right: 0.25,
        fit: VideoFit.fit,
        area: Size.zero,
        video: Size.zero,
      ),
      {'sub-margin-x': 19, 'sub-margin-right': 259},
    );
  });

  test("another's mpv has one margin for both sides, and that is enough", () {
    for (final (left, right, margin) in [
      (0.0, 0.0, 19),
      (0.0, 0.25, 259),
      (0.25, 0.0, 259),
      (0.25, 0.5, 499),
    ]) {
      expect(
        subtitleMarginOptions(
          left: left,
          right: right,
          fit: VideoFit.fit,
          area: const Size(1280, 720),
          video: const Size(1280, 720),
          hasMarginRight: false,
        ),
        {'sub-margin-x': margin},
      );
    }
  });

  test("the viewer's encoding goes before the subtitle's own", () {
    for (final (chosen, declared, codepage) in [
      ('windows-1256', 'utf-8', 'windows-1256'),
      (null, 'windows-1251', 'windows-1251'),
      (null, null, 'auto'),
      (null, ' ', 'auto'),
      // mpv knows UTF-8 when it sees it. Told so, it doesn't look, and what is
      // in another encoding after all comes out as broken letters.
      (null, 'utf-8', 'auto'),
      ('UTF8', 'windows-1251', 'auto'),
    ]) {
      expect(subtitleEncodingOptions(chosen: chosen, declared: declared), {
        'sub-codepage': codepage,
      });
    }
  });

  test('delays are seconds, for the second subtitle too', () {
    expect(
      delayOptions(
        audio: const Duration(milliseconds: 250),
        subtitles: const Duration(milliseconds: -1500),
      ),
      {'audio-delay': 0.25, 'sub-delay': -1.5, 'secondary-sub-delay': -1.5},
    );
    expect(delayOptions(), {
      'audio-delay': 0.0,
      'sub-delay': 0.0,
      'secondary-sub-delay': 0.0,
    });
  });
}

/// The family by which libass finds the font [file], and its weight.
(String, int) _familyAndWeight(String file) {
  final font = ByteData.sublistView(File(file).readAsBytesSync());
  int tableAt(String tag) {
    for (var at = 12; at < 12 + 16 * font.getUint16(4); at += 16) {
      final name = [for (var i = 0; i < 4; i++) font.getUint8(at + i)];
      if (String.fromCharCodes(name) == tag) return font.getUint32(at + 8);
    }
    throw StateError('$file has no $tag');
  }

  final names = tableAt('name');
  final texts = names + font.getUint16(names + 4);
  for (var i = 0; i < font.getUint16(names + 2); i++) {
    final at = names + 6 + 12 * i;
    // Windows' own names, of which the first is the family's.
    if (font.getUint16(at) != 3 || font.getUint16(at + 6) != 1) continue;
    final text = texts + font.getUint16(at + 10);
    final family = [
      for (var n = 0; n < font.getUint16(at + 8); n += 2)
        font.getUint16(text + n),
    ];
    return (String.fromCharCodes(family), font.getUint16(tableAt('OS/2') + 4));
  }
  throw StateError('$file has no family');
}
