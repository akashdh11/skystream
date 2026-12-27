// Plan 4E (Task 4E-5): one press asks a title's provider for its links, under
// "Resolving…", and gives back the one a person wants.
//
// Every address is synthetic.
import 'dart:async' show Completer, unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey, MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfIcons,
        NfMenuRow,
        NfSheetSurface,
        NfSideSheetSurface,
        NfSpinner,
        confirmNf;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionCancelled, ExtensionFailed, ExtensionTimedOut;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/link_looks.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadCheck, DownloadProblem;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings, QualityPreference, playerSettingsProvider;
import 'package:skystream/features/title/application/provider_links.dart';
import 'package:skystream/features/title/presentation/pick_link.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';
import 'support/sources_fakes.dart';

final _l10n = AppLocalizationsEn();

StreamResult _link(String source, {int? quality, bool bad = false}) =>
    StreamResult(
      url: 'https://cdn.test/${bad ? 'bad' : 'good'}/${source.hashCode}.mkv',
      source: source,
      quality: quality,
    );

/// A purpose that takes no link whose address holds "/bad/".
final _picky = LinkPurpose(
  title: _l10n.titleSelectSource,
  icon: NfIcons.download,
  problem: (link) => link.url.contains('/bad/') ? "Can't be saved." : null,
  noneWillDo: 'None of these can be saved.',
);

const _presets = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.tabletPortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

/// A page with two stops, the lower of which asks.
class _Page {
  _Page(this.tester);

  final WidgetTester tester;
  final calls = FakeSourcesCalls();

  /// The label of each answer, or null, in the order they came.
  final answers = <String?>[];
  late BuildContext context;

  /// What the page does with an answer, as 4E-7 opens the next dialog.
  void Function(PickedLink? picked)? then;

  Future<void> pump({
    FormFactorPreset preset = FormFactorPreset.desktop,
    Locale? locale,
    bool reduceMotion = false,
    PlayerSettings settings = const PlayerSettings(),
  }) async {
    await pumpAppScreen(
      tester,
      Center(
        child: Builder(
          builder: (context) {
            this.context = context;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TestStop('above'),
                TestStop('ask', autofocus: true, onActivate: ask),
              ],
            );
          },
        ),
      ),
      preset: preset,
      locale: locale,
      reduceMotion: reduceMotion,
      overrides: [
        ...sourcesOverrides(calls),
        playerSettingsProvider.overrideWithBuild((_, _) => settings),
      ],
    );
    await tester.pump();
  }

  void ask() => unawaited(
    askForLink(context, SourcesRequest(title: skyLoaded()), _picky).then((
      picked,
    ) {
      answers.add(picked?.label);
      then?.call(picked);
    }),
  );

  /// Presses the stop that asks, and lets the dialog come.
  Future<void> open() async {
    await press(tester, 'O');
    await wait(600);
  }

  Future<void> answer(List<StreamResult> links, {bool played = false}) async {
    calls.providerCalls.last.answer(links, screenTookPlay: played);
    await settle();
  }

  Future<void> fail(Object failure) async {
    calls.providerCalls.last.fail(failure);
    await settle();
  }

  Future<void> wait(int milliseconds) async {
    await tester.pump();
    await tester.pump(Duration(milliseconds: milliseconds));
  }

  /// Lets an answer in and what it opens come to rest. Never `pumpAndSettle`: a
  /// spinner is never still.
  Future<void> settle() async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  bool get isOpen => find.text('Resolving…').evaluate().isNotEmpty;
}

Finder _row(String label) => find.widgetWithText(NfMenuRow, label);
Finder _button(String label) => find.widgetWithText(NfButton, label);

