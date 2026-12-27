// Plan 5B, 5B-R18 (TVN-44): the dialog of a download that is on its way or has
// failed, as a title's page and Library open it.
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfProgressBar;
import 'package:sky_core/sky_core.dart' show MultimediaItem, SettingsPage;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/download_progress_dialog.dart';
import 'package:skystream/common/downloads/out_of_sight.dart';
import 'package:skystream/common/downloads/streams_need_app.dart';
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../features/developer/support/fakes.dart' show FakeNavigator;
import '../../support/app_golden.dart';
import '../../support/fake_title_downloads.dart';

final _l10n = AppLocalizationsEn();

const _name = 'Hollow Peak · S1 E3 · Whiteout';
final _item = MultimediaItem(
  title: 'Hollow Peak',
  url: 'https://site.test/peak',
  posterUrl: '',
);
final _id = DownloadId.of(_item);

/// What the page watches: the contract's own stream.
final _states = StreamProvider<Map<DownloadId, DownloadState>>(
  (ref) => ref.watch(titleDownloadsProvider)!.watchTitle(_item),
);
final _state = _states.select((states) => states.value?[_id]);

DownloadState _in(
  DownloadPhase phase, {
  int? received = 612000000,
  int? total = 1420000000,
  int? speed,
  Duration? left,
  DownloadProblem? problem,
  bool isStream = false,
  bool isWithoutLink = false,
}) => DownloadState(
  phase: phase,
  progress: total == null || received == null ? null : received / total,
  receivedBytes: received,
  totalBytes: total,
  isSizeGuess: isStream,
  isWithoutLink: isWithoutLink,
  bytesPerSecond: speed,
  left: left,
  problem: problem,
);

final _running = _in(
  DownloadPhase.running,
  speed: 3200000,
  left: const Duration(minutes: 4, seconds: 12),
);

/// A page whose one stop opens the dialog.
class _Page {
  _Page(this.tester);

  final WidgetTester tester;
  final downloads = FakeTitleDownloads();

  final navigator = FakeNavigator();

  /// What each dialog has ended with.
  final answers = <bool>[];

  Future<void> open(
    DownloadState state, {
    FormFactorPreset preset = FormFactorPreset.desktop,
    Locale? locale,
    String? otherWay = 'Select another source',
    StreamNeed streamsNeedApp = StreamNeed.nothing,
    bool restsOutOfSight = true,
  }) async {
    downloads.put(_id, state);
    await pumpAppScreen(
      tester,
      Consumer(
        builder: (context, ref, _) {
          ref.watch(_state);
          return Center(
            child: TestStop(
              'control',
              autofocus: true,
              onActivate: () => unawaited(
                showDownloadProgress(
                  context,
                  orders: downloadOrdersOf(downloads, _id),
                  name: _name,
                  state: _state,
                  otherWay: otherWay,
                ).then(answers.add),
              ),
            ),
          );
        },
      ),
      preset: preset,
      locale: locale,
      overrides: [
        titleDownloadsProvider.overrideWithValue(downloads),
        appNavigatorProvider.overrideWithValue(navigator),
        streamsNeedAppProvider.overrideWithValue(streamsNeedApp),
        restsOutOfSightProvider.overrideWithValue(restsOutOfSight),
      ],
    );
    await tester.pump();
    await press(tester, 'O');
    await rest();
  }

  /// Lets a change in, and the buttons take a press again.
  Future<void> rest() async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// Shows a change, and lets no time go by: the stream, what listens to it,
  /// and the page take a frame each.
  Future<void> tick(DownloadState state) async {
    downloads.put(_id, state);
    for (var frame = 0; frame < 3; frame++) {
      await tester.pump();
    }
  }

  Future<void> put(DownloadState? state) async {
    downloads.put(_id, state);
    await rest();
  }

  Future<void> tap(String label) async {
    await tester.tap(_button(label));
    await rest();
  }

  DownloadPhase? get phase => downloads.stateOf(_id)?.phase;
  bool get isOpen => find.byType(NfButton).evaluate().isNotEmpty;

