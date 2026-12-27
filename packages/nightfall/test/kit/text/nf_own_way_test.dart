import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/text/nf_label_line.dart' show nfLabelLineOf;
import 'package:nightfall/src/overlays/nf_toast.dart' show NfToastCard;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/media_rows.dart' show rowArt;

// A name that goes the other way than its page is cut at its own end. What marks
// such a name, and which way a text goes, comes first; then every place of the
// kit that can cut one; then the golden.

const TextDirection _ltr = TextDirection.ltr;
const TextDirection _rtl = TextDirection.rtl;

const String _latin =
    'The Long Way Round the Lighthouse at Glass Harbor and Back Home Again';
const String _arabic =
    'ميناء الزجاج والطريق الطويل إلى البيت القديم خلف المنارة البيضاء البعيدة';

/// [name] in marks, as the app's `inOwnDirection` puts it.
String _marked(String name) => '\u2068$name\u2069';

/// A page, and a long name and a short one that go the other way.
const List<(TextDirection, String, String)> _pages = [
  (_rtl, _latin, 'Tide'),
  (_ltr, _arabic, 'مد'),
];

/// The paragraph that says [text] inside [inside], or in the whole page.
RenderParagraph _paragraph(WidgetTester tester, String text, [Finder? inside]) {
  final texts = find.byWidgetPredicate(
    (widget) => widget is RichText && widget.text.toPlainText() == text,
  );
  return tester.renderObject<RenderParagraph>(
    inside == null ? texts : find.descendant(of: inside, matching: texts),
  );
}

/// Where the letters of [text] from [start] to [end] are drawn in [paragraph],
/// on its page: one box for each line that has any.
List<Rect> _drawn(RenderParagraph paragraph, int start, int end) {
  final lines = <Rect>[];
  for (final box in paragraph.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: end),
  )) {
    final rect = box.toRect();
    if (rect.width == 0) continue;
    final at = lines.indexWhere((line) => (line.top - rect.top).abs() < 2);
    at < 0 ? lines.add(rect) : lines[at] = lines[at].expandToInclude(rect);
  }
  lines.sort((a, b) => a.top.compareTo(b.top));
  return [for (final line in lines) line.shift(paragraph.localToGlobal(.zero))];
}

/// The lines of [text] in [paragraph]: where the first letter of each is drawn,
/// all that is, its dots too, and its letters without the space that hangs out of
/// a line that goes on.
List<({Rect first, Rect all, Rect letters})> _linesOf(
  RenderParagraph paragraph,
  String text,
) {
  final signs = [
    for (var i = 0; i < text.length; i++)
      if (text[i] != ' ')
        if (_drawn(paragraph, i, i + 1) case [final sign]) sign,
  ];
  return [
    for (final line in _drawn(paragraph, 0, text.length))
      if ([
            for (final sign in signs)
              if ((sign.top - line.top).abs() < 2) sign,
          ]
          case final own)
        (
          first: own.first,
          all: line,
          letters: own.reduce((a, b) => a.expandToInclude(b)),
        ),
  ];
}

/// A place of the kit that shows a name on [lines] lines at the most: a title, or a
/// caption, which turns a name in marks alone. What it says [after] the name goes with
/// it.
typedef _Place = ({
  String what,
  int lines,
  String after,
  FormFactorPreset preset,
  Finder? inside,
  bool isCaption,
  Widget Function(String name) shows,
});

_Place _place(
  String what,
  Widget Function(String name) shows, {
  int lines = 1,
  String after = '',
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Finder? inside,
  bool isCaption = false,
}) => (
  what: what,
  lines: lines,
  after: after,
  preset: preset,
  inside: inside,
  isCaption: isCaption,
  shows: shows,
);

/// [child] in a room that is too narrow for a long name.
Widget _narrow(Widget child, {double width = 200}) => Align(
  alignment: AlignmentDirectional.topStart,
  child: SizedBox(width: width, child: child),
);

/// [pill] at the start of a room that is too narrow for a long name.
Widget _pillIn(Widget pill) =>
    _narrow(Align(alignment: AlignmentDirectional.topStart, child: pill));

