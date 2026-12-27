// The player before its first picture, on the screen: who has the focus, what a
// press asks for, what is built again, and that everything has its place.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kDoubleTapMinTime, kDoubleTapTimeout;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfIcons,
        NfSpinner,
        NfTheme,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show LaunchLogo;
import 'package:sky_test/drawn_contrast.dart';
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/common/widgets/quiet_row.dart' show nameInParts;
import 'package:skystream/features/player/application/player_notice.dart'
    show
        NoSourcesPlayableFailure,
        UnsupportedSourceFailure,
        WaitingForNetworkNotice;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show PlayerFormFactor;
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/player_form_factor_scope.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/between_line.dart';
import 'package:skystream/features/player/presentation/screen/player_backdrop.dart';
import 'package:skystream/features/player/presentation/screen/startup_rows.dart';
import 'package:skystream/features/player/presentation/screen/startup_title.dart';
import 'package:skystream/features/player/presentation/screen/startup_view.dart';
import 'package:skystream/features/player/presentation/screen/startup_words.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/silent_cache_manager.dart';
import '../../title/support/page_view_support.dart' show PagePictures;
import '../support/android_text.dart';
import '../support/drawn_text.dart';
import '../support/no_shadows.dart';

const _windows = {
  DeviceClass.phone: Size(844, 390),
  DeviceClass.tablet: Size(1194, 834),
  DeviceClass.desktop: Size(1440, 810),
  DeviceClass.tv: Size(960, 540),
};

const _backdrop = 'https://art.example/backdrop.jpg';

/// The title and the episode, one under the other, and as a screen reader has them.
const _name = 'Hollow Peak';
const _episode = 'S1 E3 · Whiteout';
const _title = '$_name · $_episode';

const _names = [
  'Orbit · 1080p',
  'Nimbus · 2160p HDR',
  'Lumen · 1080p',
  'Drift · 720p',
  'Nimbus · 1080p',
  'Halo · 480p',
  'Drift · 480p',
];

/// Links of which the one at [opening] is being opened, and those before it have
/// failed.
List<StartupRow> _links({int? opening, int count = 7, bool failed = false}) => [
  for (var i = 0; i < count; i++)
    StartupRow(
      label: i < _names.length ? _names[i] : 'Mirror $i',
      reachability: i.isEven
          ? SourceReachability.reachable
          : SourceReachability.notChecked,
      playState: i == opening
          ? SourcePlayState.opening
          : failed || i < (opening ?? 0)
          ? SourcePlayState.failed
          : SourcePlayState.untried,
    ),
];

const _videos = [
  TorrentFile(index: 3, name: 'Show.S01E01.mkv', sizeBytes: 1288490189),
  TorrentFile(index: 5, name: 'Show.S01E02.mkv', sizeBytes: 1395864371),
];

const _needsYou = StartupCheck(
  'nimbus.example needs a quick check',
  needsPerson: true,
);

const _vlc = StartupPlayer(id: 'vlc', name: 'VLC', lostHeaders: ['Referer']);
const _mx = StartupPlayer(id: 'mx', name: 'MX Player');

/// Nothing plays: an `rtmp` link on Android.
StartupFacts _dead(List<StartupPlayer> players) => StartupFacts(
  rows: _links(failed: true, count: 2),
  failed: true,
  failure: const UnsupportedSourceFailure('no extractor'),
  players: players,
);

/// The player's page with the view on it, and all that it was asked for.
class _Startup {
  _Startup([this.device = DeviceClass.phone, BaseCacheManager? art])
    : pictures = art ?? SilentCacheManager();

  final DeviceClass device;

  /// Where the pictures come from. If nobody says, they stay on their way.
  final BaseCacheManager pictures;
  final said = <String>[];
  final onPage = <LogicalKeyboardKey>[];
  final navigator = GlobalKey<NavigatorState>();
  int onFilm = 0;

  StartupFacts facts = const StartupFacts();

  /// Whether the page can open another player, and whether that one opens.
  bool elsewhere = true;
  bool opens = false;

  Future<void> show(
    WidgetTester tester,
    StartupFacts facts, {
    Size? window,
    Locale locale = const Locale('en'),
    double textScale = 1,
    TextScaler? scaler,
    String title = _name,
    LaunchLogo? logo,
  }) async {
    this.facts = facts;
    tester.view
      ..physicalSize = window ?? _windows[device]!
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: pictures,
        child: MaterialApp(
          navigatorKey: navigator,
          debugShowCheckedModeBanner: false,
          theme: NfTheme.build(device: device),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, navigator) => FocusEngine(
            child: MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: scaler ?? TextScaler.linear(textScale)),
              child: navigator!,
            ),
          ),
          home: Focus(
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent) onPage.add(event.logicalKey);
              return KeyEventResult.ignored;
            },
            child: PlayerFormFactorScope(
              form: switch (device) {
                DeviceClass.phone => PlayerFormFactor.phone,
                DeviceClass.tablet => PlayerFormFactor.tablet,
                DeviceClass.desktop => PlayerFormFactor.desktop,
                DeviceClass.tv => PlayerFormFactor.tv,
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onFilm++,
                    child: const ColoredBox(color: Color(0xFFB9C4CC)),
                  ),
                  // Between two videos the last picture of the first is there.
                  PlayerBackdrop(
                    device: device,
                    picture: null,
                    url: _backdrop,
                    shown: !facts.overPicture,
                  ),
                  _view(title, logo),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Widget _view(String title, LaunchLogo? logo) => PlayerStartupView(
    key: PlayerKeys.startupView,
    title: title,
    episodeLine: _episode,
    logo: logo,
    sourceName: facts.sourceName,
    status: facts.status,
    notice: facts.notice,
    detail: facts.detail,
    reason: facts.reason,
    attempt: facts.attempt,
    rows: facts.rows,
    currentIndex: facts.currentIndex,
    failed: facts.failed,
    failure: facts.failure,
    players: facts.players,
    onElsewhere: elsewhere
        ? (id) async {
            said.add('open in $id');
            return opens;
          }
        : null,
    refused: facts.refused,
    check: facts.check,
    files: facts.files,
    overPicture: facts.overPicture,
    isTv: device == DeviceClass.tv,
    onPick: (place) => said.add('pick $place'),
    onBack: () => said.add('back'),
    onRetry: () => said.add('retry'),
    onVerify: () => said.add('verify'),
    onFile: (file) => said.add('file ${file.index}'),
    onHold: () => said.add('hold'),
    onDoubleClick: device == DeviceClass.desktop
        ? () => said.add('full screen')
        : null,
  );
}

/// The line of a link that failed, which begins with [why] it did.
Finder _lineWith(String why) => find.textContaining(
  RegExp('^${RegExp.escape(toBeginningOfSentenceCase(why))}'),
);

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump();
}

const _ok = LogicalKeyboardKey.select;
const _down = LogicalKeyboardKey.arrowDown;
const _up = LogicalKeyboardKey.arrowUp;
const _left = LogicalKeyboardKey.arrowLeft;
const _right = LogicalKeyboardKey.arrowRight;

/// Until a press counts again after the focus has moved by itself.
Future<void> _settle(WidgetTester tester) =>
    tester.pump(StartupModel.settles + const Duration(milliseconds: 10));

/// Until the list has stopped. The spinner never does.
Future<void> _still(WidgetTester tester) async {
  await tester.pump();
  final list = find.descendant(
    of: find.byType(StartupRows),
    matching: find.byType(Scrollable),
  );
  while (tester
      .state<ScrollableState>(list.first)
      .position
      .isScrollingNotifier
      .value) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump();
}

/// The box of the list, with its heading and all that it lies on.
Rect _listOn(WidgetTester tester) => tester.getRect(
  find
      .ancestor(
        of: find.byWidgetPredicate(
          (it) => it is StartupRows || it is StartupNoRows,
        ),
        matching: find.byType(DecoratedBox),
      )
      .first,
);

/// The label of the row with the focus, or the name of what has it.
String? _focus() {
  final now = FocusManager.instance.primaryFocus;
  final row = now?.context?.findAncestorWidgetOfExactType<StartupRowTile>();
  return row?.row.title ?? now?.debugLabel;
}

const _parked = 'player-startup';

