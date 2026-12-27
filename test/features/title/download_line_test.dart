// Presses on Download one after the other, faster than a source is found: every
// one of them counts, its row shows that at once, and what can't be taken is said.
// Every address is synthetic, and nothing is fetched.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/background/network_is_metered_provider.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadCheck, DownloadId;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/widgets/focus_follow.dart' show stopIdOf;
import 'package:skystream/features/title/presentation/download_control.dart'
    show titleDownloadStop;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'support/download_support.dart' show downloadButton;
import 'support/downloads_page.dart';
import 'support/sources_fakes.dart' show skyLoaded;
import 'support/title_fakes.dart';

final _l10n = AppLocalizationsEn();

StreamResult _link(String source) =>
    StreamResult(url: 'https://cdn.test/$source.mkv', source: source);

final _two = [_link('One'), _link('Two')];

LoadedTitle _series() => skyLoaded(
  title: 'Glass Harbor',
  type: MultimediaContentType.series,
  episodes: [
    for (var n = 1; n < 7; n++)
      Episode(
        name: 'Low Tide $n',
        url: 'https://site.test/s1e$n',
        season: 1,
        episode: n,
      ),
  ],
);

final class _Line {
  _Line(this.tester, this.page);

  final WidgetTester tester;
  final DownloadsPage page;

  static Future<_Line> open(
    WidgetTester tester, {
    Future<bool> Function()? isMetered,
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
  }) async => _Line(
    tester,
    await DownloadsPage.open(
      tester,
      _series(),
      preset: preset,
      more: [
        networkIsMeteredProvider.overrideWithValue(
          isMetered ?? () async => false,
        ),
      ],
    ),
  );