void _none() {}

const _search = NfPillAction(
  icon: NfIcons.search,
  label: 'Search',
  onPressed: _none,
);

Widget _pagePill(String name, {required bool leads}) => _pillIn(
  NfPagePill(
    most: 200,
    actions: const [_search],
    picker: NfPillPicker(
      label: name,
      icon: NfIcons.puzzle,
      leads: leads,
      onPressed: (_) {},
    ),
  ),
);

Widget _hero(String name) => SingleChildScrollView(
  child: NfHero(
    id: 'hero',
    slides: [NfHeroSlide(key: 'a', title: name)],
    positionLabel: (number, count) => '$number/$count',
    actionsFor: (_) => const [
      NfHeroAction(id: 'info', label: 'Info', onPressed: _none),
    ],
  ),
);

final List<_Place> _places = [
  _place(
    'card, two lines',
    lines: 2,
    (name) => Center(
      child: NfPosterCard(artwork: rowArt, title: name, onTap: _none),
    ),
  ),
  _place(
    'card, one line',
    preset: FormFactorPreset.tv,
    (name) => Center(
      child: NfPosterCard(artwork: rowArt, title: name, onTap: _none),
    ),
  ),
  _place(
    'card, the line under the title',
    isCaption: true,
    (name) => Center(
      child: NfPosterCard(
        artwork: rowArt,
        title: 'Nimbus',
        subtitle: name,
        onTap: _none,
      ),
    ),
  ),
  _place(
    'media row, two lines',
    lines: 2,
    (name) => _narrow(
      width: 280,
      NfMediaRow(art: rowArt, title: name, stopId: 'row', onTap: _none),
    ),
  ),
  _place(
    'media row, one line',
    (name) => _narrow(
      width: 280,
      NfMediaRow(
        art: rowArt,
        title: name,
        subtitle: 'Nimbus',
        stopId: 'row',
        onTap: _none,
      ),
    ),
  ),
  _place(
    'the caption under a media row’s bar',
    isCaption: true,
    (name) => _narrow(NfMediaRowProgress(value: .4, caption: name)),
  ),
  _place(
    'extension row',
    (name) => _narrow(NfExtensionRow(name: name, stopId: 'row', onTap: _none)),
  ),
  _place(
    'extension row with its version',
    after: '  v12',
    (name) => _narrow(
      NfExtensionRow(name: name, version: 'v12', stopId: 'row', onTap: _none),
    ),
  ),
  _place(
    'picker pill',
    (name) => _pillIn(NfPickerPill(label: name, onPressed: _none)),
  ),
  _place(
    'picker pill with an action',
    (name) =>
        _pillIn(NfPickerPill(label: name, action: _search, onPressed: _none)),
  ),
  _place(
    'pill of a page',
    preset: FormFactorPreset.desktop,
    (name) => _pagePill(name, leads: false),
  ),
  _place(
    'pill of a page, its sign before the name',
    preset: FormFactorPreset.desktop,
    (name) => _pagePill(name, leads: true),
  ),
  _place(
    'hero, two lines',
    lines: 2,
    inside: find.byKey(const ValueKey('nf.hero.title')),
    _hero,
  ),
  _place(
    'hero, a thumbnail of its queue',
    preset: FormFactorPreset.desktop,
    // Beside the picture's stand-in, which says it too.
    inside: find.byType(NfLettersFeet),
    (name) => _narrow(
      width: 400,
      NfHeroQueue(
        id: 'hero',
        slides: [
          const NfHeroSlide(key: 'a', title: 'Nimbus'),
          NfHeroSlide(key: 'b', title: name),
        ],
        current: 0,
        label: 'Next',
        positionLabel: (number, count) => '$number/$count',
        onSelect: (_) {},
      ),
    ),
  ),
  _place(
    'season tile',
    lines: 2,
    inside: find.byType(NfLettersFeet),
    (name) => Center(
      child: NfSeasonTile(
        name: name,
        posterUrl: null,
        selected: false,
        onTap: _none,
      ),
    ),
  ),
  _place('page header', (name) => _narrow(NfPageHeader(title: name))),
  _place(
    'page header, two lines',
    lines: 2,
    (name) => _narrow(NfPageHeader(title: name, titleLines: 2)),
  ),
  _place(
    'page header as a bar',
    (name) => _narrow(NfPageHeader(title: name, isBar: true)),
  ),
  _place(
    'page header, the name behind its icon',
    isCaption: true,
    (name) => _narrow(
      NfPageHeader(title: 'Nimbus', subtitle: name, subtitleIcon: rowArt),
    ),
  ),
  _place(
    'menu row',
    (name) =>
        _narrow(NfMenuRow(label: name, caption: 'Nimbus', onPressed: _none)),
  ),
  _place(
    'menu row, its caption',
    isCaption: true,
    (name) =>
        _narrow(NfMenuRow(label: 'Nimbus', caption: name, onPressed: _none)),
  ),
  _place(
    'title of a window',
    lines: 2,
    (name) => _narrow(
      NfFullScreenSurface(
        title: name,
        end: const SizedBox.square(dimension: 48),
        child: const SizedBox.shrink(),
      ),
    ),
  ),
  _place(
    'section header',
    (name) => _narrow(NfSectionHeader(title: name, maxLines: 1)),
  ),
  _place(
    'section header, two lines',
    lines: 2,
    (name) => _narrow(NfSectionHeader(title: name, maxLines: 2)),
  ),
  _place(
    'section header with a page of its own',
    (name) => _narrow(
      NfSectionHeader(
        title: name,
        maxLines: 1,
        opens: const NfAction(label: 'All', onPressed: _none),
      ),
    ),
  ),
  _place(
    'source card',
    lines: 3,
    (name) => Center(
      child: NfSourceCard(
        title: name,
        source: 'Nimbus',
        posterUrl: null,
        onTap: _none,
        onOptions: (_) {},
        stopId: 'card',
      ),
    ),
  ),
  _place(
    'picker title',
    (name) => _narrow(NfPickerTitle(title: name, onPressed: _none)),
  ),
  _place(
    'picker title, two lines',
    lines: 2,
    (name) => _narrow(NfPickerTitle(title: name, lines: 2, onPressed: _none)),
  ),
  _place(
    'toast',
    (name) => _narrow(NfToastCard(toast: NfToast('Saved', title: name))),
  ),
  _place(
    'toast, its message',
    isCaption: true,
    lines: 2,
    (name) => _narrow(NfToastCard(toast: NfToast(name))),
  ),
];