void main() {
  setUpAll(loadAppTestFonts);

  // What the quality setting asks: Wi-Fi's, or mobile data's.
  const network = MethodChannel('dev.fluttercommunity.plus/connectivity');
  setUp(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(network, (_) async => ['wifi']),
  );
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(network, null),
  );

  for (final preset in _presets) {
    group('on $preset', () {
      testWidgets('it says that it asks, and one link that will do is the '
          'answer, also among others that won\'t', (tester) async {
        for (final links in [
          [_link('One')],
          [_link('No', bad: true), _link('One'), _link('No 2', bad: true)],
        ]) {
          final page = _Page(tester);
          await page.pump(preset: preset);
          await page.open();
          expect(page.isOpen, isTrue);
          expect(find.byType(NfSpinner), findsOneWidget);
          expect(page.calls.providerCalls.single.url, contains('site.test'));
          expectFocus('alert.cancel');
          await page.answer(links);
          expect(page.answers, ['One']);
          expect(page.isOpen, isFalse);
          expect(find.byType(NfMenuRow), findsNothing);
          expectFocus('ask');
          expect(tester.binding.hasScheduledFrame, isFalse);
        }
      });

      testWidgets('of several a person picks one, in the player\'s order, and '
          'those that won\'t do stand last with their reason', (tester) async {
        final page = _Page(tester);
        await page.pump(
          preset: preset,
          settings: const PlayerSettings(
            wifiQuality: QualityPreference.q1080,
            mobileQuality: QualityPreference.q1080,
          ),
        );
        await page.open();
        await page.answer([
          _link('Bad 1080p', quality: 1080, bad: true),
          _link('Low 480p', quality: 480),
          _link('High 1080p', quality: 1080),
        ]);
        expect(find.text(_l10n.titleSelectSource), findsOneWidget);
        expect(page.answers, isEmpty);
        expect(
          [
            for (final row in tester.widgetList<NfMenuRow>(
              find.byType(NfMenuRow),
            ))
              (row.label, row.caption, row.onPressed != null),
          ],
          [
            ('High 1080p', 'cdn.test', true),
            ('Low 480p', 'cdn.test', true),
            ('Bad 1080p', "Can't be saved.", false),
          ],
        );
        expectFocus('pick-link.0');
        // The one that won't do is reached and read; OK does nothing there.
        await press(tester, 'DD');
        expectFocus('pick-link.2');
        await press(tester, 'O');
        await page.settle();
        expect(page.answers, isEmpty);
        await press(tester, 'U');
        expectFocus('pick-link.1');
        await press(tester, 'O');
        await page.settle();
        expect(page.answers, ['Low 480p']);
        expectFocus('ask');
      });

      testWidgets('what goes wrong is said, and Retry asks again in the same '
          'dialog', (tester) async {
        final page = _Page(tester);
        await page.pump(preset: preset);
        await page.open();
        await page.fail(
          const ExtensionTimedOut(skyPlugin, Duration(seconds: 5)),
        );
        expect(page.isOpen, isFalse);
        expect(_button('Close'), findsOneWidget);
        expectFocus('alert.retry');
        await press(tester, 'O');
        await page.wait(600);
        expect(page.isOpen, isTrue);
        expect(page.calls.providerCalls, hasLength(2));
        expectFocus('alert.cancel');

        // It has none.
        await page.answer(const []);
        expect(find.text('No sources found'), findsOneWidget);
        expectFocus('alert.retry');
        await press(tester, 'O');
        await page.wait(600);

        // The extension was removed or started anew: nobody here cancelled.
        await page.fail(const ExtensionCancelled(skyPlugin));
        expect(_button('Retry'), findsOneWidget);
        await press(tester, 'O');
        await page.wait(600);
        await page.answer([_link('One')]);
        expect(page.answers, ['One']);
        expect(page.calls.providerCalls, hasLength(4));
        expectFocus('ask');
      });
    });
  }

  testWidgets('when none will do it says so at once, with Close alone', (
    tester,
  ) async {
    final page = _Page(tester);
    await page.pump();
    await page.open();
    await page.answer([_link('A', bad: true), _link('B', bad: true)]);
    expect(find.text('None of these can be saved.'), findsOneWidget);
    expect(find.byType(NfButton), findsOneWidget);
    expect(find.byType(NfMenuRow), findsNothing);
    expectFocus('alert.close');
    await press(tester, 'O');
    await page.settle();
    expect(page.answers, [null]);
    expectFocus('ask');
  });

  testWidgets('every way out ends the asking, and what comes after it opens '
      'nothing', (tester) async {
    for (final way in ['cancel', 'back', 'escape']) {
      final page = _Page(tester);
      await page.pump();
      await page.open();
      final call = page.calls.providerCalls.single;
      expect(call.scope.isCancelled, isFalse);
      // A tap beside it does nothing while it waits.
      await tester.tapAt(const Offset(4, 4));
      await page.wait(300);
      expect(page.isOpen, isTrue);
      switch (way) {
        case 'cancel':
          await tester.tap(_button('Cancel'));
        case 'back':
          await tester.binding.handlePopRoute();
        case 'escape':
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      }
      await tester.pump();
      expect(call.scope.isCancelled, isTrue, reason: way);
      // While the dialog fades out, when a pop would close the page.
      await tester.pump(const Duration(milliseconds: 20));
      call.answer([_link('One'), _link('Two')]);
      await page.settle();
      expect(page.answers, [null], reason: way);
      expect(find.byType(NfMenuRow), findsNothing);
      expect(find.byType(NfButton), findsNothing);
      expectFocus('ask');
    }
  });

  testWidgets('a page that goes ends the asking', (tester) async {
    final page = _Page(tester);
    await page.pump();
    await page.open();
    await tester.pumpWidget(const SizedBox());
    final call = page.calls.providerCalls.single;
    expect(call.scope.isCancelled, isTrue);
    call.answer([_link('One')]);
    await tester.pump();
    expect(page.answers, isEmpty);
  });

  testWidgets('a plugin\'s own screen that took Play ends it in silence, '
      'whatever else came', (tester) async {
    for (final links in [
      const <StreamResult>[],
      [_link('One'), _link('Two')],
    ]) {
      final page = _Page(tester);
      await page.pump();
      await page.open();
      await page.answer(links, played: true);
      expect(page.answers, [null]);
      expect(find.byType(NfButton), findsNothing);
      expect(find.byType(NfMenuRow), findsNothing);
      expectFocus('ask');
    }
  });

  testWidgets('two presses in one frame ask once', (tester) async {
    final page = _Page(tester);
    await page.pump();
    page
      ..ask()
      ..ask();
    await page.wait(600);
    expect(page.calls.providerCalls, hasLength(1));
    expect(page.answers, [null]);
    page.ask();
    await tester.pump();
    expect(page.calls.providerCalls, hasLength(1), reason: 'it is covered');
  });

  testWidgets('the list takes no pick in its first half second', (
    tester,
  ) async {
    final page = _Page(tester);
    await page.pump(preset: FormFactorPreset.tv);
    await press(tester, 'O');
    page.calls.providerCalls.single.answer([_link('One'), _link('Two')]);
    // The second OK on Play, with a provider that answers at once.
    await page.wait(200);
    expectFocus('pick-link.0');
    await press(tester, 'O');
    await page.wait(100);
    expect(page.answers, isEmpty);
    expect(_row('One'), findsOneWidget);
    await page.wait(500);
    await press(tester, 'O');
    await page.settle();
    expect(page.answers, ['One']);
  });

  testWidgets('Enter held from Play on picks nothing', (tester) async {
    final page = _Page(tester);
    await page.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    page.calls.providerCalls.single.answer([_link('One'), _link('Two')]);
    for (var i = 0; i < 40; i++) {
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await page.settle();
    expect(page.answers, isEmpty);
    expect(page.calls.providerCalls, hasLength(1));
    expect(_row('One'), findsOneWidget);
  });

  testWidgets('a very long name fits at twice the text size, and is heard '
      'whole', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    final long = 'A name without an end ' * 12;
    for (final preset in _presets) {
      final page = _Page(tester);
      await page.pump(preset: preset);
      await page.open();
      await page.answer([_link(long), _link('Two'), _link('No', bad: true)]);
      // Nothing overflows: that would fail the test by itself.
      expect(
        tester.getSemantics(_row(long.trim())).label,
        '${long.trim()}, cdn.test',
        reason: '$preset',
      );
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  testWidgets('a file\'s name shows to its last mark, in a side sheet as wide as '
      'all others, and no row moves as its site answers', (tester) async {
    const file =
        'The.Other.Valley.S01E01.2160p.UHD.BluRay.REMUX.DV.HDR10.x265-HARBOUR';
    for (final (preset, width) in [
      (FormFactorPreset.phonePortrait, 390.0),
      (FormFactorPreset.tabletLandscape, 400.0),
      (FormFactorPreset.desktop, 400.0),
      (FormFactorPreset.tv, 360.0),
    ]) {
      for (final textScale
          in preset == FormFactorPreset.tv ? [1.0] : [1.0, 2.0]) {
        final why = '${preset.name} at $textScale';
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final page = _Page(tester);
        await page.pump(preset: preset);
        await page.open();
        await page.answer([_link(file), _link('Two'), _link('No', bad: true)]);
        final name = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.text(file), matching: find.byType(RichText)),
        );
        expect(name.didExceedMaxLines, isFalse, reason: why);
        final [row, two, _] = [
          for (final label in [file, 'Two', 'No']) tester.getRect(_row(label)),
        ];
        // Each row is as high as what it says, and they lie under each other.
        expect(row.height, greaterThan(two.height), reason: why);
        expect(two.top, moreOrLessEquals(row.bottom), reason: why);
        final list = tester.getRect(find.byType(ListView));
        expect(list.width, inInclusiveRange(width - 56, width), reason: why);
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('a button takes no press in its first half second, and keeps the '
      'focus; Back always works', (tester) async {
    final page = _Page(tester);
    await page.pump(preset: FormFactorPreset.tv);
    // A second OK on Play.
    await press(tester, 'O');
    await page.wait(200);
    expectFocus('alert.cancel');
    await press(tester, 'O');
    expect(page.isOpen, isTrue);
    expectFocus('alert.cancel');
    // The Cancel that comes just as the provider fails.
    await page.wait(600);
    page.calls.providerCalls.last.fail(
      const ExtensionFailed(skyPlugin, 'no luck'),
    );
    await page.wait(100);
    expectFocus('alert.retry');
    await press(tester, 'O');
    expect(page.calls.providerCalls, hasLength(1));
    await page.wait(500);
    await press(tester, 'O');
    await tester.pump();
    expect(page.calls.providerCalls, hasLength(2));
    await tester.binding.handlePopRoute();
    await page.settle();
    expect(page.answers, [null]);
  });

  testWidgets('an answer waits for what lies over the dialog, a site\'s check '
      'for one', (tester) async {
    for (final (name, answer) in <(String, void Function(FakeProviderCall))>[
      ('one', (call) => call.answer([_link('One')])),
      ('two', (call) => call.answer([_link('One'), _link('Two')])),
      ('none', (call) => call.answer(const [])),
      ('failure', (call) => call.fail(const ExtensionCancelled(skyPlugin))),
      ('played', (call) => call.answer(const [], screenTookPlay: true)),
    ]) {
      final page = _Page(tester);
      await page.pump();
      await page.open();
      unawaited(
        confirmNf(page.context, title: 'A check', body: '', confirmLabel: 'Go'),
      );
      await page.settle();
      answer(page.calls.providerCalls.single);
      await page.settle();
      expect(find.text('A check'), findsOneWidget, reason: name);
      expect(page.isOpen, isTrue, reason: name);
      expect(page.answers, isEmpty, reason: name);
      await tester.tap(_button('Go'));
      await page.settle();
      expect(find.text('A check'), findsNothing, reason: name);
      expect(page.isOpen, isFalse, reason: name);
      expect(page.answers, switch (name) {
        'one' => ['One'],
        'played' => [null],
        _ => isEmpty,
      }, reason: name);
      expect(
        find.byType(NfMenuRow),
        name == 'two' ? findsNWidgets(2) : findsNothing,
        reason: name,
      );
      expect(
        _button('Retry'),
        name == 'none' || name == 'failure' ? findsOneWidget : findsNothing,
        reason: name,
      );
    }
  });

  testWidgets('between the dialog, the list and what the page opens next the '
      'page is never seen, and at the end the focus is where it began', (
    tester,
  ) async {
    final page = _Page(tester);
    page.then = (picked) => unawaited(
      confirmNf(
        page.context,
        title: 'Download ${picked!.label}?',
        body: '',
        confirmLabel: 'Go',
      ),
    );
    await page.pump(preset: FormFactorPreset.tv);
    await page.open();
    page.calls.providerCalls.single.answer([_link('One'), _link('Two')]);
    final seen = <String?>{};
    Future<void> watch() async {
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        seen.add(focusedStopId());
      }
    }

    // The list takes no pick in its first half second.
    await watch();
    await watch();
    expectFocus('pick-link.0');
    await press(tester, 'O', between: Duration.zero);
    await watch();
    expect(find.text('Download One?'), findsOneWidget);
    expect(seen, isNot(contains('ask')));
    expect(seen, isNot(contains('above')));
    await tester.binding.handlePopRoute();
    await page.settle();
    expectFocus('ask');
  });

  testWidgets('a pick by finger or mouse closes the list once; Back and a tap '
      'beside it pick nothing', (tester) async {
    for (final preset in _presets) {
      final page = _Page(tester);
      await page.pump(preset: preset);
      await page.open();
      await page.answer([_link('One'), _link('Two')]);
      await tester.tap(_row('Two'));
      await tester.tap(_row('One'), warnIfMissed: false);
      await page.settle();
      expect(page.answers, ['Two']);
      for (final leave in [
        tester.binding.handlePopRoute,
        () => tester.tapAt(const Offset(4, 4)),
      ]) {
        page.answers.clear();
        page.ask();
        await page.wait(600);
        await page.answer([_link('One'), _link('Two')]);
        expect(_row('One'), findsOneWidget);
        await leave();
        await page.settle();
        expect(page.answers, [null], reason: '$preset');
        expect(find.byType(NfMenuRow), findsNothing);
        expect(find.byType(TestStop), findsNWidgets(2));
      }
    }
  });

  testWidgets(
    'a list of 300 builds what shows, and a remote gets to each link, '
    'also to those that won\'t do',
    (tester) async {
      for (final preset in _presets) {
        final page = _Page(tester);
        await page.pump(preset: preset);
        await page.open();
        await page.answer([
          for (var i = 0; i < 300; i++) _link('Link $i', bad: i.isOdd),
        ]);
        expect(find.byType(NfMenuRow).evaluate().length, lessThan(30));
        final list = tester.getRect(find.byType(ListView));
        if (preset == FormFactorPreset.phonePortrait) {
          expect(list.top, greaterThanOrEqualTo(preset.logicalSize.height / 2));
        }
        Future<void> down(int times) async {
          for (var i = 0; i < times; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
            await tester.pump(const Duration(milliseconds: 16));
          }
          await page.settle();
        }

        void expectWhole(String label) {
          final row = tester.getRect(_row(label));
          expect(row.top, greaterThanOrEqualTo(list.top - 0.1), reason: label);
          expect(
            row.bottom,
            lessThanOrEqualTo(list.bottom + 0.1),
            reason: label,
          );
        }

        // The first key may only show where the focus is.
        if (focusedStopId() != 'pick-link.0') await press(tester, 'D');
        await down(149);
        expectFocus('pick-link.149');
        expectWhole('Link 298');
        // On to those that won't do: each is read, and OK does nothing there.
        await down(150);
        expectFocus('pick-link.299');
        expectWhole('Link 299');
        await press(tester, 'O');
        await page.settle();
        expect(page.answers, isEmpty);
        await down(1);
        expectFocus('pick-link.299');
        await press(tester, 'B');
        await page.settle();
        expect(page.answers, [null]);
        // The next device opens a page of its own.
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('after a mouse wheel an arrow key goes on, with the focus on a '
      'row that is in view', (tester) async {
    final page = _Page(tester);
    await page.pump();
    await page.open();
    await page.answer([for (var i = 0; i < 300; i++) _link('Link $i')]);
    await press(tester, 'D');
    final list = tester.getRect(find.byType(ListView));
    final wheel = TestPointer(1, PointerDeviceKind.mouse)..hover(list.center);
    for (final (turn, key) in [(4000.0, 'D'), (-2000.0, 'U'), (6000.0, 'U')]) {
      await tester.sendEventToBinding(wheel.scroll(Offset(0, turn)));
      await page.settle();
      await press(tester, key);
      await page.settle();
      final id = focusedStopId();
      expect(id, startsWith('pick-link.'), reason: '$turn, $key');
      final row = tester.getRect(_row('Link ${id!.split('.').last}'));
      expect(row.top, greaterThanOrEqualTo(list.top - 0.1), reason: id);
      expect(row.bottom, lessThanOrEqualTo(list.bottom + 0.1), reason: id);
    }
    await press(tester, 'O');
    await page.settle();
    expect(page.answers, hasLength(1));
  });

  testWidgets(
    'on a phone held sideways the links come from the side, as over a '
    'film, from its upper edge to its lower one',
    (tester) async {
      const window = FormFactorPreset.phoneLandscape;
      final page = _Page(tester);
      await page.pump(preset: window);
      await page.open();
      await page.answer([for (var i = 0; i < 9; i++) _link('Link $i')]);
      expect(find.byType(NfSheetSurface), findsNothing);
      final panel = tester.getRect(find.byType(NfSideSheetSurface));
      expect(panel.size, Size(340, window.logicalSize.height));
      expect(panel.right, window.logicalSize.width);
      final list = tester.getRect(find.byType(ListView));
      expect(list.bottom, panel.bottom);
      expect(tester.getRect(_row('Link 2')).bottom, lessThan(panel.bottom));
    },
  );

  testWidgets(
    'with text twice as large on a phone held sideways nothing is cut '
    'off, and three links have room on one held upright',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final preset in [
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.phonePortrait,
      ]) {
        final page = _Page(tester);
        await page.pump(preset: preset);
        await page.open();
        expect(tester.takeException(), isNull);
        await page.answer([for (var i = 0; i < 9; i++) _link('Link $i')]);
        expect(tester.takeException(), isNull);
        final list = tester.getRect(find.byType(ListView));
        final row = tester.getSize(_row('Link 0')).height;
        if (preset == FormFactorPreset.phonePortrait) {
          expect(list.height, greaterThanOrEqualTo(3 * row - 0.1));
        }
        expect(list.bottom, lessThanOrEqualTo(preset.logicalSize.height));
        await tester.binding.handlePopRoute();
        await page.settle();
      }
    },
  );

  testWidgets('in Arabic it stands and moves the other way round', (
    tester,
  ) async {
    final page = _Page(tester);
    await page.pump(locale: const Locale('ar'));
    await page.open();
    await page.answer([_link('One'), _link('Two')]);
    expect(tester.takeException(), isNull);
    final list = tester.getRect(find.byType(ListView));
    expect(list.left, lessThan(100));
    await press(tester, 'DO');
    await page.settle();
    expect(page.answers, ['Two']);
  });

  testWidgets('a screen reader hears the list\'s name, each link with where it '
      'comes from, and of one that won\'t do why, and that it is off', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    {
      final page = _Page(tester);
      await page.pump();
      await page.open();
      await page.answer([
        _link('Kestrel'),
        _link('Merlin'),
        _link('Hobby', bad: true),
      ]);
      expect(
        tester.getSemantics(find.text(_l10n.titleSelectSource)),
        isSemantics(namesRoute: true),
      );
      expect(
        tester.getSemantics(_row('Kestrel')),
        isSemantics(
          label: 'Kestrel, cdn.test',
          isEnabled: true,
          isButton: true,
        ),
      );
      expect(
        tester.getSemantics(_row('Hobby')),
        isSemantics(label: "Hobby, Can't be saved.", isEnabled: false),
      );
    }
    semantics.dispose();
  });

  testWidgets('pickAnother asks nobody', (tester) async {
    final page = _Page(tester);
    await page.pump();
    // The first key only shows the focus.
    await press(tester, 'U D');
    expectFocus('ask');
    PickedLink? picked;
    final links = ProviderLinks([_link('One'), _link('Two')]);
    unawaited(
      pickAnother(page.context, links, _picky).then((it) => picked = it),
    );
    await page.settle();
    await press(tester, 'DO');
    await page.settle();
    expect(picked?.label, 'Two');
    expect(picked?.all, same(links));
    expect(page.calls.providerCalls, isEmpty);
    expectFocus('ask');
  });

  testWidgets('each row says what its site does as it comes, in its place, and '
      'the next time those that won\'t do stand last', (tester) async {
    final page = _Page(tester);
    await page.pump();
    await press(tester, 'U D');
    final answers = <String, Completer<DownloadCheck?>>{};
    final looks = LinkLooks((link, {required scope}) {
      return (answers[link.source] = Completer()).future;
    });
    addTearDown(looks.dispose);
    StreamResult on(String source) => StreamResult(
      url: 'https://${source.toLowerCase()}.test/1.mkv',
      source: source,
    );
    final purpose = LinkPurpose(
      title: _l10n.titleSelectSource,
      icon: NfIcons.download,
      problem: (link) => looks.of(link)?.problem == null ? null : 'Gone.',
      noneWillDo: 'None of these can be saved.',
      looks: looks,
    );
    final links = ProviderLinks([
      for (final source in ['One', 'Two', 'Three', 'Four']) on(source),
    ]);
    final picked = <PickedLink?>[];
    void open() =>
        unawaited(pickAnother(page.context, links, purpose).then(picked.add));
    List<(String, String?)> rows() => [
      for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
        (row.label, row.caption),
    ];

    open();
    await page.settle();
    expect(answers.keys, ['One', 'Two', 'Three']);
    expect(rows().first, ('One', 'one.test'));
    final before = tester.getRect(_row('Four'));
    answers['One']!.complete(
      const DownloadCheck(problem: DownloadProblem.linkExpired),
    );
    answers['Two']!.complete(const DownloadCheck(bytes: 1420000000));
    answers['Three']!.complete(const DownloadCheck());
    await page.settle();
    answers['Four']!.complete(const DownloadCheck(wantsCheck: true));
    await page.settle();
    expect(rows(), [
      ('One', 'Gone.'),
      ('Two', '1.4 GB · two.test'),
      ('Three', 'Size unknown · three.test'),
      ('Four', '${_l10n.extensionFailedCheck} · four.test'),
    ]);
    expect(tester.getRect(_row('Four')), before);
    await tester.tap(_row('One'), warnIfMissed: false);
    await page.settle();
    expect(picked, isEmpty);
    await tester.tap(_row('Two'));
    await page.settle();
    expect(picked.single?.label, 'Two');
    expect(picked.single?.isChosen, isTrue);

    open();
    await page.settle();
    expect(
      [for (final (label, _) in rows()) label],
      ['Two', 'Three', 'Four', 'One'],
    );
    expect(answers, hasLength(4));
  });

  testWidgets('a list on its way out asks no other site', (tester) async {
    final page = _Page(tester);
    await page.pump();
    final asked = <String, Completer<DownloadCheck?>>{};
    final looks = LinkLooks(
      (link, {required scope}) => (asked[link.source] = Completer()).future,
    );
    addTearDown(looks.dispose);
    final purpose = LinkPurpose(
      title: _l10n.titleSelectSource,
      icon: NfIcons.download,
      looks: looks,
    );
    unawaited(
      pickAnother(
        page.context,
        ProviderLinks([_link('One'), _link('Two'), _link('Three')]),
        purpose,
      ).then((picked) => looks.take(picked?.link)),
    );
    await page.settle();
    expect(asked.keys, ['One']);
    await tester.tap(_row('One'));
    await tester.pump();
    asked['One']!.complete(const DownloadCheck());
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(NfMenuRow), findsNothing);
    expect(asked.keys, ['One']);
  });
}
