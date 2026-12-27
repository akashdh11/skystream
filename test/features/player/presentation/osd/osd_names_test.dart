// A text that has no room is cut in reading order on mpv's screen: its first
// letters stay, and the "…" stands behind the last one that does, on the side to
// which that one is read. So an English title in Arabic is "The Long Way…" at the
// right of the page, also with an episode behind it or a sentence round it, and
// never "…ong Way Down". The line itself goes with the page.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/common/sources/quiet_line.dart';
import 'package:skystream/features/player/presentation/osd/bars_scene.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_parts.dart';
import 'package:skystream/features/player/presentation/osd/panel/panel_face.dart';
import 'package:skystream/features/player/presentation/osd/panel/panel_pen.dart';
import 'package:skystream/features/player/presentation/osd/prompts_scene.dart';
import 'package:skystream/features/player/presentation/osd/toast_scene.dart';
import 'package:skystream/features/player/presentation/osd/torrent_scene.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/torrent_stats.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:nightfall/nightfall.dart' show NfToast;

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import 'osd_long_words.dart';

const _touch = OsdTouch();

typedef _Names = OsdScene? Function(
  OsdLook look,
  AppLocalizations l10n,
  String name,
);

/// Where the drawn window shows a name by itself.
final _places = <String, _Names>{
  'the title and the episode': (look, _, name) =>
      titleScene(look, (title: name, rest: name)),
  'the next episode': (look, l10n, name) => UpNextLayout(
    look,
    UpNextPrompt(title: name, about: name),
    l10n,
    bars: false,
    left: 9,
  ).scene(_touch),
  'the torrent': (look, l10n, name) => torrentScene(
    look,
    TorrentStats(name: name, speed: '1 MB/s', peers: '1 / 2', amount: '1 GB'),
    l10n,
    discsUp: false,
    noticeUp: false,
  ),
  'a row of the panel': (look, l10n, name) => OsdScene([
    ...PanelPen(look, l10n, touch: _touch, width: 300)
        .row(
          PaneRow(
            'a',
            WordsFace(title: name, line: QuietLine([QuietPart(name)])),
          ),
        )
        .draw(const Offset(20, 20)),
  ]),
};