/// Names of digits, signs and emoji before the first letter.
const List<(String, TextDirection?)> _names = [
  ('Glass Harbor', _ltr),
  ('ميناء الزجاج', _rtl),
  ('נמל הזכוכית', _rtl),
  ('ܠܡܐܢܐ', _rtl),
  ('Стеклянная гавань', _ltr),
  ('काँच का बंदरगाह', _ltr),
  ('玻璃港', _ltr),
  ('Ωmega', _ltr),
  // Digits and signs give none, whose ever they are.
  ('7 Harbors', _ltr),
  ('7 موانئ', _rtl),
  ('٧ Harbors', _ltr),
  ('۷ موانئ', _rtl),
  ('(…) “Harbor”', _ltr),
  ('2049', null),
  ('… – !', null),
  // An emoji is two units and no letter, and a letter may be two units too.
  ('🌊 Harbor', _ltr),
  ('🌊 ميناء', _rtl),
  ('🌊', null),
  ('𝔊lass', _ltr),
  ('𞤀𞤁𞤂', _rtl),
  // The app's mark for a name that goes with an Arabic page, and its opposite.
  ('\u200FNimbus يعمل ببطء', _rtl),
  ('\u200Eميناء', _ltr),
  // The first letter alone counts.
  ('Harbor ميناء', _ltr),
  ('ميناء Harbor', _rtl),
  // What has marks of its own gives none, and is no end of the name.
  ('\u2068Harbor\u2069 ميناء', _rtl),
  ('ميناء \u2068Harbor\u2069', _rtl),
  ('\u2067ميناء\u2069 Harbor', _ltr),
];