/// Something over the player that takes the focus.
Future<void> _dialog(WidgetTester tester, _Startup startup) async {
  final inDialog = FocusNode(debugLabel: 'dialog');
  addTearDown(inDialog.dispose);
  unawaited(
    startup.navigator.currentState!.push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => Focus(
          focusNode: inDialog,
          autofocus: true,
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Something that isn't a touch was pressed last, so focus shows.
void _steering() {
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(
    () => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic,
  );
}

void main() {
  // What has its room is measured with the fonts it is drawn in.
  setUpAll(loadAppTestFonts);

  group('each phase on each device', () {
    for (final (name, facts, line, button) in [
      (
        'asking for links',
        const StartupFacts(status: 'Getting sources from Nimbus…'),
        'Getting sources from Nimbus…',
        null,
      ),
      (
        'a site wants a person',
        const StartupFacts(check: _needsYou),
        'nimbus.example needs a quick check',
        'Verify',
      ),
      (
        'trying links',
        StartupFacts(
          rows: _links(opening: 1),
          currentIndex: 1,
          sourceName: _names[1],
          attempt: (index: 2, total: 7),
          reason: 'Orbit · 1080p · no answer from the link',
        ),
        'Trying Nimbus · 2160p HDR',
        null,
      ),
      (
        'which video of a torrent',
        const StartupFacts(files: _videos),
        'Choose a file',
        null,
      ),
      (
        'nothing plays',
        StartupFacts(
          rows: _links(failed: true),
          failed: true,
          status: 'None of the 7 sources would play - no answer from the link',
        ),
        'None of the 7 sources would play - no answer from the link',
        'Try again',
      ),
      (
        'nothing was found',
        const StartupFacts(failed: true, status: 'No sources found.'),
        'No sources found.',
        'Try again',
      ),
    ]) {
      testWidgets(name, (tester) async {
        for (final device in DeviceClass.values) {
          final startup = _Startup(device);
          await startup.show(tester, facts);
          final reason = device.name;

          expect(find.text(_name), findsOneWidget, reason: reason);
          expect(find.text(_episode), findsOneWidget, reason: reason);
          Finder inWords(Finder what) =>
              find.descendant(of: find.byType(StartupWords), matching: what);
          expect(inWords(find.text(line)), findsOneWidget, reason: reason);
          // Something turns there while something goes on by itself, and beside the
          // source that is tried.
          final tries = facts.currentIndex != null;
          expect(
            inWords(find.byType(NfSpinner)),
            tries || facts.status != null && !facts.failed
                ? findsOneWidget
                : findsNothing,
            reason: reason,
          );
          expect(
            find.descendant(
              of: find.byKey(PlayerKeys.startupRow(1)),
              matching: find.byType(NfSpinner),
            ),
            tries ? findsOneWidget : findsNothing,
            reason: reason,
          );
          expect(
            find.byIcon(NfIcons.alert),
            facts.failed ? findsOneWidget : findsNothing,
          );
          final listed = facts.rows.isNotEmpty || facts.files.isNotEmpty;
          expect(
            find.byType(StartupRowTile),
            listed ? findsWidgets : findsNothing,
          );
          expect(
            find.byType(StartupNoRows),
            // Nothing more comes once it is clear that there is none.
            listed || facts.failed ? findsNothing : findsOneWidget,
          );
          expect(
            [
              for (final button in tester.widgetList<NfButton>(
                find.byType(NfButton),
              ))
                button.label,
            ],
            [?button],
            reason: reason,
          );
          expect(
            find.byKey(PlayerKeys.startupBack),
            device == DeviceClass.tv ? findsNothing : findsOneWidget,
            reason: 'the remote has one, $reason',
          );
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    // The owner, 29 December 2026: the sources at the side on every device.
    testWidgets(
      'the list has the place and the width of the options panel, before '
      'there is a source and whatever is said beside it',
      (tester) async {
        for (final (device, window, list) in const [
          (DeviceClass.phone, Size(844, 390), Rect.fromLTRB(504, 0, 844, 390)),
          (
            DeviceClass.phone,
            Size(390, 844),
            Rect.fromLTRB(0, 337.6, 390, 844),
          ),
          // Too narrow for the panel, and lying: half of it.
          (DeviceClass.phone, Size(568, 320), Rect.fromLTRB(284, 0, 568, 320)),
          (
            DeviceClass.tablet,
            Size(1180, 820),
            Rect.fromLTRB(780, 0, 1180, 820),
          ),
          (
            DeviceClass.tablet,
            Size(834, 1194),
            Rect.fromLTRB(434, 0, 834, 1194),
          ),
          (
            DeviceClass.desktop,
            Size(1440, 810),
            Rect.fromLTRB(1040, 0, 1440, 810),
          ),
          (
            DeviceClass.desktop,
            Size(500, 700),
            Rect.fromLTRB(0, 280, 500, 700),
          ),
          (DeviceClass.tv, Size(960, 540), Rect.fromLTRB(600, 0, 960, 540)),
        ]) {
          final startup = _Startup(device);
          final rows = _links(opening: 0, count: 3);
          for (final facts in [
            const StartupFacts(),
            const StartupFacts(status: 'Getting sources from Nimbus…'),
            StartupFacts(rows: rows, currentIndex: 0),
            StartupFacts(rows: rows, currentIndex: 0, detail: '12/40 peers'),
            StartupFacts(
              rows: rows,
              currentIndex: 0,
              notice: const WaitingForNetworkNotice(),
            ),
            StartupFacts(
              rows: rows,
              currentIndex: 0,
              reason: 'Orbit: no answer from the link',
            ),
          ]) {
            await startup.show(tester, facts, window: window);
            final reason = '${device.name}, $window, ${facts.rows.length} rows';
            expect(_listOn(tester), rectMoreOrLessEquals(list), reason: reason);
            expect(find.byType(StartupHead), findsOneWidget, reason: reason);
            // All else is in the middle of what is left.
            final beside = list.top == 0;
            final middle = beside ? list.left / 2 : window.width / 2;
            for (final part in [find.byType(StartupTitle), find.text(_name)]) {
              expect(
                tester.getCenter(part).dx,
                moreOrLessEquals(middle, epsilon: 12),
                reason: reason,
              );
            }
            expect(
              tester.getRect(find.byType(StartupWords)).bottom,
              lessThanOrEqualTo(beside ? window.height : list.top),
              reason: reason,
            );
          }
          // With nothing to list all of the window is for why.
          await startup.show(
            tester,
            const StartupFacts(failed: true, status: 'No sources found.'),
            window: window,
          );
          expect(find.byType(StartupHead), findsNothing);
          expect(
            tester.getCenter(find.text(_name)).dx,
            moreOrLessEquals(window.width / 2, epsilon: 1),
          );
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets(
      'the parts keep their order as a window is dragged, and none lies on '
      'another',
      (tester) async {
        final startup = _Startup(DeviceClass.desktop);
        for (final facts in [
          StartupFacts(rows: _links(opening: 1), currentIndex: 1),
          _dead(const [_vlc]),
        ]) {
          for (var wide = 300.0; wide <= 1500; wide += 75) {
            for (final high in const [240.0, 330.0, 480.0, 800.0]) {
              await startup.show(tester, facts, window: Size(wide, high));
              final reason = '$wide x $high';
              final list = _listOn(tester);
              // What scrolls is only seen in its view.
              Rect seen(Finder part) => tester
                  .getRect(part)
                  .intersect(
                    tester.getRect(
                      find
                          .ancestor(of: part, matching: find.byType(Scrollable))
                          .first,
                    ),
                  );
              final parts = [
                tester.getRect(find.byType(StartupTitle)),
                seen(find.byType(StartupWords)),
                for (final button in find.byType(NfButton).evaluate())
                  seen(find.byElementPredicate((e) => e == button)),
              ];
              expect(parts[0].bottom, lessThanOrEqualTo(parts[1].top + 1));
              for (final part in parts) {
                expect(
                  part.deflate(1).overlaps(list),
                  isFalse,
                  reason: '$part on $list, $reason',
                );
              }
              expect(
                tester
                    .getRect(find.byKey(PlayerKeys.startupBack))
                    .overlaps(parts[0].deflate(1)),
                isFalse,
                reason: reason,
              );
            }
          }
        }
      },
    );

    testWidgets('a window too small for words has the spinner and Back', (
      tester,
    ) async {
      final startup = _Startup(DeviceClass.desktop);
      await startup.show(
        tester,
        StartupFacts(rows: _links(opening: 0), currentIndex: 0),
        window: const Size(240, 135),
      );
      expect(find.byType(NfSpinner), findsOneWidget);
      expect(find.byType(Text), findsNothing);
      await tester.tap(find.byKey(PlayerKeys.startupBack));
      expect(startup.said, ['back']);
    });

    testWidgets(
      'there a sign stands for the words, a screen reader reads them',
      (tester) async {
        final startup = _Startup(DeviceClass.desktop);
        for (final (facts, line, sign) in [
          (
            const StartupFacts(files: _videos),
            'Choose a file',
            NfIcons.library,
          ),
          (
            const StartupFacts(failed: true, status: 'No sources found.'),
            'No sources found.',
            // On the button that tries again, which has the room.
            NfIcons.refresh,
          ),
          (
            const StartupFacts(check: _needsYou),
            'nimbus.example needs a quick check',
            null,
          ),
        ]) {
          await startup.show(tester, facts, window: const Size(240, 135));
          expect(find.bySemanticsLabel(line), findsOneWidget);
          expect(
            sign == null ? find.byType(NfSpinner) : find.byIcon(sign),
            findsOneWidget,
            reason: line,
          );
        }
      },
    );
  });

  group('everything has its place', () {
    // What doesn't fit is an error of its own in a test.
    for (final (name, device, window) in [
      ('phone on its side', DeviceClass.phone, const Size(844, 390)),
      ('small phone on its side', DeviceClass.phone, const Size(568, 320)),
      ('phone', DeviceClass.phone, const Size(390, 844)),
      ('small phone', DeviceClass.phone, const Size(320, 568)),
      ('tablet', DeviceClass.tablet, const Size(820, 1180)),
      ('low window', DeviceClass.desktop, const Size(1000, 320)),
      ('narrow low window', DeviceClass.desktop, const Size(360, 320)),
      ('TV', DeviceClass.tv, const Size(960, 540)),
    ]) {
      testWidgets('$name, with large letters, from both sides', (tester) async {
        for (final (locale, textScale) in const [
          (Locale('en'), 1.3),
          (Locale('ar'), 1.3),
          (Locale('en'), 2.0),
        ]) {
          for (final facts in [
            const StartupFacts(check: _needsYou),
            StartupFacts(
              rows: _links(opening: 1),
              currentIndex: 1,
              sourceName: 'Nimbus · 2160p HDR · a name that goes on and on',
              reason: 'Orbit · 1080p · no answer from the link',
            ),
            StartupFacts(
              rows: _links(failed: true),
              failed: true,
              status:
                  'None of the 7 sources would play - no answer from the link',
            ),
            _dead(const [_vlc]),
            const StartupFacts(files: _videos),
          ]) {
            final reason =
                '$locale x$textScale, ${facts.rows.length} rows, '
                '${facts.players.length} players';
            final startup = _Startup(device);
            await startup.show(
              tester,
              facts,
              window: window,
              locale: locale,
              textScale: textScale,
              title: 'The Long Way Home from Hollow Peak and Back Again',
            );
            final room = Offset.zero & window;
            for (final part in [
              find.byType(NfButton),
              find.byKey(PlayerKeys.startupBack),
              find.byType(StartupRows),
            ]) {
              for (final element in part.evaluate()) {
                final box = element.renderObject! as RenderBox;
                final at = box.localToGlobal(Offset.zero) & box.size;
                expect(
                  room.intersect(at),
                  at,
                  reason: '${element.widget}: $reason',
                );
              }
            }
            final line = find
                .descendant(
                  of: find.byType(StartupWords),
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Semantics &&
                        widget.properties.liveRegion != null,
                  ),
                )
                .first;
            final shown = tester.getRect(
              find.ancestor(of: line, matching: find.byType(Scrollable)).first,
            );
            expect(
              shown.bottom - tester.getRect(line).top,
              // On a TV one line of it is less than that.
              greaterThanOrEqualTo(math.min(24, tester.getSize(line).height)),
              reason: 'its line shows: $reason',
            );
            if (facts.rows.isNotEmpty) {
              expect(
                tester.getSize(find.byType(StartupRows)).height,
                // Two buttons and a line under them leave room for one.
                greaterThan(facts.players.isEmpty ? 80 : 48),
                reason: 'more than one row shows: $reason',
              );
            }
            await tester.pumpWidget(const SizedBox());
          }
        }
      });
    }

    testWidgets('the page has its name for a screen reader, with room for the '
        'title and without', (tester) async {
      for (final (device, window, shown) in const [
        (DeviceClass.phone, Size(390, 844), true),
        // Without room for the name under Back.
        (DeviceClass.phone, Size(390, 220), false),
        // Too small for words.
        (DeviceClass.desktop, Size(240, 135), false),
      ]) {
        const line =
            'None of the 7 sources would play - no answer from the '
            'link';
        final startup = _Startup(device);
        await startup.show(
          tester,
          StartupFacts(rows: _links(failed: true), failed: true, status: line),
          window: window,
        );
        final reason = '${device.name} $window';
        expect(
          find.text(_name),
          shown ? findsOneWidget : findsNothing,
          reason: reason,
        );
        const name = 'Player, $_title';
        expect(
          tester.getSemantics(find.bySemanticsLabel(name)),
          isSemantics(label: name, isHeader: true, namesRoute: true),
          reason: reason,
        );
        // By itself, after the name.
        expect(
          tester.getSemantics(find.bySemanticsLabel(line)),
          isSemantics(label: line, isLiveRegion: true, namesRoute: false),
          reason: reason,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    // The title gives way.
    testWidgets('why nothing plays stands whole, or begins in view', (
      tester,
    ) async {
      const line = 'None of the 7 sources would play - no answer from the link';
      for (final (device, window) in const [
        (DeviceClass.phone, Size(844, 390)),
        (DeviceClass.phone, Size(390, 844)),
        // Beside another app.
        (DeviceClass.phone, Size(390, 400)),
        (DeviceClass.phone, Size(390, 520)),
        (DeviceClass.desktop, Size(500, 440)),
        (DeviceClass.tv, Size(960, 540)),
      ]) {
        for (final scale in [1.0, 1.3, 2.0]) {
          final startup = _Startup(device);
          await startup.show(
            tester,
            StartupFacts(
              rows: _links(failed: true),
              failed: true,
              status: line,
            ),
            window: window,
            textScale: scale,
          );
          final reason = '${device.name} $window x$scale';
          final said = find.text(line);
          final room = tester.getRect(
            find.ancestor(of: said, matching: find.byType(Scrollable)).first,
          );
          final words = tester.getRect(said);
          expect(words.top, greaterThanOrEqualTo(room.top), reason: reason);
          if (scale == 1) {
            expect(
              words.bottom,
              lessThanOrEqualTo(room.bottom + 1),
              reason: reason,
            );
          }
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('why nothing plays, and what to do, is said to its last word', (
      tester,
    ) async {
      const gone = 'The only source would not play - the link no longer works';
      final cases = <(StartupFacts, String)>[
        (
          StartupFacts(
            rows: _links(failed: true, count: 1),
            failed: true,
            status: gone,
          ),
          gone,
        ),
        (const StartupFacts(check: _needsYou), _needsYou.said),
        (
          _dead(const [_vlc]),
          "VLC can't send Referer, which this source may need.",
        ),
        (
          StartupFacts(
            rows: _links(opening: 1),
            currentIndex: 1,
            reason: 'Orbit · 1080p · no answer from the link',
          ),
          'Orbit · 1080p · no answer from the link',
        ),
      ];
      for (final (device, window) in const [
        (DeviceClass.phone, Size(402, 874)),
        (DeviceClass.phone, Size(320, 568)),
        (DeviceClass.phone, Size(844, 390)),
        (DeviceClass.tablet, Size(820, 1180)),
        (DeviceClass.desktop, Size(500, 440)),
        (DeviceClass.tv, Size(960, 540)),
      ]) {
        for (final scale in [1.0, 1.3, 2.0]) {
          for (final (facts, words) in cases) {
            final startup = _Startup(device);
            await startup.show(tester, facts, window: window, textScale: scale);
            final reason = '${device.name} $window x$scale: $words';
            final said = find.textContaining(words, findRichText: true);
            expect(said, findsOneWidget, reason: reason);
            final drawn = tester.renderObject<RenderParagraph>(said);
            expect(drawn.didExceedMaxLines, isFalse, reason: 'cut, $reason');
            if (window == const Size(402, 874)) {
              // A phone held upright has the room for it.
              final room = find.ancestor(
                of: said,
                matching: find.byType(Scrollable),
              );
              expect(
                tester.getRect(said).bottom,
                lessThanOrEqualTo(tester.getRect(room.first).bottom + 1),
                reason: 'to be scrolled, $reason',
              );
            }
            await tester.pumpWidget(const SizedBox());
          }
        }
      }
    });

    testWidgets(
      "under a window's own buttons the list's ground reaches the edge, "
      'and all that stands there begins after them',
      (tester) async {
        // What Linux keeps clear for them (L8, the owner, 29 December 2026).
        const strip = 40.0;
        for (final window in const [
          Size(1440, 810),
          Size(1024, 640),
          Size(700, 440),
          Size(480, 270),
        ]) {
          tester.view.viewPadding = const FakeViewPadding(top: strip);
          final startup = _Startup(DeviceClass.desktop);
          await startup.show(
            tester,
            StartupFacts(rows: _links(opening: 0), currentIndex: 0),
            window: window,
          );
          expect(tester.takeException(), isNull, reason: '$window');
          expect(_listOn(tester).top, 0, reason: '$window');
          for (final part in [
            find.byType(StartupHead),
            find.byType(StartupRows),
            find.byKey(PlayerKeys.startupBack),
            find.byType(StartupTitle),
          ]) {
            expect(
              tester.getRect(part).top,
              greaterThanOrEqualTo(strip),
              reason: '$part in $window',
            );
          }
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets('from right to left the list and Back change sides', (
      tester,
    ) async {
      final facts = StartupFacts(rows: _links(opening: 1), currentIndex: 1);
      final startup = _Startup();
      final middle = _windows[DeviceClass.phone]!.width / 2;

      await startup.show(tester, facts);
      expect(
        tester.getRect(find.byType(StartupRows)).left,
        greaterThan(middle),
      );
      expect(
        tester.getCenter(find.byKey(PlayerKeys.startupBack)).dx,
        lessThan(middle),
      );

      await startup.show(tester, facts, locale: const Locale('ar'));
      expect(tester.getRect(find.byType(StartupRows)).right, lessThan(middle));
      expect(
        tester.getCenter(find.byKey(PlayerKeys.startupBack)).dx,
        greaterThan(middle),
      );
    });

    testWidgets("a file's name keeps its order in Arabic", (tester) async {
      const file = '[Group] Film (2023) [1080p].mkv';
      const from = 'Orbit (new)';
      await _Startup(DeviceClass.tablet).show(
        tester,
        const StartupFacts(
          rows: [
            StartupRow(
              label: file,
              provider: from,
              reachability: SourceReachability.reachable,
            ),
          ],
        ),
        locale: const Locale('ar'),
      );
      for (final text in const [file, from]) {
        expect(
          drawnText(
            tester,
            find.textContaining(nameInParts(text)),
          ).replaceAll('\u200B', ''),
          text,
        );
      }
    });

    testWidgets('two files of one provider can be told apart', (tester) async {
      const files = [
        'EveningHarbour-trailer_512kb (mp4)',
        'EveningHarbour-trailer (avi)',
      ];
      for (final (device, window) in const [
        (DeviceClass.phone, Size(800, 360)),
        (DeviceClass.phone, Size(360, 800)),
        (DeviceClass.phone, Size(411, 914)),
        (DeviceClass.tablet, Size(800, 1280)),
        (DeviceClass.desktop, Size(1440, 810)),
        (DeviceClass.tv, Size(960, 540)),
      ]) {
        final startup = _Startup(device);
        StartupFacts facts(SourceReachability found) => StartupFacts(
          rows: [
            for (final (i, file) in files.indexed)
              StartupRow(
                label: file,
                provider: 'Internet Library',
                reachability: found,
                playState: i == 0
                    ? SourcePlayState.opening
                    : SourcePlayState.untried,
              ),
          ],
          currentIndex: 0,
        );
        final reason = '${device.name}, $window';
        await startup.show(
          tester,
          facts(SourceReachability.notChecked),
          window: window,
        );
        final before = [
          for (var i = 0; i < files.length; i++)
            tester.getRect(find.byKey(PlayerKeys.startupRow(i))),
        ];
        await startup.show(
          tester,
          facts(SourceReachability.reachable),
          window: window,
        );
        for (final (i, file) in files.indexed) {
          final row = find.byKey(PlayerKeys.startupRow(i));
          Finder there(String text) =>
              find.descendant(of: row, matching: find.text(text));
          final name = there(nameInParts(file));
          expect(
            tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
            isFalse,
            reason: '$file, $reason',
          );
          final provider = find.descendant(
            of: row,
            matching: find.textContaining('Internet Library'),
          );
          expect(
            tester.getTopLeft(provider).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(name).dy),
            reason: reason,
          );
          expect(tester.getRect(row), before[i], reason: 'grew, $reason');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a row is as high before anything is known of its link', (
      tester,
    ) async {
      for (final device in DeviceClass.values) {
        final startup = _Startup(device);
        StartupFacts facts(
          SourceReachability found, {
          SourcePlayState how = SourcePlayState.untried,
        }) => StartupFacts(
          rows: [
            // A plugin's own link names nobody.
            for (final provider in [null, 'Orbit'])
              StartupRow(
                label: 'Mirror',
                provider: provider,
                reachability: found,
                playState: how,
              ),
          ],
        );
        List<Rect> rows() => [
          for (var i = 0; i < 2; i++)
            tester.getRect(find.byKey(PlayerKeys.startupRow(i))),
        ];
        await startup.show(tester, facts(SourceReachability.notChecked));
        final before = rows();
        expect(before[0].height, before[1].height, reason: device.name);
        for (final now in [
          facts(SourceReachability.checking),
          facts(SourceReachability.reachable),
          facts(SourceReachability.unseekable),
          facts(SourceReachability.reachable, how: SourcePlayState.opening),
          facts(SourceReachability.reachable, how: SourcePlayState.failed),
        ]) {
          await startup.show(tester, now);
          expect(rows(), before, reason: 'grew, ${device.name}');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a long name stands whole, whoever found the link', (
      tester,
    ) async {
      const names = [
        'Glass.Harbor.2024.2160p.WEB-DL.H.265-ONE',
        'Glass.Harbor.2024.2160p.WEB-DL.H.265-TWO',
      ];
      for (final (device, window) in const [
        (DeviceClass.phone, Size(844, 390)),
        (DeviceClass.desktop, Size(1440, 810)),
        (DeviceClass.tv, Size(960, 540)),
      ]) {
        await _Startup(device).show(
          tester,
          StartupFacts(
            rows: [
              for (final name in names)
                StartupRow(
                  label: name,
                  reachability: SourceReachability.reachable,
                  playState: SourcePlayState.opening,
                ),
            ],
          ),
          window: window,
        );
        for (final name in names) {
          expect(
            tester
                .renderObject<RenderParagraph>(find.text(nameInParts(name)))
                .didExceedMaxLines,
            isFalse,
            reason: '$name, ${device.name}',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a computer shows seven links that have all failed', (
      tester,
    ) async {
      await _Startup(DeviceClass.desktop).show(
        tester,
        StartupFacts(
          rows: _links(failed: true),
          failed: true,
          failure: const NoSourcesPlayableFailure(7),
        ),
      );
      final list = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(StartupRows),
          matching: find.byType(Scrollable),
        ),
      );
      expect(list.position.maxScrollExtent, 0);
    });

    testWidgets("a file's name is parted between its words", (tester) async {
      await _Startup().show(
        tester,
        const StartupFacts(
          rows: [
            StartupRow(
              label: 'Nobody.Answers.2024.720p.WEB-DL.H.264-Halo',
              reachability: SourceReachability.notChecked,
            ),
          ],
        ),
        textScale: 1.35,
      );
      final name = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(PlayerKeys.startupRow(0)),
          matching: find.textContaining('Nobody'),
        ),
      );
      final text = name.text.toPlainText();
      final lines = <String>[];
      double? top;
      for (var at = 0; at < text.length; at++) {
        final box = name
            .getBoxesForSelection(
              TextSelection(baseOffset: at, extentOffset: at + 1),
            )
            .firstOrNull;
        if (box != null && box.top != top) {
          top = box.top;
          lines.add('');
        }
        lines.last += text[at];
      }
      expect(lines.length, greaterThan(1));
      for (final line in lines.take(lines.length - 1)) {
        expect(line, matches(RegExp(r'[-.]\u200B?$')), reason: '$lines');
      }
    });

    testWidgets('no word of what is tried stands alone on a last line', (
      tester,
    ) async {
      const tried = '1080p · 2.4 GB · Test Look · Nimbus';
      final startup = _Startup();
      await startup.show(
        tester,
        StartupFacts(
          rows: _links(opening: 0),
          currentIndex: 0,
          sourceName: tried,
        ),
        textScale: 1.6,
        window: const Size(800, 368),
      );
      final said = tester.renderObject<RenderParagraph>(
        find.text('Trying $tried'),
      );
      final wide = [
        for (final box in said.getBoxesForSelection(
          TextSelection(
            baseOffset: 0,
            extentOffset: said.text.toPlainText().length,
          ),
        ))
          box.right - box.left,
      ];
      expect(wide, hasLength(2));
      expect(wide[1] / wide[0], inInclusiveRange(.6, 1.7), reason: '$wide');
    });

    testWidgets('why a link failed stands whole under its name', (
      tester,
    ) async {
      const why = "the link has expired and couldn't be renewed";
      final startup = _Startup();
      final facts = StartupFacts(
        rows: [
          for (final reach in [
            // It answered before it ran out, which counts no more.
            SourceReachability.reachable,
            SourceReachability.unreachable,
          ])
            StartupRow(
              label: 'Orbit · 1080p',
              reachability: reach,
              playState: SourcePlayState.failed,
              wrong: why,
            ),
        ],
        failed: true,
      );
      await startup.show(tester, facts);
      final said = tester.renderObjectList<RenderParagraph>(_lineWith(why));
      expect([for (final text in said) text.didExceedMaxLines], [false, false]);
    });

    testWidgets('the longest reason of the app is read whole on a small phone, '
        'in every language it is written in', (tester) async {
      for (final language in ['en', 'hi', 'kn']) {
        final locale = Locale(language);
        final l10n = lookupAppLocalizations(locale);
        final why = l10n.playerReasonNotSafe;
        await _Startup().show(
          tester,
          StartupFacts(
            rows: [
              StartupRow(
                label: 'Orbit · 1080p',
                reachability: SourceReachability.unreachable,
                playState: SourcePlayState.failed,
                wrong: why,
              ),
            ],
            failed: true,
          ),
          window: const Size(320, 568),
          locale: locale,
        );
        expect(
          tester
              .renderObject<RenderParagraph>(_lineWith(why))
              .didExceedMaxLines,
          isFalse,
          reason: language,
        );
        final rows = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(StartupRows),
            matching: find.byType(Scrollable),
          ),
        );
        expect(rows.position.maxScrollExtent, 0, reason: language);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('with large letters the button says the whole name of another '
        'player', (tester) async {
      const long = StartupPlayer(id: 'long', name: 'Harbour Media Player Pro');
      await _Startup().show(
        tester,
        _dead(const [long]),
        window: const Size(360, 740),
        textScale: 2,
      );
      expect(
        tester
            .renderObject<RenderParagraph>(
              find.text('Open in Harbour Media Player Pro'),
            )
            .didExceedMaxLines,
        isFalse,
      );
    });

    testWidgets('with large letters why a link failed has more lines', (
      tester,
    ) async {
      const reasons = [
        'the source stopped responding',
        "the link has expired and couldn't be renewed",
      ];
      final facts = StartupFacts(
        rows: [
          for (final why in reasons)
            StartupRow(
              label: 'Orbit · 1080p',
              reachability: SourceReachability.unreachable,
              playState: SourcePlayState.failed,
              wrong: why,
            ),
        ],
        failed: true,
      );
      for (final scale in [1.0, 1.5, 2.0]) {
        final startup = _Startup();
        await startup.show(
          tester,
          facts,
          window: const Size(402, 874),
          textScale: scale,
        );
        // Whoever has large letters reads the whole of it.
        for (final why in reasons) {
          final said = tester.renderObject<RenderParagraph>(_lineWith(why));
          expect(said.didExceedMaxLines, isFalse, reason: '$why x$scale');
        }
        final rows = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(StartupRows),
            matching: find.byType(Scrollable),
          ),
        );
        expect(rows.position.maxScrollExtent, 0, reason: 'all rows, x$scale');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('no word of a link is cut where the system sets small text '
        'larger than large text', (tester) async {
      final facts = StartupFacts(rows: _links(opening: 0), currentIndex: 0);
      for (final (device, window) in const [
        (DeviceClass.tablet, Size(1280, 800)),
        (DeviceClass.tablet, Size(1920, 1200)),
        (DeviceClass.desktop, Size(1600, 900)),
      ]) {
        await _Startup(device).show(
          tester,
          facts,
          window: window,
          scaler: const AndroidText.at200(),
        );
        for (final text in find.byType(RichText).evaluate()) {
          final drawn = text.renderObject! as RenderParagraph;
          expect(
            drawn.didExceedMaxLines,
            isFalse,
            reason: '${drawn.text.toPlainText()}, ${device.name}, $window',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a row says what people choose by, and what went wrong first', (
      tester,
    ) async {
      for (final device in DeviceClass.values) {
        await _Startup(device).show(
          tester,
          const StartupFacts(
            rows: [
              StartupRow(
                label: 'Orbit',
                provider: 'Nimbus',
                height: 1080,
                bytes: 2400000000,
                reachability: SourceReachability.reachable,
                playState: SourcePlayState.failed,
                wrong: 'no answer from the link',
              ),
              StartupRow(
                label: 'Lumen',
                provider: 'Nimbus',
                height: 2160,
                reachability: SourceReachability.reachable,
                playState: SourcePlayState.opening,
              ),
              StartupRow(
                label: 'Halo',
                height: 720,
                seeders: 12,
                reachability: SourceReachability.reachable,
              ),
            ],
            currentIndex: 1,
          ),
        );
        List<String> said(int row) => [
          for (final text in tester.widgetList<RichText>(
            find.descendant(
              of: find.byKey(PlayerKeys.startupRow(row)),
              matching: find.byType(RichText),
            ),
          ))
            // What belongs together isn't parted at the end of a line.
            text.text.toPlainText().replaceAll('\u00a0', ' '),
        ];
        expect(said(0), [
          'Orbit',
          'No answer from the link · 1080p · 2.2 GB · Nimbus',
        ]);
        expect(said(1), ['Lumen', 'Opening… · 4K · Nimbus']);
        expect(said(2).take(2), ['Halo', '720p · 12 seeders']);
        // The green dot has its word for a screen reader.
        expect(
          tester.getSemantics(find.byKey(PlayerKeys.startupRow(2))),
          isSemantics(
            label: 'Halo, 720p, 12 seeders, Reachable',
            isButton: true,
          ),
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    // Under it is the title's page, which is called like the film. Android says a
    // page's name only where it isn't the last one's.
    testWidgets('its name for a screen reader is not that of the page below', (
      tester,
    ) async {
      await _Startup().show(tester, const StartupFacts());
      expect(
        tester.getSemantics(find.bySemanticsLabel('Player, $_title')),
        isSemantics(isHeader: true, namesRoute: true),
      );
    });

    group('of the title is white:', () {
      for (final (device, window) in [
        (DeviceClass.phone, const Size(844, 390)),
        (DeviceClass.phone, const Size(390, 844)),
        (DeviceClass.tablet, _windows[DeviceClass.tablet]!),
        (DeviceClass.desktop, _windows[DeviceClass.desktop]!),
        (DeviceClass.tv, _windows[DeviceClass.tv]!),
      ]) {
        for (final (what, facts) in [
          (
            'while it opens',
            StartupFacts(
              rows: _links(opening: 1),
              currentIndex: 1,
              sourceName: _names[1],
              attempt: (index: 2, total: 7),
              reason: 'Orbit · 1080p gave no answer',
            ),
          ),
          ('once nothing plays', _dead(const [_vlc])),
          ('at a check', const StartupFacts(check: _needsYou)),
          ('at the files of a torrent', const StartupFacts(files: _videos)),
        ]) {
          for (final textScale in [1.0, if (device != DeviceClass.tv) 2.0]) {
            testWidgets('all can be read $what, ${device.name} '
                '${window.width.round()} wide, text x $textScale', (
              tester,
            ) async {
              _steering();
              final pictures = PagePictures();
              final startup = _Startup(device, pictures);
              await startup.show(
                tester,
                facts,
                window: window,
                textScale: textScale,
              );
              await pictures.give(tester, _backdrop);
              await tester.pump(const Duration(seconds: 1));
              final drawn = await DrawnWindow.of(tester);
              final corner = drawn.luminanceAt(const Offset(4, 4));
              expect(corner, greaterThan(0.12), reason: 'it is to be seen');

              final grounds = [
                for (final part in [
                  NfButton,
                  StartupHead,
                  StartupRows,
                  StartupNoRows,
                ])
                  for (final found in find.byType(part).evaluate())
                    tester.getRect(find.byElementPredicate((e) => e == found)),
              ];
              final words = [
                for (final word in drawnPieces(
                  tester,
                  find.byKey(PlayerKeys.startupView),
                ))
                  // What the list has scrolled out of the window isn't drawn.
                  if (word.$2.overlaps(Offset.zero & window) &&
                      !grounds.any((ground) => ground.overlaps(word.$2)))
                    word,
              ];
              expect(words, isNotEmpty);
              final faint = {
                for (final (word, place) in words)
                  if (drawn.contrastIn(place) case final seen when seen < 4.5)
                    word: seen,
                for (final sign
                    in find
                        .descendant(
                          of: find.byType(StartupWords),
                          matching: find.byType(Icon),
                        )
                        .evaluate())
                  if (drawn.contrastIn(
                        tester.getRect(
                          find.byElementPredicate((e) => e == sign),
                        ),
                      )
                      case final seen when seen < 3)
                    'the sign': seen,
              };
              expect(faint, isEmpty);
              expectNoShadows();
              await tester.pumpWidget(const SizedBox());
            });
          }
        }
      }
    });
  });

  group('presses', () {
    testWidgets('a row, also one that has failed, on every device', (
      tester,
    ) async {
      for (final device in DeviceClass.values) {
        final startup = _Startup(device);
        await startup.show(
          tester,
          StartupFacts(rows: _links(opening: 1), currentIndex: 1),
        );
        await _settle(tester);
        await tester.tap(find.byKey(PlayerKeys.startupRow(0)));
        await startup.show(
          tester,
          StartupFacts(rows: _links(failed: true), failed: true),
        );
        await _settle(tester);
        await tester.tap(find.byKey(PlayerKeys.startupRow(1)));
        await tester.tap(find.text('Try again'));
        expect(startup.said, ['pick 0', 'pick 1', 'retry'], reason: '$device');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a check that was closed on a phone can be opened again', (
      tester,
    ) async {
      final startup = _Startup();
      await startup.show(tester, const StartupFacts(check: _needsYou));
      await tester.tap(find.text('Verify'));
      await startup.show(
        tester,
        const StartupFacts(check: StartupCheck("Opening nimbus.example's…")),
      );
      expect(find.text('Verify'), findsNothing);
      // They close the page without an answer.
      await startup.show(tester, const StartupFacts(check: _needsYou));
      await tester.tap(find.text('Verify'));
      expect(startup.said, ['verify', 'verify']);
    });

    testWidgets('a video of a torrent', (tester) async {
      final startup = _Startup();
      await startup.show(tester, const StartupFacts(files: _videos));
      expect(find.text('2 files'), findsOneWidget);
      // As the options panel says it once it plays.
      expect(find.text('1.3 GB'), findsOneWidget);
      expect(find.text('1.4 GB'), findsOneWidget);
      await tester.tap(find.text(nameInParts('Show.S01E02.mkv')));
      expect(startup.said, ['file 5']);
    });

    testWidgets('another player, at once or out of several', (tester) async {
      for (final device in DeviceClass.values) {
        final startup = _Startup(device);
        await startup.show(tester, _dead(const [_vlc]));
        await _settle(tester);
        expect(
          find.text("VLC can't send Referer, which this source may need."),
          findsOneWidget,
          reason: '${device.name}: said before anybody presses',
        );
        await tester.tap(find.text('Open in VLC'));
        await tester.pump();
        expect(startup.said, ['open in vlc'], reason: device.name);

        startup.said.clear();
        await startup.show(tester, _dead(const [_mx, _vlc]));
        await tester.tap(find.text('Open in another player'));
        await tester.pumpAndSettle();
        expect(startup.said, isEmpty, reason: device.name);
        expect(find.text('MX Player'), findsOneWidget);
        await tester.tap(find.text('VLC'));
        await tester.pumpAndSettle();
        expect(startup.said, ['open in vlc'], reason: device.name);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('two quick presses open another player once', (tester) async {
      final startup = _Startup()..opens = true;
      await startup.show(tester, _dead(const [_vlc]));
      await tester.tap(find.text('Open in VLC'));
      await tester.tap(find.text('Open in VLC'));
      await tester.pump();
      await tester.tap(find.text('Open in VLC'));
      expect(startup.said, ['open in vlc'], reason: 'the page is closing');
    });

    testWidgets('one that did not open can be pressed again', (tester) async {
      final startup = _Startup();
      await startup.show(tester, _dead(const [_vlc]));
      for (var times = 1; times <= 2; times++) {
        await tester.tap(find.text('Open in VLC'));
        await tester.pump();
        expect(startup.said, List.filled(times, 'open in vlc'));
      }
    });

    testWidgets('no other player where none can open', (tester) async {
      final startup = _Startup(DeviceClass.tablet)..elsewhere = false;
      await startup.show(tester, _dead(const [_vlc]));
      expect(find.text('Try again'), findsOneWidget);
      expect(find.textContaining('VLC'), findsNothing);
    });

    testWidgets('two clicks beside the rows, or on the words', (tester) async {
      final startup = _Startup(DeviceClass.desktop);
      await startup.show(
        tester,
        StartupFacts(
          rows: _links(opening: 1),
          currentIndex: 1,
          sourceName: _names[1],
        ),
      );
      for (final at in [
        const Offset(20, 400),
        tester.getCenter(find.text('Trying Nimbus · 2160p HDR')),
      ]) {
        await tester.tapAt(at);
        await tester.pump(kDoubleTapMinTime);
        await tester.tapAt(at);
        await tester.pump();
      }
      expect(startup.said, ['full screen', 'full screen']);

      startup.said.clear();
      await tester.tap(find.byKey(PlayerKeys.startupRow(2)));
      expect(startup.said, ['pick 2'], reason: 'a row waits for no second one');
      // The recogniser of the two clicks counts on after the last one.
      await tester.pump(kDoubleTapTimeout);
    });
  });

  group('with a remote', () {
    testWidgets('two OKs on Play open the player, and leave it open', (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, const StartupFacts());
      expect(_focus(), _parked);
      await _press(tester, _ok);
      await _press(tester, _ok);
      expect(startup.said, isEmpty);
      expect(startup.onPage, isEmpty, reason: 'nor is it for the film');

      // Or the links are there before the second one.
      await startup.show(
        tester,
        StartupFacts(rows: _links(opening: 0), currentIndex: 0),
      );
      expect(_focus(), _names[0]);
      await _press(tester, _ok);
      expect(startup.said, isEmpty);
      await _settle(tester);
      await _press(tester, _ok);
      expect(startup.said, ['pick 0']);
    });

    testWidgets(
      'an arrow and an OK do nothing while there is nothing to press',
      (tester) async {
        _steering();
        final startup = _Startup(DeviceClass.tv);
        await startup.show(tester, const StartupFacts());
        for (final arrow in [
          _down,
          _up,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
        ]) {
          await _press(tester, arrow);
          expect(_focus(), _parked);
          await _press(tester, _ok);
        }
        expect(startup.said, isEmpty);
        expect(startup.onPage, isEmpty, reason: 'nor is it for the film');
        await startup.show(tester, StartupFacts(rows: _links()));
        expect(_focus(), _names[0], reason: 'nobody has moved it');
      },
    );

    testWidgets("other keys are the page's, Back too", (tester) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, const StartupFacts());
      await _press(tester, LogicalKeyboardKey.mediaPlayPause);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(startup.onPage, [
        LogicalKeyboardKey.mediaPlayPause,
        LogicalKeyboardKey.escape,
      ]);
    });

    testWidgets('the focus goes along with the link that is opened', (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, StartupFacts(rows: _links(count: 40)));
      expect(_focus(), _names[0]);
      for (final place in [1, 2, 30]) {
        await startup.show(
          tester,
          StartupFacts(
            rows: _links(count: 40, opening: place),
            currentIndex: place,
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(_focus(), _links(count: 40)[place].label);
      }
      expect(startup.said, isEmpty);
    });

    testWidgets('an arrow holds the pick until OK', (tester) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      StartupFacts opening(int place) => StartupFacts(
        rows: _links(opening: place),
        currentIndex: place,
      );
      await startup.show(tester, opening(0));
      await _press(tester, _down);
      await _press(tester, _down);
      expect(startup.said, ['hold'], reason: 'told once');
      expect(_focus(), _names[2]);

      // The one that was under way fails, and nothing takes its place.
      await startup.show(tester, StartupFacts(rows: _links()));
      expect(find.text('Choose a source'), findsOneWidget);
      expect(_focus(), _names[2]);

      // A player that goes on all the same doesn't take the focus along.
      await startup.show(tester, opening(1));
      expect(_focus(), _names[2]);

      await _press(tester, _ok);
      expect(startup.said, ['hold', 'pick 2']);
      await startup.show(tester, opening(2));
      await startup.show(tester, opening(3));
      expect(_focus(), _names[3], reason: 'the pick is over');

      await _press(tester, _up);
      expect(startup.said.last, 'hold', reason: 'and can be held again');
    });

    testWidgets('an arrow at the end of the list holds it too', (tester) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(
        tester,
        StartupFacts(rows: _links(opening: 0), currentIndex: 0),
      );
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(startup.said, ['hold']);
      expect(_focus(), _names[0]);
    });

    testWidgets('a row that goes hands the focus to its neighbour', (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, StartupFacts(rows: _links()));
      await _press(tester, _down);
      await _press(tester, _down);
      expect(_focus(), _names[2]);

      final fewer = _links()..removeAt(2);
      await startup.show(tester, StartupFacts(rows: fewer));
      expect(_focus(), _names[3]);

      // One over it goes: the focus stays on its own.
      await startup.show(tester, StartupFacts(rows: [...fewer]..removeAt(0)));
      expect(_focus(), _names[3]);
      await _press(tester, _ok);
      expect(startup.said, ['hold', 'pick 1']);
    });

    testWidgets("after a torrent's file the focus is on the link that opens", (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      final opening = StartupFacts(rows: _links(opening: 0), currentIndex: 0);
      await startup.show(tester, const StartupFacts(files: _videos));
      await _settle(tester);
      await _press(tester, _down);
      expect(_focus(), _videos[1].name);
      await _press(tester, _ok);
      await startup.show(tester, opening);
      expect(_focus(), _names[0]);

      // The other way about.
      await _settle(tester);
      await startup.show(tester, const StartupFacts(files: _videos));
      expect(_focus(), _videos[0].name);
    });

    testWidgets('Verify, closed, and Verify again', (tester) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, const StartupFacts());
      for (var times = 1; times <= 2; times++) {
        await startup.show(tester, const StartupFacts(check: _needsYou));
        expect(_focus(), 'player-startup-verify');
        await _settle(tester);
        await _press(tester, _ok);
        expect(startup.said, List.filled(times, 'verify'));
        await startup.show(
          tester,
          const StartupFacts(check: StartupCheck('Opening…')),
        );
        expect(_focus(), _parked);
      }
    });

    testWidgets('an OK presses nothing by itself when the rows go', (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      final facts = StartupFacts(rows: _links(opening: 1), currentIndex: 1);
      await startup.show(tester, facts);
      await _press(tester, _down);
      expect(_focus(), _names[2]);
      await startup.show(tester, const StartupFacts());
      expect(_focus(), _parked);
      await _settle(tester);
      await _press(tester, _ok);
      expect(startup.said, ['hold']);

      await startup.show(tester, facts);
      expect(_focus(), _names[1]);
      await startup.show(tester, const StartupFacts(check: _needsYou));
      expect(_focus(), 'player-startup-verify');
    });

    testWidgets('once nothing plays: Try again, and the rows beside it', (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(
        tester,
        StartupFacts(rows: _links(opening: 1, count: 2), currentIndex: 1),
      );
      await startup.show(
        tester,
        StartupFacts(rows: _links(failed: true, count: 2), failed: true),
      );
      expect(_focus(), 'player-startup-tryAgain');
      await _press(tester, _right);
      expect(_focus(), _names[1], reason: 'the one that was tried last');
      await _press(tester, _down);
      expect(_focus(), _names[1], reason: 'the last one');
      await _press(tester, _up);
      expect(_focus(), _names[0]);
      await _press(tester, _left);
      expect(_focus(), 'player-startup-tryAgain');
      expect(startup.said, isEmpty, reason: 'there is nothing to hold');
      await _settle(tester);
      await _press(tester, _ok);
      expect(startup.said, ['retry']);
      await startup.show(tester, const StartupFacts());
      expect(_focus(), _parked);
    });

    testWidgets('to another player, and back from the choice of one', (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, _dead(const [_mx, _vlc]));
      expect(_focus(), 'player-startup-elsewhere');
      await _press(tester, LogicalKeyboardKey.arrowRight);
      expect(_focus(), 'player-startup-tryAgain');
      await _press(tester, LogicalKeyboardKey.arrowLeft);
      expect(_focus(), 'player-startup-elsewhere');
      await _press(tester, _right);
      await _press(tester, _right);
      expect(_focus(), _names[0]);
      await _press(tester, _left);
      expect(_focus(), 'player-startup-tryAgain');
      await _press(tester, _left);
      expect(_focus(), 'player-startup-elsewhere');

      await _press(tester, _ok);
      await tester.pumpAndSettle();
      expect(find.text('MX Player'), findsOneWidget);
      startup.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('MX Player'), findsNothing);
      expect(_focus(), 'player-startup-elsewhere');
      expect(startup.said, isEmpty);

      await _settle(tester);
      await _press(tester, _ok);
      await tester.pumpAndSettle();
      await _press(tester, _down);
      await _press(tester, _ok);
      await tester.pumpAndSettle();
      expect(startup.said, ['open in vlc']);
      expect(_focus(), 'player-startup-elsewhere');
    });

    testWidgets('a dialog over the player keeps the focus, and gives it back', (
      tester,
    ) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, const StartupFacts());
      await _dialog(tester, startup);
      expect(_focus(), 'dialog');
      await startup.show(
        tester,
        StartupFacts(rows: _links(opening: 1), currentIndex: 1),
      );
      expect(_focus(), 'dialog');

      startup.navigator.currentState!.pop();
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(_focus(), _names[1]);
    });

    testWidgets('everything has failed under a dialog', (tester) async {
      _steering();
      for (final moved in [false, true]) {
        final startup = _Startup(DeviceClass.tv);
        await startup.show(
          tester,
          StartupFacts(rows: _links(opening: 1), currentIndex: 1),
        );
        if (moved) await _press(tester, _down);
        await _dialog(tester, startup);
        await startup.show(
          tester,
          StartupFacts(rows: _links(failed: true), failed: true),
        );
        expect(_focus(), 'dialog');
        startup.navigator.currentState!.pop();
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expect(
          _focus(),
          moved ? _names[2] : 'player-startup-tryAgain',
          reason: 'as without the dialog',
        );
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the list', () {
    double top(WidgetTester tester, int place) =>
        tester.getRect(find.byKey(PlayerKeys.startupRow(place))).top -
        tester.getRect(find.byType(StartupRows)).top;

    testWidgets(
      'goes along with the link that is opened, second from the top',
      (tester) async {
        final startup = _Startup();
        StartupFacts opening(int place) => StartupFacts(
          rows: _links(count: 40, opening: place),
          currentIndex: place,
        );
        await startup.show(tester, opening(0));
        await startup.show(tester, opening(5));
        await _still(tester);
        final row = tester.getSize(find.byKey(PlayerKeys.startupRow(5))).height;
        expect(top(tester, 5), closeTo(row, 6));

        // Far away it opens there.
        await startup.show(tester, opening(30));
        await _still(tester);
        expect(find.byKey(PlayerKeys.startupRow(30)), findsOneWidget);
      },
    );

    testWidgets('stays under a finger as another link is opened', (
      tester,
    ) async {
      final startup = _Startup();
      StartupFacts opening(int place) => StartupFacts(
        rows: _links(count: 40, opening: place),
        currentIndex: place,
      );
      double offset() => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(StartupRows),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .pixels;
      await startup.show(tester, opening(0));
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(StartupRows)),
      );
      for (var moves = 0; moves < 4; moves++) {
        await finger.moveBy(const Offset(0, -30));
        await tester.pump();
      }
      final held = offset();
      expect(held, greaterThan(0));
      for (final place in [2, 30]) {
        await startup.show(tester, opening(place));
        await tester.pump(const Duration(milliseconds: 300));
        expect(offset(), held, reason: 'near by, and far away');
      }
      await finger.up();
      await _still(tester);
      await startup.show(tester, opening(31));
      await _still(tester);
      expect(find.byKey(PlayerKeys.startupRow(31)), findsOneWidget);
    });

    for (final (name, mouse) in const [
      ('goes back to its first row once all have failed', false),
      ('stays under a mouse then', true),
    ]) {
      testWidgets(name, (tester) async {
        final startup = _Startup(DeviceClass.desktop);
        double offset() => tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byType(StartupRows),
                matching: find.byType(Scrollable),
              ),
            )
            .position
            .pixels;
        await startup.show(
          tester,
          StartupFacts(rows: _links(count: 40, opening: 38), currentIndex: 38),
        );
        await startup.show(
          tester,
          StartupFacts(rows: _links(count: 40, opening: 39), currentIndex: 39),
        );
        await _still(tester);
        final before = offset();
        expect(before, greaterThan(0));
        if (mouse) {
          final pointer = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          await pointer.addPointer(
            location: tester.getCenter(find.byType(StartupRows)),
          );
          await tester.pump();
        }
        await startup.show(
          tester,
          StartupFacts(
            rows: _links(count: 40, failed: true),
            failed: true,
            failure: const NoSourcesPlayableFailure(40),
          ),
        );
        await _still(tester);
        expect(offset(), mouse ? before : 0);
      });
    }

    testWidgets('stays where it was scrolled as checks land', (tester) async {
      final startup = _Startup();
      final rows = _links(count: 40, opening: 0);
      await startup.show(tester, StartupFacts(rows: rows, currentIndex: 0));
      await tester.drag(find.byType(StartupRows), const Offset(0, -300));
      await _still(tester);
      final before = tester
          .widgetList<StartupRowTile>(find.byType(StartupRowTile))
          .map((tile) => tile.row.title)
          .toList();
      rows[1] = StartupRow(
        label: rows[1].label,
        reachability: SourceReachability.unreachable,
      );
      await startup.show(
        tester,
        StartupFacts(rows: [...rows], currentIndex: 0),
      );
      await _still(tester);
      expect(
        tester
            .widgetList<StartupRowTile>(find.byType(StartupRowTile))
            .map((tile) => tile.row.title),
        before,
      );
    });

    testWidgets('a check that lands builds its row again and no other part', (
      tester,
    ) async {
      for (final device in DeviceClass.values) {
        final startup = _Startup(device);
        StartupFacts facts(SourceReachability found) => StartupFacts(
          rows: [
            ..._links(opening: 0).take(3),
            StartupRow(label: 'Drift', reachability: found),
          ],
          currentIndex: 0,
          sourceName: _names[0],
        );
        await startup.show(tester, facts(SourceReachability.notChecked));

        final built = <String>[];
        debugOnRebuildDirtyWidget = (element, _) {
          final row = element
              .findAncestorWidgetOfExactType<StartupRowTile>()
              ?.row
              .title;
          switch (element.widget) {
            case StartupRowTile(:final row):
              built.add('row ${row.title}');
            case Text(:final data) when row != 'Drift':
              built.add('text $data');
            case NfButton() || NfArtwork() || NfSpinner():
              built.add('${element.widget.runtimeType}');
          }
        };
        try {
          await startup.show(tester, facts(SourceReachability.reachable));
        } finally {
          debugOnRebuildDirtyWidget = null;
        }
        expect(built, ['row Drift'], reason: device.name);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('numbers that run build no row and no button', (tester) async {
      for (final (name, facts) in <(String, StartupFacts Function(int))>[
        (
          "a torrent's peers",
          (tick) => StartupFacts(
            rows: _links(opening: 0),
            currentIndex: 0,
            detail: '$tick/40 peers',
          ),
        ),
        (
          "a check's seconds",
          (tick) => StartupFacts(
            check: StartupCheck('Checking… $tick s', counts: true),
          ),
        ),
      ]) {
        final startup = _Startup(DeviceClass.tv);
        await startup.show(tester, facts(1));
        final built = <Type>[];
        debugOnRebuildDirtyWidget = (element, _) {
          if (element.widget case StartupRowTile() || NfButton()) {
            built.add(element.widget.runtimeType);
          }
        };
        try {
          await startup.show(tester, facts(2));
        } finally {
          debugOnRebuildDirtyWidget = null;
        }
        expect(find.textContaining('2'), findsWidgets);
        expect(built, isEmpty, reason: name);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('between two videos', () {
    testWidgets('a line over the last picture, and no more', (tester) async {
      _steering();
      for (final device in DeviceClass.values) {
        final startup = _Startup(device);
        await startup.show(
          tester,
          StartupFacts(
            rows: _links(opening: 0),
            currentIndex: 0,
            sourceName: _names[0],
            overPicture: true,
          ),
        );
        expect(find.byType(BetweenLine), findsOneWidget);
        expect(find.text('Trying Orbit · 1080p'), findsOneWidget);
        expect(find.byType(NfSpinner), findsOneWidget);
        expect(find.byType(StartupRowTile), findsNothing);
        expect(find.byType(NfArtwork), findsNothing);
        expect(_focus(), isNot(_parked), reason: 'the player keeps it');
        await tester.tapAt(tester.getCenter(find.byType(BetweenLine)));
        expect(startup.onFilm, 1);
        final back = find.byKey(PlayerKeys.startupBack);
        if (device == DeviceClass.tv) {
          expect(back, findsNothing, reason: 'the remote has one');
        } else {
          await tester.tap(back);
          expect(startup.said, ['back']);
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the whole view as soon as somebody is needed', (tester) async {
      _steering();
      final startup = _Startup(DeviceClass.tv);
      await startup.show(tester, const StartupFacts(overPicture: true));
      await startup.show(
        tester,
        const StartupFacts(check: _needsYou, overPicture: true),
      );
      expect(find.byType(BetweenLine), findsNothing);
      expect(_focus(), 'player-startup-verify');
    });
  });

  testWidgets('a screen reader hears what goes on, but no running numbers', (
    tester,
  ) async {
    final startup = _Startup();
    Finder live(String line) => find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.liveRegion == true,
      ),
      matching: find.text(line),
    );
    await startup.show(tester, const StartupFacts(status: 'Getting links…'));
    expect(live('Getting links…'), findsOneWidget);
    await startup.show(
      tester,
      const StartupFacts(check: StartupCheck('Checking… 7 s', counts: true)),
    );
    expect(live('Checking… 7 s'), findsNothing);
    expect(find.text('Checking… 7 s'), findsOneWidget);
    await startup.show(
      tester,
      const StartupFacts(check: StartupCheck('Update WebView')),
    );
    expect(live('Update WebView'), findsOneWidget);
  });

  group('before the first picture,', () {
    for (final MapEntry(key: device, value: window) in _windows.entries) {
      for (final (name, facts) in [
        (
          'trying',
          StartupFacts(
            rows: _links(opening: 1),
            currentIndex: 1,
            sourceName: _names[1],
            attempt: (index: 2, total: 7),
          ),
        ),
        (
          'failed',
          StartupFacts(
            rows: _links(failed: true),
            failed: true,
            status:
                'None of the 7 sources would play - no answer from the link',
          ),
        ),
        ('verify', const StartupFacts(check: _needsYou)),
      ]) {
        testWidgets('golden: $name, ${device.name}', (tester) async {
          _steering();
          await _Startup(device).show(tester, facts, window: window);
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/startup_${name}_${device.name}.png'),
          );
        }, skip: skipGoldens);
      }
    }
  });
}