  /// A press on the download of [episode], and 400 ms to the next one.
  Future<void> press(int episode) async {
    await tester.tap(downloadButton(episode));
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// What a screen reader says of the download of [episode], without its name.
  String says(int episode) => tester
      .widget<NfIconButton>(downloadButton(episode))
      .name!
      .split(', ')
      .first;

  List<String> get all => [for (var n = 1; n < 7; n++) says(n)];

  /// What was asked for: the episode, the link it has, and the one it is to find
  /// one like.
  List<(String, String?, String?)> get asked => [
    for (final it in page.downloads.requests)
      (it.episode!.url.split('/').last, it.link?.source, it.like?.source),
  ];

  int get providerCalls => page.page.calls.providerCalls.length;

  Future<void> pick(String source) async {
    await tester.tap(find.widgetWithText(NfMenuRow, source));
    await page.rest();
  }

  void leave() => tester
      .state<NavigatorState>(find.byType(Navigator).last)
      .pushReplacement(
        PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
      )
      .ignore();

  Future<void> quiet() async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('two presses while the first one looks for its source: both rows '
      'show it at once, and both are saved from the one pick', (tester) async {
    final line = await _Line.open(tester);
    await tester.tap(downloadButton(1));
    await tester.pump();
    expect(line.says(1), _l10n.downloadIsStarting);
    expect(line.page.isOpen, isFalse, reason: 'the others can be pressed');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(downloadButton(2));
    await tester.pump();
    expect(line.says(2), _l10n.downloadIsQueued);
    expect(line.providerCalls, 1);

    await line.page.send(_two);
    expect(find.textContaining(_l10n.titleDownloadFirstOf(2)), findsOneWidget);
    await line.pick('Two');
    expect(line.asked, [('s1e1', 'Two', null), ('s1e2', null, 'Two')]);
    expect(find.text(_l10n.titleDownloadsBegun(2)), findsOneWidget);
    expect(line.providerCalls, 1);
    await line.quiet();
  });

  testWidgets('five within two seconds: all five, in their order', (
    tester,
  ) async {
    final line = await _Line.open(tester);
    for (final n in [3, 1, 2, 5, 4]) {
      await line.press(n);
    }
    expect(line.all, [
      _l10n.downloadIsQueued,
      _l10n.downloadIsQueued,
      _l10n.downloadIsStarting,
      _l10n.downloadIsQueued,
      _l10n.downloadIsQueued,
      _l10n.download,
    ]);
    await line.page.send(_two);
    await line.pick('One');
    expect(line.asked, [
      ('s1e3', 'One', null),
      ('s1e1', null, 'One'),
      ('s1e2', null, 'One'),
      ('s1e5', null, 'One'),
      ('s1e4', null, 'One'),
    ]);
    expect(find.text(_l10n.titleDownloadsBegun(5)), findsOneWidget);
    await line.quiet();
  });

  testWidgets('five in the second after the pick, before the first has begun', (
    tester,
  ) async {
    var isMetered = Completer<bool>();
    final line = await _Line.open(tester, isMetered: () => isMetered.future);
    await line.press(1);
    await line.page.send(_two);
    await tester.tap(find.widgetWithText(NfMenuRow, 'Two'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    for (final n in [2, 3, 4, 5]) {
      await tester.tap(downloadButton(n));
      await tester.pump(const Duration(milliseconds: 80));
      expect(line.says(n), _l10n.downloadIsQueued);
    }
    expect(line.page.downloads.requests, isEmpty);
    isMetered.complete(false);
    isMetered = Completer()..complete(false);
    await line.page.rest();
    expect(line.asked, [
      ('s1e1', 'Two', null),
      for (final n in [2, 3, 4, 5]) ('s1e$n', null, 'Two'),
    ]);
    expect(line.providerCalls, 1);
    await line.quiet();
  });

  testWidgets('once a source is known no list comes up', (tester) async {
    final line = await _Line.open(tester);
    await line.press(1);
    await line.page.send(_two);
    await line.pick('Two');
    for (final n in [2, 3]) {
      await line.press(n);
    }
    await line.page.send(_two);
    expect(find.byType(NfMenuRow), findsNothing);
    expect(line.asked, [
      ('s1e1', 'Two', null),
      ('s1e2', 'Two', null),
      ('s1e3', null, 'Two'),
    ]);
    await line.quiet();
  });

  testWidgets(
    'a row never looks free between the press and the queue, which the '
    'page hears of later, and a press then changes nothing',
    (tester) async {
      final line = await _Line.open(tester);
      line.page.downloads.tellsAfter = const Duration(milliseconds: 900);
      await line.press(1);
      await line.press(2);
      await line.page.send(_two);
      await tester.tap(find.widgetWithText(NfMenuRow, 'Two'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 25));
        expect(line.says(1), isNot(_l10n.download), reason: '${i * 25} ms');
        expect(line.says(2), isNot(_l10n.download), reason: '${i * 25} ms');
        if (i == 25) await tester.tap(downloadButton(2));
      }
      expect(line.asked, hasLength(2));
      expect(line.providerCalls, 1);
      expect(line.page.isOpen, isFalse);
      await line.quiet();
      expect(line.says(2), _l10n.downloadIsQueued);
    },
  );

  for (final after in [null, const Duration(milliseconds: 100)]) {
    testWidgets(
      'one that is taken back at once is free at once, where the page '
      'hears of the queue ${after == null ? 'at once' : 'later'}',
      (tester) async {
        final line = await _Line.open(tester);
        line.page.downloads.tellsAfter = after;
        await line.press(1);
        await line.page.send([_link('One')]);
        final id = line.page.downloads.requests.single;
        line.page.downloads.put(DownloadId.of(id.item, id.episode), null);
        await tester.pump(after ?? Duration.zero);
        await tester.pump();
        expect(line.says(1), _l10n.download);
        await line.press(1);
        expect(line.providerCalls, 2);
        await line.page.send([_link('One')]);
        expect(line.asked, hasLength(2));
        await line.quiet();
      },
    );
  }

  testWidgets('a start that takes a second opens nothing: the row says it', (
    tester,
  ) async {
    final line = await _Line.open(tester);
    line.page.downloads.onCheck = (_) =>
        Future.delayed(const Duration(seconds: 1), () => const DownloadCheck());
    await line.press(1);
    await line.page.send([_link('One')]);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(line.page.isOpen, isFalse, reason: '${i * 50} ms');
      expect(line.says(1), isNot(_l10n.download), reason: '${i * 50} ms');
    }
    expect(line.asked, hasLength(1));
    await line.quiet();
  });

  testWidgets('a source that none has been found for is said, and the next one '
      'has its turn', (tester) async {
    final line = await _Line.open(tester);
    await line.press(1);
    await line.press(2);
    await line.page.send(const []);
    expect(find.text(_l10n.noStreamsFound), findsOneWidget);
    expect(find.textContaining('S1 E1'), findsWidgets);
    await line.page.tap(_l10n.close);
    expect(line.says(1), _l10n.download);
    expect(line.says(2), _l10n.downloadIsStarting);
    expect(line.providerCalls, 2);
    await line.page.send([_link('One')]);
    expect(line.asked, [('s1e2', 'One', null)]);
    await line.quiet();
  });

  testWidgets('who goes back from the list wants none of them', (tester) async {
    final line = await _Line.open(tester);
    await line.press(1);
    await line.press(2);
    await line.page.send(_two);
    await tester.binding.handlePopRoute();
    await line.page.rest();
    expect(line.all, everyElement(_l10n.download));
    expect(line.asked, isEmpty);
    expect(line.providerCalls, 1);
  });

  group('a press on one that is taken', () {
    testWidgets('right after the first is the second of a double press', (
      tester,
    ) async {
      final line = await _Line.open(tester);
      await line.press(1);
      await line.press(1);
      expect(line.page.isOpen, isFalse);
      expect(line.says(1), _l10n.downloadIsStarting);
      expect(line.providerCalls, 1);
      await line.page.send([_link('One')]);
      expect(line.asked, hasLength(1));
      await line.quiet();
    });

    testWidgets('says what it waits for, and Cancel takes it back', (
      tester,
    ) async {
      final line = await _Line.open(tester);
      await line.press(1);
      await line.press(2);
      await line.press(3);
      await line.page.rest();
      await tester.tap(downloadButton(2));
      await line.page.rest();
      expect(find.text(_l10n.downloadIsQueued), findsOneWidget);
      await line.page.tap(_l10n.cancel);
      expect(line.says(2), _l10n.download);

      await tester.tap(downloadButton(1));
      await line.page.rest();
      expect(find.text(_l10n.resolving), findsOneWidget);
      await line.page.tap(_l10n.cancel);
      expect(
        line.page.page.calls.providerCalls.first.scope.isCancelled,
        isTrue,
      );
      expect(line.says(1), _l10n.download);
      expect(line.says(3), _l10n.downloadIsStarting);
      await line.page.send([_link('One')]);
      expect(line.asked, [('s1e3', 'One', null)]);
      await line.quiet();
    });

    for (final (row, says) in [
      (1, _l10n.resolving),
      (2, _l10n.downloadIsQueued),
    ]) {
      testWidgets('closes by itself once the links are there: "$says"', (
        tester,
      ) async {
        final line = await _Line.open(tester);
        await line.press(1);
        await line.press(2);
        await line.page.rest();
        await tester.tap(downloadButton(row));
        await line.page.rest();
        expect(find.text(says), findsOneWidget);
        await line.page.send(_two);
        expect(find.text(says), findsNothing);
        expect(find.byType(NfMenuRow), findsNWidgets(2));
        await line.pick('One');
        expect(line.asked, hasLength(2));
        await line.quiet();
      });
    }
  });

  group('who leaves the page meanwhile', () {
    testWidgets('gets them all, from the first source there is', (
      tester,
    ) async {
      final line = await _Line.open(tester);
      await line.press(1);
      await line.press(2);
      line.leave();
      await line.page.rest();
      await line.page.send(_two);
      expect(line.asked, [('s1e1', 'One', null), ('s1e2', null, 'One')]);
      expect(find.text(_l10n.titleDownloadsBegun(2)), findsOneWidget);
      await line.quiet();
    });

    testWidgets('is told of the one that no source has been found for', (
      tester,
    ) async {
      final line = await _Line.open(tester);
      await line.press(1);
      line.leave();
      await line.page.rest();
      await line.page.send(const []);
      expect(find.text(_l10n.libraryDownloadFailed), findsOneWidget);
      expect(find.textContaining(_l10n.noStreamsFound), findsOneWidget);
      await line.quiet();
    });

    testWidgets('is told where something had to be asked first', (
      tester,
    ) async {
      final line = await _Line.open(tester, isMetered: () async => true);
      await line.press(1);
      await line.press(2);
      line.leave();
      await line.page.rest();
      await line.page.send(_two);
      expect(line.asked, isEmpty);
      expect(find.text(_l10n.titleDownloadsBegunSome(0, 2)), findsOneWidget);
      await line.quiet();
    });
  });

  testWidgets('on a TV the focus stays where the person has gone while it '
      'begins', (tester) async {
    final isMetered = Completer<bool>();
    final page = await DownloadsPage.open(
      tester,
      skyLoaded(title: 'Glass Harbor', episodes: episodesOf(1)),
      preset: FormFactorPreset.tv,
      more: [
        networkIsMeteredProvider.overrideWithValue(() => isMetered.future),
      ],
    );
    await page.begin(_two);
    await press(tester, 'O');
    await tester.pump(const Duration(milliseconds: 600));
    expectFocus(titleDownloadStop);
    await press(tester, 'L');
    final gone = FocusManager.instance.primaryFocus;
    expect(stopIdOf(gone), isNot(titleDownloadStop));
    isMetered.complete(false);
    await page.rest();
    expect(page.downloads.requests, hasLength(1));
    expect(FocusManager.instance.primaryFocus, same(gone));
    await tester.pump(const Duration(seconds: 10));
  });
}