/// Titles without marks, and the way all their letters go: null where they go both
/// ways, where there are none, and where the title is no single line.
const List<(String, TextDirection?)> _titles = [
  (_latin, _ltr),
  (_arabic, _rtl),
  ('נמל הזכוכית', _rtl),
  ('Стеклянная гавань', _ltr),
  ('काँच का बंदरगाह', _ltr),
  ('玻璃港', _ltr),
  // Mixed, whichever comes first: a sentence of the app with a name in it.
  ('Harbor ميناء', null),
  ('ميناء Harbor', null),
  ('Nimbus يعمل ببطء', null),
  ('7 موانئ (Harbor)', null),
  // Digits, signs and emoji are of no direction, whose ever they are.
  ('2049', null),
  ('٢٠٤٩', null),
  ('۲۰۴۹', null),
  ('', null),
  ('… – !', null),
  ('🌊', null),
  ('7 Harbors ٧', _ltr),
  ('٧ موانئ 7', _rtl),
  ('🌊 Harbor', _ltr),
  ('🌊 ميناء', _rtl),
  ('𞤀𞤁𞤂', _rtl),
  // Several lines, and marks round a part.
  ('Glass\nHarbor', null),
  ('ميناء\nالزجاج', null),
  ('Glass \u2068Harbor\u2069', null),
  ('ميناء \u2068الزجاج\u2069', null),
];

