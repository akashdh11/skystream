import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/hero/hero_meta_row.dart' show HeroMetaRow;
import 'package:nightfall/src/kit/text/nf_fact_gaps.dart' show nfFactDotOf;
import 'package:nightfall/src/kit/text/nf_label_line.dart'
    show nfLabelLineWidth;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// Plan 3S, Task 3S-1a (H5): the line under a hero's title. Its parts and their
// order, and what gives way, and in which order, when the line is too narrow
// for all of them. Since 29 December 2026 it is plain words with dots between them,
// as on a title's page, and no badges.

const Color _text1 = Color(0xFFF5F5F5);

const NfHeroSlide _full = NfHeroSlide(
  key: 'glass-harbor',
  title: 'Glass Harbor',
  provider: 'Nimbus',
  type: 'Movie',
  genres: 'Science fiction · Drama',
  year: '2024',
  rating: '7.9',
);

final Finder _provider = find.text('Nimbus');
final Finder _type = find.text('Movie');
final Finder _genres = find.text('Science fiction · Drama');
final Finder _year = find.text('2024');
final Finder _rating = find.text('7.9');
final Finder _star = find.byIcon(NfIcons.starFilled);

/// The parts of [_full], in the order they stand.
const List<String> _whole = ['year', 'type', 'genres', 'rating', 'provider'];

/// How far two parts stand apart: a dot with a space at each side.
double _dot(WidgetTester tester) =>
    nfLabelLineWidth(nfFactDotOf(tester.element(find.byType(HeroMetaRow))));

/// [slide]'s row in a box [width] wide, 60 high, at the top start of the page.
Widget _row(double width, {NfHeroSlide slide = _full}) => Align(
  alignment: AlignmentDirectional.topStart,
  child: SizedBox(
    width: width,
    height: 60,
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: SizedBox(height: 60, child: HeroMetaRow(slide: slide)),
    ),
  ),
);

/// The parts the row paints, in the order they stand, each named: a part that
/// has no room is laid out and not painted.
List<String> _painted(WidgetTester tester) {
  final row = tester.renderObject<RenderBox>(find.byType(HeroMetaRow));
  final painted = <String>[];
  for (final (name, part) in [
    ('year', _year),
    ('type', _type),
    ('genres', _genres),
    ('rating', find.byIcon(NfIcons.starFilled)),
    ('provider', _provider),
  ]) {
    if (part.evaluate().isEmpty) continue;
    var shows = true;
    RenderObject child = tester.renderObject(part);
    while (!identical(child, row)) {
      final parent = child.parent!;
      if (!parent.paintsChild(child)) shows = false;
      child = parent;
    }
    if (shows) painted.add(name);
  }
  return painted;
}

/// Whether the text [text] finds is cut with an ellipsis.
bool _cut(WidgetTester tester, Finder text) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .didExceedMaxLines;