  /// What the buttons say, in their order.
  List<String> get buttons => [
    for (final button in tester.widgetList<NfButton>(find.byType(NfButton)))
      button.label,
  ];

  double? get bar =>
      tester.widget<NfProgressBar>(find.byType(NfProgressBar)).value;
}

Finder _button(String label) => find.widgetWithText(NfButton, label);

void main() {
  setUpAll(loadAppTestFonts);

  group('what it says', () {
    testWidgets('of one that runs: how far, how fast and how long', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_running);
      for (final text in [
        'Downloading',
        _name,
        '612 MB / 1.4 GB',
        '43%',
        '3.2 MB/s',
        '4 min',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(page.buttons, ['Cancel download', 'Pause', 'Close']);
      expect(page.bar, closeTo(0.431, 0.001));
    });

    testWidgets(
      'without a size: what has arrived, and dashes that stand still',
      (tester) async {
        final page = _Page(tester);
        await page.open(_in(DownloadPhase.running, total: null));
        expect(find.text('612 MB'), findsOneWidget);
        expect(find.textContaining('%'), findsNothing);
        expect(page.bar, isNull);
        expect(find.text('–'), findsNWidgets(2));
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );

    testWidgets('of a stream: about how large it is, and where the system '
        'stops it with the app, that too', (tester) async {
      const note = 'It downloads only while SkyStream is open.';
      final page = _Page(tester);
      final running = _in(DownloadPhase.running, isStream: true);
      await page.open(running, streamsNeedApp: StreamNeed.all);
      expect(find.text('612 MB / about 1.4 GB'), findsOneWidget);
      expect(find.text('43%'), findsOneWidget);
      expect(find.text(note), findsOneWidget);
      final at = tester.getRect(_button('Close'));
      for (final phase in [DownloadPhase.paused, DownloadPhase.waiting]) {
        await page.put(_in(phase, isStream: true));
        expect(find.text(note), findsOneWidget, reason: '$phase');
        expect(tester.getRect(_button('Close')), at, reason: '$phase');
      }
      await page.put(
        _in(
          DownloadPhase.failed,
          problem: DownloadProblem.linkExpired,
          isStream: true,
        ),
      );
      expect(find.text(note), findsNothing);
      await page.put(_running);
      expect(
        find.text(note),
        findsNothing,
        reason: 'a film goes on without us',
      );
    });

    testWidgets('of a stream that needs the open app to begin: that, until it '
        'runs', (tester) async {
      final page = _Page(tester);
      await page.open(
        _in(DownloadPhase.queued, isStream: true),
        streamsNeedApp: StreamNeed.begin,
      );
      final note = find.textContaining('only while');
      expect(note, findsOneWidget);
      for (final (phase, isTold) in [
        (DownloadPhase.running, false),
        (DownloadPhase.waiting, true),
        (DownloadPhase.paused, false),
      ]) {
        await page.put(_in(phase, isStream: true));
        expect(note, isTold ? findsOneWidget : findsNothing, reason: '$phase');
      }
    });

    for (final rests in [true, false]) {
      testWidgets(
        'of one without a link yet: ${rests ? 'that only the open app '
                  'finds it' : 'nothing, where the search goes on'}',
        (tester) async {
          final page = _Page(tester);
          DownloadState state(
            DownloadPhase phase, {
            bool isWithoutLink = true,
          }) => _in(
            phase,
            received: null,
            total: null,
            isWithoutLink: isWithoutLink,
          );
          await page.open(state(DownloadPhase.queued), restsOutOfSight: rests);
          final note = find.textContaining('only while');
          final isTold = rests ? findsOneWidget : findsNothing;
          expect(note, isTold);
          await page.put(state(DownloadPhase.starting));
          expect(note, isTold);
          await page.put(state(DownloadPhase.starting, isWithoutLink: false));
          expect(note, findsNothing, reason: 'it goes on without us');
        },
      );
    }

    testWidgets('of a stream where it goes on by itself: no more than its '
        'size', (tester) async {
      final page = _Page(tester);
      await page.open(_in(DownloadPhase.running, isStream: true));
      expect(find.text('612 MB / about 1.4 GB'), findsOneWidget);
      expect(find.textContaining('only while'), findsNothing);
    });

    testWidgets('of one that doesn\'t run: a sentence in place of the speed', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_in(DownloadPhase.queued, received: null, total: null));
      final cases = <(DownloadState, String, String)>[
        (
          _in(DownloadPhase.queued, received: null, total: null),
          'Queued',
          'It starts when another download is done.',
        ),
        (_in(DownloadPhase.starting), 'Downloading', 'Starting'),
        (
          _in(DownloadPhase.waiting, problem: DownloadProblem.noNetwork),
          'Waiting',
          'No connection. It goes on by itself.',
        ),
        (
          _in(DownloadPhase.waiting, problem: DownloadProblem.siteBusy),
          'Waiting',
          'The site is busy. It goes on by itself.',
        ),
        (_in(DownloadPhase.waiting), 'Waiting', 'It goes on by itself.'),
        (_in(DownloadPhase.paused), _l10n.downloadPaused, 'Paused'),
        (
          _in(DownloadPhase.failed, problem: DownloadProblem.noSpace),
          'Download failed',
          'Not enough space',
        ),
        (
          _in(DownloadPhase.failed, problem: DownloadProblem.other),
          'Download failed',
          'Something went wrong',
        ),
      ];
      for (final (state, title, sentence) in cases) {
        await page.put(state);
        expect(find.text(title), findsOneWidget, reason: '$state');
        expect(find.text(sentence), findsOneWidget, reason: '$state');
        expect(page.bar, isNotNull, reason: '$state stands still');
      }
    });

    testWidgets('a tick changes the numbers and builds no button again', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_running);
      final before = tester.widgetList(find.byType(NfButton)).toList();
      await page.tick(
        _in(DownloadPhase.running, received: 850000000, speed: 1000000),
      );
      expect(find.text('850 MB / 1.4 GB'), findsOneWidget);
      expect(find.text('59%'), findsOneWidget);
      final after = tester.widgetList(find.byType(NfButton)).toList();
      for (final (at, button) in before.indexed) {
        expect(after[at], same(button));
      }
    });

    testWidgets('the buttons stay where they are from start to pause', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_in(DownloadPhase.starting, received: 0));
      final at = tester.getRect(_button('Close'));
      for (final state in [
        _in(DownloadPhase.running, received: 0),
        _running,
        _in(DownloadPhase.paused),
        _in(DownloadPhase.waiting, problem: DownloadProblem.noNetwork),
      ]) {
        await page.put(state);
        expect(tester.getRect(_button('Close')), at, reason: '$state');
      }
    });
  });

  group('its buttons', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets(
        'it opens on Close; Pause becomes Resume and keeps the focus; '
        'Back only hides it ($preset)',
        (tester) async {
          final page = _Page(tester);
          await page.open(_running, preset: preset);
          expectFocus('alert.close');
          FocusManager.instance.primaryFocus!.focusInDirection(
            preset == FormFactorPreset.phonePortrait
                ? TraversalDirection.up
                : TraversalDirection.left,
          );
          await tester.pump();
          expectFocus('alert.go');
          await press(tester, 'O');
          await page.rest();
          expect(page.phase, DownloadPhase.paused);
          expect(find.text(_l10n.downloadPaused), findsOneWidget);
          expectFocus('alert.go');
          await press(tester, 'O');
          await page.rest();
          expect(page.phase, DownloadPhase.running);
          expectFocus('alert.go');
          await press(tester, 'B');
          await page.rest();
          expect(page.isOpen, isFalse);
          expect(page.phase, DownloadPhase.running);
          expect(page.answers, [false]);
          expectFocus('control');
        },
      );
    }

    testWidgets('a failed one opens on Retry, and stays open as it goes on', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(
        _in(DownloadPhase.failed, problem: DownloadProblem.siteBusy),
      );
      expect(page.buttons, ['Delete', 'Close', 'Retry']);
      expectFocus('alert.go');
      await press(tester, 'O');
      await page.rest();
      expect(page.phase, DownloadPhase.queued);
      expect(page.buttons, ['Cancel download', 'Pause', 'Close']);
      expectFocus('alert.go');
    });

    for (final problem in [
      DownloadProblem.linkExpired,
      DownloadProblem.noLink,
      DownloadProblem.unsupported,
    ]) {
      final canRetry = problem != DownloadProblem.unsupported;
      testWidgets(
        'after $problem the caller\'s way is there in place of Retry. Without '
        'one ${canRetry ? 'it is Retry' : 'there is none'}',
        (tester) async {
          final page = _Page(tester);
          final failed = _in(DownloadPhase.failed, problem: problem);
          await page.open(failed);
          expect(page.buttons, ['Delete', 'Close', _l10n.selectAnotherSource]);
          expectFocus('alert.go');
          await press(tester, 'O');
          await page.rest();
          expect(page.answers, [true]);
          expect(page.isOpen, isFalse);
          expect(page.phase, DownloadPhase.failed);
          expectFocus('control');

          await page.open(failed, otherWay: null);
          expect(page.buttons, ['Delete', 'Close', if (canRetry) 'Retry']);
          expectFocus(canRetry ? 'alert.go' : 'alert.close');
        },
      );
    }

    testWidgets('one that can\'t get at its folder leads to where another can '
        'be chosen, beside Retry', (tester) async {
      final failed = _in(
        DownloadPhase.failed,
        problem: DownloadProblem.noPermission,
      );
      final page = _Page(tester);
      await page.open(failed);
      expect(page.buttons, ['Delete', 'Open settings', 'Retry']);
      expectFocus('alert.go');
      await page.tap('Open settings');
      expect(page.isOpen, isFalse);
      expect(page.navigator.pages, [SettingsPage.network]);
      expect(page.answers, [false]);
      expect(page.phase, DownloadPhase.failed);
    });

    testWidgets('on an iPhone there is no folder to choose', (tester) async {
      final page = _Page(tester);
      // The key that opens it isn't one of an iPhone's.
      await page.open(_running);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        page.downloads.put(
          _id,
          _in(DownloadPhase.failed, problem: DownloadProblem.noPermission),
        );
        await page.rest();
        expect(page.buttons, ['Delete', 'Close', 'Retry']);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('one that fails under a finger takes no press for a moment', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_running);
      await page.tick(
        _in(DownloadPhase.failed, problem: DownloadProblem.siteBusy),
      );
      await tester.tap(_button('Retry'));
      await tester.pump();
      expect(page.phase, DownloadPhase.failed);
      await page.rest();
      await page.tap('Retry');
      expect(page.phase, DownloadPhase.queued);
    });
  });

  group('stopping it', () {
    testWidgets(
      'asks when something has arrived, on Keep, and Keep goes back',
      (tester) async {
        final page = _Page(tester);
        await page.open(_running, preset: FormFactorPreset.tv);
        await press(tester, 'L');
        await press(tester, 'L');
        expectFocus('alert.drop');
        await press(tester, 'O');
        await page.rest();
        expect(find.text('Cancel this download?'), findsOneWidget);
        expect(find.text('612 MB of it will be deleted.'), findsOneWidget);
        expect(page.buttons, ['Keep', 'Cancel download']);
        expectFocus('alert.keep');
        await press(tester, 'O');
        await page.rest();
        expect(find.text('Downloading'), findsOneWidget);
        expect(page.phase, DownloadPhase.running);
        expectFocus('alert.close');
      },
    );

    testWidgets('a yes stops it and closes the dialog', (tester) async {
      final page = _Page(tester);
      await page.open(_running);
      await tester.tap(_button('Cancel download'));
      // The same finger once more: the question isn't answered by it.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(_button('Cancel download'), warnIfMissed: false);
      await page.rest();
      expect(page.phase, DownloadPhase.running);
      await page.tap('Cancel download');
      expect(page.phase, isNull);
      expect(page.isOpen, isFalse);
      expect(page.answers, [false]);
      expectFocus('control');
    });

    testWidgets('Back while it asks closes and changes nothing', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_running);
      await page.tap('Cancel download');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await page.rest();
      expect(page.isOpen, isFalse);
      expect(page.phase, DownloadPhase.running);
    });

    testWidgets('with nothing there it doesn\'t ask', (tester) async {
      for (final state in [
        _in(DownloadPhase.queued, received: null, total: null),
        _in(DownloadPhase.starting, received: 0),
        _in(
          DownloadPhase.failed,
          received: 0,
          problem: DownloadProblem.unsupported,
        ),
      ]) {
        final page = _Page(tester);
        await page.open(state);
        await page.tap(
          state.phase == DownloadPhase.failed ? 'Delete' : 'Cancel download',
        );
        expect(page.phase, isNull, reason: '$state');
        expect(page.isOpen, isFalse);
      }
    });

    testWidgets('it asks where nobody can say how much there is', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_in(DownloadPhase.running, received: null, total: null));
      await page.tap('Cancel download');
      expect(
        find.text('What has arrived of it will be deleted.'),
        findsOneWidget,
      );
    });

    testWidgets('of a failed one it asks as Library does', (tester) async {
      final page = _Page(tester);
      await page.open(
        _in(DownloadPhase.failed, problem: DownloadProblem.noSpace),
      );
      await page.tap('Delete');
      expect(find.text('Delete this download?'), findsOneWidget);
      expect(find.textContaining('What has arrived of'), findsOneWidget);
      expect(page.buttons, ['Cancel', 'Delete']);
      await page.tap('Delete');
      expect(page.phase, isNull);
    });
  });

  group('it closes by itself', () {
    for (final (what, last) in [
      ('is done', const DownloadState(phase: DownloadPhase.done)),
      ('is gone', null),
    ]) {
      testWidgets('when the download $what', (tester) async {
        final page = _Page(tester);
        await page.open(_running);
        await page.put(last);
        expect(page.isOpen, isFalse);
        expect(page.answers, [false]);
        expectFocus('control');
      });

      testWidgets('when the download $what while it asks', (tester) async {
        final page = _Page(tester);
        await page.open(_running);
        await page.tap('Cancel download');
        await page.put(last);
        expect(page.isOpen, isFalse);
        expect(page.phase, last?.phase);
        expectFocus('control');
      });

      testWidgets('once nothing lies over it, when the download $what', (
        tester,
      ) async {
        final page = _Page(tester);
        await page.open(_running);
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        unawaited(
          navigator.push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => const Center(child: Text('Over it')),
            ),
          ),
        );
        await page.rest();
        await page.put(last);
        expect(find.text('Over it'), findsOneWidget);
        navigator.pop();
        await page.rest();
        expect(page.isOpen, isFalse);
        expect(page.answers, [false]);
      });
    }

    testWidgets('one that fails while it asks keeps its question', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(_running);
      await page.tap('Cancel download');
      await page.put(
        _in(DownloadPhase.failed, problem: DownloadProblem.siteBusy),
      );
      expect(find.text('Cancel this download?'), findsOneWidget);
      await page.tap('Cancel download');
      expect(page.phase, isNull);
    });

    testWidgets('and doesn\'t open for one that is done or gone', (
      tester,
    ) async {
      final page = _Page(tester);
      await page.open(const DownloadState(phase: DownloadPhase.done));
      expect(page.isOpen, isFalse);
      expect(page.answers, [false]);
    });
  });

  for (final (locale, scale) in [
    (null, 2.0),
    (const Locale('hi'), 2.0),
    (const Locale('kn'), 1.0),
    (const Locale('ar'), 1.0),
  ]) {
    testWidgets('it fits on every device in $locale at $scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final page = _Page(tester);
        await page.open(_running, preset: preset, locale: locale);
        for (final state in [
          _in(DownloadPhase.paused),
          _in(DownloadPhase.waiting, problem: DownloadProblem.siteBusy),
          _in(DownloadPhase.failed, problem: DownloadProblem.tooLarge),
        ]) {
          await page.put(state);
          expect(tester.takeException(), isNull, reason: '$preset $state');
        }
      }
    });
  }
}