void main() {
  test('a marked name is turned where its first letter goes the other way than the page, and stands at the page’s start', () {
    for (final (name, own) in _names) {
      for (final page in TextDirection.values) {
        final way = NfOwnWay.on(page, _marked(name));
        final turned = own != null && own != page;
        expect(
          (way.textDirection, way.textAlign),
          turned ? (own, TextAlign.end) : (null, null),
          reason: '$name in ${page.name}',
        );
      }
    }
  });

  test('no other text is turned: without the marks, with words outside them, two names in one, several lines, marks that have no end', () {
    for (final name in [_latin, _arabic]) {
      final marked = _marked(name);
      for (final text in [
        '',
        name,
        _marked(''),
        '\u2068',
        '\u2069',
        '\u2068$name',
        '$name\u2069',
        ' $marked',
        '$marked ',
        '$marked · 2024',
        '2024 · $marked',
        '$marked $marked',
        '$marked › $marked',
        '$marked\n$marked',
        _marked('$name\n$name'),
        _marked('$name\u2068'),
        '$marked\u2069',
        // Marks that say the direction themselves are none of a name.
        '\u2066$name\u2069',
        '\u2067$name\u2069',
      ]) {
        for (final page in TextDirection.values) {
          final way = NfOwnWay.on(page, text);
          expect(
            (way.textDirection, way.textAlign),
            (null, null),
            reason: '${text.runes.toList()} in ${page.name}',
          );
        }
      }
    }
  });

  test('a title without marks is turned where all its letters go the other way than the page', () {
    for (final (title, own) in _titles) {
      for (final page in TextDirection.values) {
        final way = NfOwnWay.onName(page, title);
        expect(
          (way.textDirection, way.textAlign),
          own != null && own != page ? (own, TextAlign.end) : (null, null),
          reason: '$title in ${page.name}',
        );
        // A caption with the same words is not.
        final caption = NfOwnWay.on(page, title);
        expect((caption.textDirection, caption.textAlign), (null, null));
      }
    }
  });

  test('a title in marks is turned as every text in marks', () {
    for (final (name, _) in _names) {
      for (final text in [
        _marked(name),
        '${_marked(name)} · 2024',
        '${_marked(name)} ${_marked(name)}',
      ]) {
        for (final page in TextDirection.values) {
          final (title, any) = (
            NfOwnWay.onName(page, text),
            NfOwnWay.on(page, text),
          );
          expect(
            (title.textDirection, title.textAlign),
            (any.textDirection, any.textAlign),
            reason: '$name in ${page.name}',
          );
        }
      }
    }
  });

  testWidgets('it reads the page from the context', (tester) async {
    for (final page in TextDirection.values) {
      late BuildContext context;
      await pumpKit(
        tester,
        Builder(
          builder: (inside) {
            context = inside;
            return const SizedBox.shrink();
          },
        ),
        direction: page,
      );
      for (final name in [_latin, _arabic]) {
        for (final (read, said) in [
          (
            NfOwnWay.of(context, _marked(name)),
            NfOwnWay.on(page, _marked(name)),
          ),
          (NfOwnWay.ofName(context, name), NfOwnWay.onName(page, name)),
        ]) {
          expect(
            (read.textDirection, read.textAlign),
            (said.textDirection, said.textAlign),
          );
        }
      }
    }
  });

  testWidgets(
    'a name that fits on two lines lies where it lies without the turn, its short last line too',
    (tester) async {
      for (final (page, long, _) in _pages) {
        final name = _marked(long.split(' ').take(6).join(' '));
        Future<List<Rect>> lines({required bool turned}) async {
          await pumpKit(
            tester,
            Builder(
              builder: (context) {
                final way = NfOwnWay.of(context, name);
                return _narrow(
                  width: 260,
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: turned ? way.textDirection : null,
                    textAlign: turned ? way.textAlign : null,
                    style: context.nf.typography.titleM,
                  ),
                );
              },
            ),
            direction: page,
          );
          final paragraph = _paragraph(tester, name);
          expect(paragraph.didExceedMaxLines, isFalse);
          return _drawn(paragraph, 0, name.length);
        }

        final before = await lines(turned: false);
        expect(before, hasLength(2));
        expect((before[0].width - before[1].width).abs(), greaterThan(20));
        final after = await lines(turned: true);
        for (final (i, line) in after.indexed) {
          expect(line, rectMoreOrLessEquals(before[i], epsilon: 1));
        }
      }
    },
  );

  for (final (page, long, _) in _pages) {
    testWidgets(
      'a name in the middle of its room is cut at its own end too, and stays in the middle · ${page.name}',
      (tester) async {
        final mixed = '${page == _rtl ? 'مد' : 'Tide'} $long';
        for (final name in [_marked(long), long, mixed]) {
          await pumpKit(
            tester,
            Center(
              child: NfArtwork(
                url: null,
                kind: ArtworkKind.poster,
                width: 100,
                height: 150,
                fallbackTitle: name,
              ),
            ),
            direction: page,
          );
          final why = '${page.name}: $name';
          final said = tester.renderObject<RenderParagraph>(
            find.byType(RichText),
          );
          expect(said.didExceedMaxLines, isTrue, reason: why);
          expect(said.textAlign, TextAlign.center, reason: why);
          expect(said.textDirection == page, name == mixed, reason: why);
        }
      },
    );
  }

  testWidgets('a text is measured in the direction it is drawn in', (
    tester,
  ) async {
    for (final (page, long, _) in _pages) {
      late BuildContext context;
      await pumpKit(
        tester,
        Builder(
          builder: (inside) {
            context = inside;
            return const SizedBox.shrink();
          },
        ),
        direction: page,
      );
      const style = TextStyle(fontSize: 14);
      TextDirection measured(String text, {bool isName = false}) =>
          nfLabelLineOf(context, text, style, isName: isName).direction;
      final own = page == _rtl ? _ltr : _rtl;
      for (final isName in [false, true]) {
        expect(measured(_marked(long), isName: isName), own);
        expect(measured('${_marked(long)} · 2024', isName: isName), page);
      }
      expect(measured(long), page);
      expect(measured(long, isName: true), own);
    }
  });

  for (final place in _places) {
    for (final (page, long, short) in _pages) {
      testWidgets(
        'a long name that goes the other way is cut at its own end · ${place.what} · ${page.name}',
        (tester) async {
          RenderParagraph said(String name) =>
              _paragraph(tester, '$name${place.after}', place.inside);
          Future<void> pump(String name) => pumpKit(
            tester,
            place.shows(name),
            preset: place.preset,
            direction: page,
          );
          final why = '${page.name}: $long';
          final ownShort = page == _rtl ? 'مد' : 'Tide';

          // A title says itself which way it goes, a caption by its marks alone.
          for (final name in [_marked(long), if (!place.isCaption) long]) {
            await pump(name);
            expect(tester.takeException(), isNull, reason: why);
            final cut = said(name);
            expect(cut.didExceedMaxLines, isTrue, reason: why);
            final lines = _linesOf(cut, name);
            expect(lines, hasLength(place.lines), reason: why);
            final own = page == _rtl ? _ltr : _rtl;
            // Each line begins with a letter where the name's lines begin, so the
            // dots are at the other end.
            for (final (i, line) in lines.indexed) {
              expect(
                own == _ltr ? line.first.left : line.first.right,
                moreOrLessEquals(
                  own == _ltr ? line.all.left : line.all.right,
                  epsilon: 1,
                ),
                reason: '$why: line $i',
              );
            }
            // The first word is there, on the first line.
            expect(
              _drawn(cut, 0, name.indexOf(' ')).single.top,
              moreOrLessEquals(lines.first.all.top, epsilon: 1),
              reason: why,
            );
            // Its end is what is gone.
            expect(
              _drawn(cut, name.lastIndexOf(' ') + 1, name.length - 1),
              isEmpty,
              reason: why,
            );
            // Every line lies against the page's start.
            final room = cut.localToGlobal(Offset.zero) & cut.size;
            for (final (i, line) in lines.indexed) {
              final box = i == lines.length - 1 ? line.all : line.letters;
              expect(
                page == _rtl ? box.right : box.left,
                moreOrLessEquals(
                  page == _rtl ? room.right : room.left,
                  epsilon: 1,
                ),
                reason: '$why: line $i',
              );
            }
          }

          // A caption without the marks, and a title with letters of the page's
          // own language, are as the page has them.
          final kept = place.isCaption ? long : '$ownShort $long';
          await pump(kept);
          final plain = said(kept);
          expect(
            (plain.textDirection, plain.textAlign),
            (page, TextAlign.start),
            reason: why,
          );

          // A name that fits stands where one of the page's own language does.
          Rect lineOf(String name) => _drawn(
            said(name),
            0,
            name.length + place.after.length,
          ).reduce((a, b) => a.expandToInclude(b));
          double startOf(Rect line) => page == _rtl ? line.right : line.left;

          await pump(ownShort);
          final start = startOf(lineOf(ownShort));
          await pump(short);
          final bare = lineOf(short);
          await pump(_marked(short));
          final marked = lineOf(_marked(short));
          for (final line in [bare, marked]) {
            expect(
              startOf(line),
              moreOrLessEquals(start, epsilon: 1),
              reason: '$why: $short',
            );
          }
          // The bare caption isn't turned: the marked one lies where it lies.
          if (place.isCaption) {
            expect(
              marked,
              rectMoreOrLessEquals(bare, epsilon: 1),
              reason: '$why: $short',
            );
          }
        },
      );
    }
  }

  for (final direction in TextDirection.values) {
    testWidgets('the golden specimen is drawn whole · ${direction.name}', (
      tester,
    ) async {
      await pumpSpecimen(tester, const _Specimen(), direction: direction);
      expect(tester.takeException(), isNull);
    });
  }

  // A Latin and an Arabic name, each too long for its place: on either page both
  // begin with their first word and end in their own dots.
  kitGolden(
    'nf_own_way',
    () => const _Specimen(),
    presets: const [FormFactorPreset.phonePortrait],
  );
}

/// The two long names in a card, a page's header, a media row and a menu row.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 340,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            for (final name in [_latin, _arabic])
              NfPosterCard(
                artwork: rowArt,
                title: _marked(name),
                subtitle: _marked(name),
                onTap: _none,
              ),
          ],
        ),
        for (final (i, name) in [_latin, _arabic].indexed) ...[
          NfPageHeader(title: _marked(name), titleLines: 2),
          NfMediaRow(
            art: rowArt,
            title: _marked(name),
            subtitle: _marked(name),
            stopId: 'row.$i',
            onTap: _none,
          ),
          NfMenuRow(
            label: _marked(name),
            caption: _marked(name),
            onPressed: _none,
          ),
        ],
      ],
    ),
  );
}