void main() {
  testWidgets('the year, the type, the genres, the star with the rating and the provider in '
      'reading order, plain words with a dot between two', (tester) async {
    for (final (preset, glyphGap) in const [
      (FormFactorPreset.phonePortrait, 4.0),
      (FormFactorPreset.desktop, 4.0),
      // tvPx(6).
      (FormFactorPreset.tv, 3.0),
    ]) {
      for (final direction in TextDirection.values) {
        final why = '${preset.name} ${direction.name}';
        final rtl = direction == TextDirection.rtl;
        await pumpKit(tester, _row(440), preset: preset, direction: direction);
        expect(tester.takeException(), isNull, reason: why);
        expect(_painted(tester), _whole, reason: why);
        expect(find.byType(NfCardBadge), findsNothing, reason: why);
        final label = NfType.forDevice(preset.device).label;
        final plain = label.copyWith(
          fontWeight: FontWeight.w500,
          color: NfOverArt.quiet,
        );
        expect(
          [
            for (final part in [_year, _type, _genres, _rating, _provider])
              tester.widget<Text>(part).style,
            tester.widget<Icon>(_star).color,
            tester.widget<Icon>(_star).size,
          ],
          [
            plain,
            plain,
            plain,
            label.copyWith(color: _text1),
            plain.copyWith(fontWeight: FontWeight.w400),
            _text1,
            label.fontSize,
          ],
          reason: why,
        );
        // From the start: each part a dot after the one before it, and all
        // on one middle line.
        final dot = _dot(tester);
        final parts = [
          for (final part in [_year, _type, _genres, _star, _rating, _provider])
            tester.getRect(part),
        ];
        final gaps = [
          for (var i = 1; i < parts.length; i++)
            rtl
                ? parts[i - 1].left - parts[i].right
                : parts[i].left - parts[i - 1].right,
        ];
        for (final (i, gap) in [dot, dot, dot, glyphGap, dot].indexed) {
          expect(gaps[i], moreOrLessEquals(gap), reason: '$why, gap $i');
        }
        final row = tester.getRect(find.byType(HeroMetaRow));
        expect(
          rtl ? row.right - parts.first.right : parts.first.left - row.left,
          0,
          reason: why,
        );
        expect(
          row.width,
          moreOrLessEquals(
            HeroMetaRow.widthOf(
              tester.element(find.byType(HeroMetaRow)),
              _full,
            ),
            epsilon: 1,
          ),
          reason: why,
        );
        for (final part in parts) {
          expect(
            part.center.dy,
            moreOrLessEquals(row.center.dy, epsilon: .51),
            reason: why,
          );
        }
      }
    }
  });

  testWidgets(
    'a narrow row cuts the genres first, then leaves out the genres, the year and the rating, and cuts the provider last of all; nothing overflows',
    (tester) async {
      await pumpKit(tester, _row(440));
      double wide(Finder part) => tester.getSize(part).width;
      final dot = _dot(tester);
      final provider = wide(_provider), type = wide(_type);
      final genres = wide(_genres), year = wide(_year);
      final rating = wide(_star) + 4 + wide(_rating);
      final both = provider + dot + type;
      final all = both + dot + genres + dot + year + dot + rating;
      final fixed = both + dot + year + dot + rating;

      Future<List<String>> at(double width) async {
        await pumpKit(tester, _row(width));
        expect(tester.takeException(), isNull, reason: '$width dp');
        final row = tester.getRect(find.byType(HeroMetaRow));
        expect(row.width, lessThanOrEqualTo(width + .01), reason: '$width dp');
        return _painted(tester);
      }

      expect(await at(all.ceilToDouble()), _whole);
      expect(_cut(tester, _genres), isFalse);
      // A hair short of all of them, and down to three letters' room: the
      // genres alone are cut.
      for (final width in [all - 10, fixed + dot + 40]) {
        expect(await at(width), _whole, reason: '$width dp');
        expect(_cut(tester, _genres), isTrue, reason: '$width dp');
        for (final (part, needs) in [
          (_provider, provider),
          (_type, type),
          (_year, year),
          (_rating, rating - 4 - wide(_star)),
        ]) {
          expect(wide(part), needs, reason: '$width dp: $part');
        }
      }
      // No room for a word of them: they go.
      expect(await at(fixed + dot + 20), [
        'year',
        'type',
        'rating',
        'provider',
      ]);
      expect(await at(fixed - 1), ['type', 'rating', 'provider']);
      expect(await at(both + dot + rating - 1), ['type', 'provider']);
      expect([wide(_provider), wide(_type)], [provider, type]);
      // Under the two words' own width the type keeps its word, and the
      // provider's is cut, down to the genres' own least.
      expect(await at(both - 4), ['type', 'provider']);
      expect(wide(_type), type);
      expect(wide(_provider), moreOrLessEquals(provider - 4));
      expect(await at(both - 30), ['type']);
      expect(wide(_type), type);
    },
  );

  testWidgets(
    'a part a slide lacks takes no room, and a slide with none has no row',
    (tester) async {
      const slide = NfHeroSlide(
        key: 'lumen',
        title: 'Lumen',
        provider: '',
        type: 'Series',
        rating: '8.1',
      );
      await pumpKit(tester, _row(350, slide: slide));
      expect(_painted(tester), ['rating']);
      final type = find.text('Series');
      expect(tester.getTopLeft(type).dx, 0);
      expect(
        tester.getRect(_star).left - tester.getRect(type).right,
        moreOrLessEquals(_dot(tester)),
      );
      expect(
        [
          HeroMetaRow.has(slide),
          HeroMetaRow.has(const NfHeroSlide(key: 'a', title: 'A')),
          HeroMetaRow.has(const NfHeroSlide(key: 'a', title: 'A', genres: '')),
          HeroMetaRow.has(
            const NfHeroSlide(key: 'a', title: 'A', year: '1999'),
          ),
        ],
        [true, false, false, true],
      );
    },
  );

  testWidgets(
    'the provider and the type stand at one height, on one line of letters',
    (tester) async {
      for (final (preset, textScale) in const [
        (FormFactorPreset.phonePortrait, 1.0),
        (FormFactorPreset.phonePortrait, 2.0),
        (FormFactorPreset.desktop, 1.0),
        (FormFactorPreset.tv, 1.0),
      ]) {
        final why = '${preset.name} at $textScale';
        // A name with letters that go under the line, and one without.
        for (final name in ['Nimbus', 'Jumping Pygmy']) {
          await pumpKit(
            tester,
            _row(
              600,
              slide: NfHeroSlide(
                key: 'a',
                title: 'A',
                provider: name,
                type: 'Movie',
              ),
            ),
            preset: preset,
            textScale: textScale,
          );
          final provider = find.text(name);
          final (its, other) = (
            tester.getRect(provider),
            tester.getRect(_type),
          );
          expect((its.top, its.bottom), (other.top, other.bottom), reason: why);
          double footOf(String text) {
            final letters = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(text),
                matching: find.byType(RichText),
              ),
            );
            return letters.localToGlobal(Offset.zero).dy +
                letters.getDryBaseline(
                  letters.constraints,
                  TextBaseline.alphabetic,
                )!;
          }

          expect(footOf(name), footOf('Movie'), reason: why);
        }
      }
    },
  );

  testWidgets(
    'at 200 % text on a 320 dp window type and provider keep their words',
    (tester) async {
      await pumpKit(tester, _row(280), textScale: 2);
      expect(tester.takeException(), isNull);
      final shown = _painted(tester);
      expect(shown, containsAllInOrder(['type', 'provider']));
      for (final label in ['Nimbus', 'Movie']) {
        expect(_cut(tester, find.text(label)), isFalse, reason: label);
      }
      // The glyphs grow with their text.
      expect(tester.widget<Icon>(_star).size, 26);
    },
  );

  testWidgets(
    'in large text no genre is cut: the last go until the others are whole, or all of them (plan 7C)',
    (tester) async {
      const slide = NfHeroSlide(
        key: 'a',
        title: 'A',
        type: 'Movie',
        genres: 'Drama · Science fiction · War',
        year: '2024',
      );
      Future<String?> genresIn(double width, double textScale) async {
        await pumpKit(
          tester,
          _row(width, slide: slide),
          preset: FormFactorPreset.desktop,
          textScale: textScale,
        );
        expect(tester.takeException(), isNull);
        final row = tester.renderObject<RenderBox>(find.byType(HeroMetaRow));
        final shown = <String>[];
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byType(HeroMetaRow),
            matching: find.byType(Text),
          ),
        )) {
          if (!text.data!.startsWith('Drama')) continue;
          final found = find.text(text.data!);
          var shows = true;
          RenderObject child = tester.renderObject(found);
          while (!identical(child, row)) {
            final parent = child.parent!;
            if (!parent.paintsChild(child)) shows = false;
            child = parent;
          }
          if (!shows) continue;
          expect(_cut(tester, found), isFalse, reason: '$width');
          shown.add(text.data!);
        }
        expect(shown.length, lessThan(2));
        return shown.firstOrNull;
      }

      // At 100 % they are cut, as ever.
      await pumpKit(tester, _row(300, slide: slide));
      expect(find.text('Drama · Science fiction · War'), findsOneWidget);
      expect(find.text('Drama'), findsNothing);
      // As the row gets narrower, one after the other.
      final seen = <String?>[];
      for (var width = 760.0; width >= 200; width -= 20) {
        final genres = await genresIn(width, 2);
        if (seen.isEmpty || seen.last != genres) seen.add(genres);
      }
      expect(seen, [
        'Drama · Science fiction · War',
        'Drama · Science fiction',
        'Drama',
        null,
      ]);
    },
  );
}