/// The texts of [scene] that say [name].
List<OsdText> _saying(OsdScene scene, String name, OsdLook look) => [
  for (final it in shownIn([scene], look.measure))
    if (it.part case final OsdText text when wholeOf(text).contains(name)) text,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  const ltr = TextDirection.ltr, rtl = TextDirection.rtl;

  for (final MapEntry(key: where, value: scene) in _places.entries) {
    for (final (page, language, words, own) in const [
      (rtl, 'ar', Words.latin, ltr),
      (rtl, 'ar', Words.oneWord, ltr),
      (ltr, 'en', Words.arabic, rtl),
      // These go the page's way, whatever stands in them.
      (rtl, 'ar', Words.arabic, rtl),
      (rtl, 'ar', Words.arabicFirst, rtl),
      (rtl, 'ar', Words.latinFirst, rtl),
      (ltr, 'en', Words.latin, ltr),
      (ltr, 'en', Words.latinFirst, ltr),
    ]) {
      test('$where: ${words.name} in $language', () {
        final look = lookFor(small, direction: page);
        final l10n = lookupAppLocalizations(Locale(language));
        final texts = _saying(
          scene(look, l10n, words.title)!,
          words.title,
          look,
        );
        expect(texts, isNotEmpty);
        for (final text in texts) {
          expect(directionOfLines(text), page);
          expect(cutWrong(text, look.measure), isNull);
          expect(
            text.align,
            page == rtl ? OsdAlign.right : OsdAlign.left,
            reason: "the line stands at the page's start",
          );
          // A name in one script is the picture that the kit's `NfOwnWay` gives.
          if (words == Words.latinFirst || words == Words.arabicFirst) continue;
          final seen = seenOf(text, look.measure);
          if (seen.shown == seen.whole) continue;
          final last = asRead(text, look.measure).last;
          expect(last.any((it) => it.letter == '…'), isTrue, reason: '$last');
          expect((own == ltr ? last.last : last.first).letter, '…');
          final first = asRead(text, look.measure).first;
          expect((own == ltr ? first.first : first.last).at, 0);
        }
      });
    }
  }

  test('a title and the episode under it are each cut at their own end', () {
    for (final (page, language) in const [(ltr, 'en'), (rtl, 'ar')]) {
      final l10n = lookupAppLocalizations(Locale(language));
      for (final window in const [small, least, Size(1440, 810)]) {
        final look = lookFor(window, direction: page);
        for (final title in Words.values) {
          for (final name in Words.values) {
            final scene = titleScene(look, (
              title: title.title,
              rest: '${l10n.playerSeasonEpisode(2, 4)} · ${name.title}',
            ));
            final reason =
                '$language ${window.width} ${title.name} ${name.name}';
            final texts = _saying(scene, '', look);
            expect(texts, hasLength(2), reason: reason);
            for (final text in texts) {
              expect(directionOfLines(text), page, reason: reason);
              expect(cutWrong(text, look.measure), isNull, reason: reason);
            }
          }
        }
      }
    }
  });

  test('a title that fits stays whole, whatever the episode is called', () {
    final look = lookFor(small, direction: rtl);
    final number = lookupAppLocalizations(const Locale('ar'))
        .playerSeasonEpisode(2, 4);
    const title = 'Harbour Lights';
    final scene = titleScene(look, (
      title: title,
      rest: '$number · ${Words.latin.title}',
    ));
    String readOf(String name) => asRead(
      _saying(scene, name, look).single,
      look.measure,
    ).single.map((it) => it.letter).join();
    expect(readOf(title), 'HarbourLights');
    // From left to right: the name as far as it goes with its "…", and the number
    // at the right, where the page starts.
    final read = readOf(Words.latin.title);
    expect(read, startsWith('TheLongWay'));
    final dots = read.indexOf('…');
    expect(dots, greaterThan(0));
    expect(read.substring(dots + 1), isNot(contains('…')));
    expect(read.substring(0, dots), isNot(contains('·')));
    for (final letter in number.replaceAll(' ', '').split('')) {
      expect(read.substring(dots), contains(letter), reason: read);
    }
  });

  test('a sign at the end of a name stays there', () {
    const name = 'WHAT IF...?';
    final look = lookFor(small, direction: rtl);
    final l10n = lookupAppLocalizations(const Locale('ar'));
    final pen = PanelPen(look, l10n, touch: _touch, width: 300);
    for (final (where, scene) in [
      (
        'a season among the chips',
        OsdScene(
          pen.chip(
            'a',
            name,
            Offset.zero & Size(pen.chipWidth(name, isOn: true), 32),
            isOn: true,
          ),
        ),
      ),
      (
        'the series over the end',
        endedScene(
          look,
          const EndedPrompt(above: name, said: '-'),
          touch: _touch,
          l10n: l10n,
        ),
      ),
    ]) {
      final text = _saying(scene, name, look).single;
      final read = asRead(text, look.measure).single;
      expect(read.map((it) => it.letter).join(), 'WHATIF...?', reason: where);
    }
  });

  test('a sentence of the app goes with the page, whatever begins it', () {
    for (final (page, language) in const [(ltr, 'en'), (rtl, 'ar')]) {
      final look = lookFor(small, direction: page);
      final l10n = lookupAppLocalizations(Locale(language));
      for (final words in Words.values) {
        for (final scene in [
          toastScene(
            look,
            NfToast('${words.title}: ${l10n.playerReconnecting}'),
            mode: ChromeMode.hidden,
            panelUp: false,
          ),
          endedScene(
            look,
            EndedPrompt(said: l10n.playerFinished(words.title)),
            touch: _touch,
            l10n: l10n,
          ),
        ]) {
          for (final text in _saying(scene, words.title, look)) {
            final reason = '$language ${words.name}';
            expect(directionOfLines(text), page, reason: reason);
            expect(cutWrong(text, look.measure), isNull, reason: reason);
          }
        }
      }
    }
  });

  test('a text is as wide as it is measured', () {
    // A sign beside a Latin letter is kerned one way only, so what is measured in
    // one direction and drawn in the other would be cut in a room of its own size.
    for (final page in TextDirection.values) {
      final look = lookFor(small, direction: page);
      final style = look.metrics.said;
      for (final words in Words.values) {
        for (final said in [words.title, look.own(words.title)]) {
          final width = look.widthOf(said, style);
          final text = look.text(said, style, at: Offset.zero, width: width);
          final seen = seenOf(text, look.measure);
          expect(seen.dots, Dots.none, reason: '${page.name} ${words.name}');
          expect(
            width,
            closeTo(look.fit(said, style, room: 1e5).width, 0.01),
            reason: '${page.name} ${words.name}',
          );
        }
      }
    }
  });
}
