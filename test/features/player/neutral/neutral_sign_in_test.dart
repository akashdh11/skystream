/// A Wi-Fi that first wants a sign-in, as a hotel's does: the player says so in
/// place of blaming a source, and goes on by itself after the sign-in.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/net/offline_probe.dart';
import 'package:skystream/common/net/sign_in_probe.dart';
import 'package:skystream/features/player/application/link_reload_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/next_episode_time.dart'
    show kNextLinksLast;
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/fake_sign_in_probe.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.mp4', source: 'B 720p'),
];
const _a = 'open:https://a.test/film.mp4';

/// Two that such a Wi-Fi can answer for: with its page.
const _open = <StreamResult>[
  StreamResult(url: 'http://a.test/film.mp4', source: 'A 1080p'),
  StreamResult(url: 'http://b.test/film.mp4', source: 'B 720p'),
];
const _at = Duration(minutes: 2);

/// The first of them with the link that whoever gave it has now.
const _new = StreamResult(url: 'http://a.test/new.mp4', source: 'A 1080p');
const _opensNew = 'open:http://a.test/new.mp4@120000';

/// The page of the Wi-Fi, which comes in place of every film at a plain address.
const _page = CheckResult(
  kind: CheckClass.answers,
  outcome: ProbeOutcome.notVideo,
  status: 200,
);

void main() {
  late FakePlayerEngine engine;
  late FakeSignInProbe wifi;
  late AppLocalizations l10n;

  /// What the check of a source finds behind that Wi-Fi.
  late CheckResult found;

  /// What the servers say that it finds in another way, by their hosts.
  final answers = <String, CheckResult>{};

  /// The hosts that were checked.
  final checked = <String>[];

  /// Whoever gave the links, as they are asked for them again, and for each ask
  /// whether it was a quiet one.
  late Future<List<StreamResult>?> Function() links;
  final asked = <bool>[];

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    wifi = FakeSignInProbe(wanted: true);
    found = _page;
    answers.clear();
    checked.clear();
    links = () async => null;
    asked.clear();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  Future<void> open(
    WidgetTester tester, {
    List<StreamResult> sources = _two,
    bool isTv = true,
    String picture = '',
    OfflineProbe? probe,
  }) => pumpPlayerOn(
    tester,
    engine,
    isTv: isTv,
    preloadedStreams: sources,
    item: MultimediaItem(title: 'Film', url: 'film', posterUrl: picture),
    overrides: [
      signInProbeProvider.overrideWithValue(wifi),
      if (probe != null) offlineProbeProvider.overrideWithValue(probe),
      sourceCheckProvider.overrideWithValue((link) async {
        final at = Uri.parse(link.url);
        checked.add(at.host);
        // Its page can't come over a sealed line.
        final isNobody = found == _page && at.isScheme('https');
        return answers[at.host] ?? (isNobody ? noAnswer : found);
      }),
      linkReloadProvider.overrideWithValue(({
        required MultimediaItem item,
        required Episode? episode,
        required String videoUrl,
        required StreamResult playing,
        required bool quietly,
        required CallScope scope,
      }) {
        asked.add(quietly);
        return links();
      }),
    ],
  );

  /// A film that plays at [_at], and whose engine gives up there.
  Future<void> breakOff(
    WidgetTester tester, {
    FailureKind kind = FailureKind.network,
  }) async {
    await firstFrame(tester, engine);
    await report(tester, engine, position: _at);
    engine
      ..calls.clear()
      ..fail(kind);
    await settle(tester);
  }

  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var s = 0; s < seconds; s++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// The person is back from the page, and has signed in there, or not.
  Future<void> comeBack(WidgetTester tester, {required bool signedIn}) async {
    if (signedIn) {
      wifi.wanted = false;
      found = await answeringCheck(_two.first);
    }
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
  }

  List<String> since() => [
    for (final call in told(engine))
      if (call.startsWith('open:')) call,
  ];

  final chip = find.byKey(PlayerKeys.skipChip);
  Finder button(String label) => find.widgetWithText(NfButton, label);

  for (final (what, answer) in [
    ('its page comes in place of the film', _page),
    ('nobody answers', noAnswer),
  ]) {
    testWidgets(
      'a film whose Wi-Fi wants a sign-in waits for that at its place, where '
      '$what',
      variant: texturePlatform,
      (tester) async {
        found = answer;
        await open(tester, sources: _open);
        await breakOff(tester);
        await wait(tester, 3);
        expect(find.text(l10n.wifiSignInTitle), findsOneWidget);
        expect(chip, findsOneWidget);
        expect(find.text(l10n.wifiSignInOpen), findsOneWidget);
        expect(find.byKey(PlayerKeys.startupView), findsNothing);
        engine.calls.clear();
        await wait(tester, 120);
        expect(since(), isEmpty, reason: 'no source is at fault');
        expect(find.text(l10n.wifiSignInTitle), findsOneWidget);

        await tester.tap(chip);
        await settle(tester);
        expect(wifi.opened, 1);

        await comeBack(tester, signedIn: false);
        await wait(tester, 30);
        expect(since(), isEmpty);
        expect(chip, findsOneWidget);

        await comeBack(tester, signedIn: true);
        await wait(tester, 2);
        expect(since(), ['open:http://a.test/film.mp4@120000']);
        await firstFrame(tester, engine);
        expect(find.text(l10n.wifiSignInTitle), findsNothing);
        expect(chip, findsNothing);
      },
    );
  }

  for (final kind in [
    FailureKind.source,
    FailureKind.wholeFileOnly,
    FailureKind.expired,
  ]) {
    testWidgets(
      'an engine that got the page in place of the film blames no source for it '
      '(${kind.name})',
      variant: texturePlatform,
      (tester) async {
        await open(tester, sources: _open);
        await breakOff(tester, kind: kind);
        await wait(tester, 3);
        expect(chip, findsOneWidget);
        expect(find.byKey(PlayerKeys.startupView), findsNothing);

        // Nor where the wait is on: pressed, Play opens the source once more.
        engine.calls.clear();
        playerHooks(tester).debugSession.play();
        await settle(tester);
        expect(since(), ['open:http://a.test/film.mp4@120000']);
        engine
          ..calls.clear()
          ..fail(kind);
        await wait(tester, 60);
        expect(since(), isEmpty);
        expect(find.text(l10n.wifiSignInTitle), findsOneWidget);

        await comeBack(tester, signedIn: true);
        await wait(tester, 2);
        expect(since(), ['open:http://a.test/film.mp4@120000']);
      },
    );
  }

  testWidgets(
    'a page in mid-film leads to the sign-in at once, and not only after the ask '
    'for a new link',
    variant: texturePlatform,
    (tester) async {
      // Behind such a Wi-Fi nobody answers that one.
      links = () => Completer<List<StreamResult>?>().future;
      await open(tester, sources: _open);
      await breakOff(tester, kind: FailureKind.expired);
      expect(chip, findsOneWidget);
      expect(find.text(l10n.wifiSignInTitle), findsOneWidget);
      expect(asked, [true]);
      await wait(tester, 60);
      expect(since(), isEmpty, reason: 'no source is at fault');

      await comeBack(tester, signedIn: true);
      await wait(tester, 2);
      expect(since(), ['open:http://a.test/film.mp4@120000']);
      await firstFrame(tester, engine);
      expect(chip, findsNothing);
    },
  );

  testWidgets(
    'a link that is gone gets its new one at once, whatever the look for a '
    'sign-in still waits for',
    variant: texturePlatform,
    (tester) async {
      wifi.holds = true;
      links = () async => const [_new];
      await open(tester, sources: _open);
      await breakOff(tester, kind: FailureKind.expired);
      expect(since(), [_opensNew]);
      expect(asked, [true]);

      // What the system says then is of no use to anybody.
      await firstFrame(tester, engine);
      if (wifi.asks > 0) wifi.land(wanted: true);
      await wait(tester, 5);
      expect(chip, findsNothing);
      expect(since(), [_opensNew]);
    },
  );

  testWidgets(
    'where the page is the site\'s, the new link that is on its way is waited for',
    variant: texturePlatform,
    (tester) async {
      wifi.wanted = false;
      final answer = Completer<List<StreamResult>?>();
      links = () => answer.future;
      await open(tester, sources: _open);
      await breakOff(tester, kind: FailureKind.expired);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expect(chip, findsNothing);
      expect(since(), isEmpty);
      expect(asked, [true]);

      answer.complete(const [_new]);
      await settle(tester);
      expect(since(), [_opensNew]);
      expect(asked, [true]);
    },
  );

  testWidgets(
    'a new link that is there already opens without a look for a sign-in',
    variant: texturePlatform,
    (tester) async {
      links = () async => const [_new];
      await open(tester, sources: _open);
      await firstFrame(tester, engine);
      Future<void> plays(Duration loaded) =>
          report(tester, engine, position: _at, buffered: _at + loaded);
      await plays(const Duration(minutes: 1));
      engine.fail(FailureKind.expired, recoverable: true);
      await settle(tester);
      expect(asked, [true]);
      expect(since(), hasLength(1));

      engine
        ..calls.clear()
        ..fail(FailureKind.expired);
      await settle(tester);
      expect(since(), [_opensNew]);
      expect(checked, isEmpty);
      expect(wifi.asks, 0);
    },
  );

  testWidgets(
    'one that has grown old in a long pause says nothing of the Wi-Fi now',
    variant: texturePlatform,
    (tester) async {
      links = () async => const [_new];
      await open(tester, sources: _open);
      await firstFrame(tester, engine);
      await playerHooks(tester).debugPlayback.pause();
      await report(
        tester,
        engine,
        paused: true,
        position: _at,
        buffered: _at + const Duration(minutes: 1),
      );
      engine.fail(FailureKind.expired, recoverable: true);
      await settle(tester);
      expect(asked, [true]);
      await wait(tester, kNextLinksLast.inSeconds);
      expect(since(), hasLength(1));
      expect(asked, [true]);

      links = () => Completer<List<StreamResult>?>().future;
      engine
        ..calls.clear()
        ..fail(FailureKind.expired);
      await settle(tester);
      expect(chip, findsOneWidget);
      expect(asked, [true, true]);
      expect(since(), isEmpty);
    },
  );

  for (final (what, sources, status) in [
    ('over a sealed line', _two, null),
    ('that its server has refused', _open, 403),
  ]) {
    testWidgets(
      'nobody looks for a sign-in for a link $what: a new one is asked for',
      variant: texturePlatform,
      (tester) async {
        links = () => Completer<List<StreamResult>?>().future;
        await open(tester, sources: sources);
        await firstFrame(tester, engine);
        await report(tester, engine, position: _at);
        engine.fail(FailureKind.expired, httpStatus: status);
        await settle(tester);
        expect(asked, [false]);
        expect(find.text(l10n.playerReconnecting), findsOneWidget);
        expect(checked, isEmpty);
        expect(wifi.asks, 0);
      },
    );
  }

  testWidgets(
    'a film that is broken itself is left at once where no sign-in is wanted',
    variant: texturePlatform,
    (tester) async {
      wifi.wanted = false;
      found = await answeringCheck(_open.first);
      await open(tester, sources: _open);
      await breakOff(tester, kind: FailureKind.source);
      expect(since(), ['open:http://b.test/film.mp4@120000']);
      expect(checked, ['a.test']);
      expect(wifi.asks, 0);
    },
  );

  testWidgets(
    'a system that notices late is heard, while the trouble lasts',
    variant: texturePlatform,
    (tester) async {
      wifi.wanted = false;
      found = noAnswer;
      await open(tester);
      await breakOff(tester);
      await wait(tester, 4);
      expect(chip, findsNothing);
      wifi.wanted = true;
      await wait(tester, 10);
      expect(chip, findsOneWidget);
      expect(find.text(l10n.wifiSignInTitle), findsOneWidget);

      // And so is one that notices the sign-in without a return to the app.
      wifi.wanted = false;
      engine.calls.clear();
      found = await answeringCheck(_two.first);
      await wait(tester, 10);
      expect(since(), ['$_a@120000']);
    },
  );

  testWidgets(
    "a server's own no ends that wait: the link has run out meanwhile",
    variant: texturePlatform,
    (tester) async {
      found = noAnswer;
      await open(tester);
      await breakOff(tester);
      await wait(tester, 3);
      expect(chip, findsOneWidget);
      found = await goneCheck(_two.first);
      await wait(tester, 10);
      expect(since(), ['open:https://b.test/film.mp4@120000']);
      expect(chip, findsNothing);
    },
  );

  testWidgets(
    'a source that answers ends that wait, whatever the system says',
    variant: texturePlatform,
    (tester) async {
      found = noAnswer;
      await open(tester);
      await breakOff(tester);
      await wait(tester, 3);
      expect(chip, findsOneWidget);
      engine.calls.clear();
      found = await answeringCheck(_two.first);
      // It looks every ten seconds, as without a network.
      await wait(tester, 10);
      expect(since(), ['$_a@120000']);
      expect(chip, findsNothing);
    },
  );

  testWidgets(
    'a Wi-Fi that wants none leaves the wait as it was, and is asked once where '
    'that is a request',
    variant: texturePlatform,
    (tester) async {
      wifi
        ..wanted = false
        ..asksTheNetwork = true;
      found = noAnswer;
      await open(tester);
      await breakOff(tester);
      await wait(tester, 90);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      expect(chip, findsNothing);
      expect(checked.length, greaterThan(10));
      expect(wifi.asks, 1);
    },
  );

  testWidgets(
    'behind such a Wi-Fi Windows says "none": it is the sign-in that is waited '
    'for all the same',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        sources: _open,
        probe: OfflineProbe(hasAddress: () async => true),
      );
      await sendConnectivity(tester, const ['none']);
      await breakOff(tester);
      await wait(tester, 3);
      expect(find.text(l10n.wifiSignInTitle), findsOneWidget);
      expect(find.text(l10n.playerWaitingForNetwork), findsNothing);
      expect(chip, findsOneWidget);

      await comeBack(tester, signedIn: true);
      await wait(tester, 2);
      expect(since(), contains('open:http://a.test/film.mp4@120000'));
    },
  );

  testWidgets(
    'without a network at all it is the network that is waited for',
    variant: texturePlatform,
    (tester) async {
      found = noAnswer;
      await open(tester);
      await breakOff(tester);
      await wait(tester, 3);
      expect(chip, findsOneWidget);
      await sendConnectivity(tester, const ['none']);
      await settle(tester);
      expect(chip, findsNothing);
      expect(find.text(l10n.playerWaitingForNetwork), findsOneWidget);

      await sendConnectivity(tester, const ['wifi']);
      await wait(tester, 3);
      expect(find.text(l10n.wifiSignInTitle), findsOneWidget);
      expect(chip, findsOneWidget);
    },
  );

  testWidgets(
    'where its page does not open, it says so',
    variant: texturePlatform,
    (tester) async {
      wifi.opens = false;
      found = noAnswer;
      await open(tester);
      await breakOff(tester);
      await wait(tester, 3);
      await tester.tap(chip);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(l10n.wifiSignInNotOpened), findsOneWidget);
      await wait(tester, 10);
    },
  );

  testWidgets(
    'one that has shown no picture yet waits behind the button to it',
    variant: texturePlatform,
    (tester) async {
      found = noAnswer;
      await open(tester);
      engine.fail(FailureKind.network);
      await settle(tester);
      await wait(tester, 3);
      final startup = find.byKey(PlayerKeys.startupView);
      expect(startup, findsOneWidget);
      expect(find.text(l10n.wifiSignInTitle), findsOneWidget);
      expect(find.text(l10n.wifiSignInBody), findsOneWidget);
      engine.calls.clear();
      await tester.tap(button(l10n.wifiSignInOpen));
      await settle(tester);
      expect(wifi.opened, 1);
      await wait(tester, 60);
      expect(since(), isEmpty);

      await comeBack(tester, signedIn: true);
      await wait(tester, 2);
      expect(since(), [startsWith(_a)]);
    },
  );

  testWidgets(
    'where nothing plays any more it stands before "Try again"',
    variant: texturePlatform,
    (tester) async {
      wifi.holds = true;
      await open(tester, sources: [_two.first]);
      engine.fail(FailureKind.source);
      await settle(tester);
      await wait(tester, 20);
      expect(button(l10n.playerStartupTryAgain), findsOneWidget);
      expect(button(l10n.wifiSignInOpen), findsNothing);
      final said = find.textContaining(l10n.playerReasonPlaybackError);
      expect(find.text(l10n.wifiSignInTitle), findsNothing);

      wifi
        ..holds = false
        ..land(wanted: true);
      await settle(tester);
      expect(find.text(l10n.wifiSignInTitle), findsOneWidget);
      expect(said, findsNothing);
      expect(
        tester.getTopLeft(button(l10n.wifiSignInOpen)).dx,
        lessThan(tester.getTopLeft(button(l10n.playerStartupTryAgain)).dx),
      );

      // A source that is picked now waits for it too.
      await tester.tap(find.byKey(PlayerKeys.startupRow(0)));
      await settle(tester);
      engine
        ..calls.clear()
        ..fail(FailureKind.network);
      await settle(tester);
      await wait(tester, 60);
      expect(since(), isEmpty);
      expect(button(l10n.wifiSignInOpen), findsOneWidget);

      await comeBack(tester, signedIn: true);
      await wait(tester, 2);
      expect(since(), [startsWith(_a)]);
      await firstFrame(tester, engine);
      expect(find.text(l10n.wifiSignInTitle), findsNothing);
    },
  );

  testWidgets(
    'a failed screen tries again by itself after the sign-in',
    variant: texturePlatform,
    (tester) async {
      await open(tester, sources: [_two.first]);
      engine.fail(FailureKind.source);
      await settle(tester);
      await wait(tester, 20);
      expect(button(l10n.wifiSignInOpen), findsOneWidget);
      expect(button(l10n.playerStartupTryAgain), findsOneWidget);
      engine.calls.clear();
      await comeBack(tester, signedIn: true);
      await wait(tester, 2);
      expect(since(), [startsWith(_a)]);
      expect(find.text(l10n.wifiSignInTitle), findsNothing);
    },
  );

  testWidgets(
    'who picks the network anew loses it first: a failed screen waits all the '
    'same',
    variant: texturePlatform,
    (tester) async {
      await open(tester, sources: [_two.first]);
      engine.fail(FailureKind.source);
      await settle(tester);
      await wait(tester, 20);
      expect(button(l10n.wifiSignInOpen), findsOneWidget);
      await sendConnectivity(tester, const ['none']);
      await settle(tester);
      expect(button(l10n.wifiSignInOpen), findsNothing);
      await sendConnectivity(tester, const ['wifi']);
      await settle(tester);
      expect(button(l10n.wifiSignInOpen), findsOneWidget);

      await sendConnectivity(tester, const ['none']);
      await settle(tester);
      wifi.wanted = false;
      engine.calls.clear();
      await sendConnectivity(tester, const ['wifi']);
      await wait(tester, 2);
      expect(since(), [startsWith(_a)]);
    },
  );

  testWidgets(
    'nobody is asked for a film that this device can not play, or that is on it',
    variant: texturePlatform,
    (tester) async {
      found = await answeringCheck(_two.first);
      await open(tester, sources: [_two.first]);
      engine.fail(FailureKind.decoder);
      await settle(tester);
      await wait(tester, 10);
      expect(button(l10n.playerStartupTryAgain), findsOneWidget);
      final asked = wifi.asks;

      await tester.pumpWidget(const SizedBox());
      engine = FakePlayerEngine();
      await open(
        tester,
        sources: const [StreamResult(url: '/films/a.mp4', source: 'Saved')],
      );
      engine.fail(FailureKind.source);
      await settle(tester);
      await wait(tester, 20);
      expect(button(l10n.playerStartupTryAgain), findsOneWidget);
      expect(wifi.asks, asked);
      expect(asked, 0);
    },
  );

  group('A system that takes something else for such a Wi-Fi', () {
    const healthy = CheckResult(
      kind: CheckClass.answers,
      outcome: ProbeOutcome.healthy,
      status: 206,
    );
    const gone = CheckResult(
      kind: CheckClass.gone,
      outcome: ProbeOutcome.unhealthy,
      status: 404,
    );
    const picture = 'https://pictures.test/film.jpg';
    List<StreamResult> on(List<String> hosts, {String scheme = 'https'}) => [
      for (final host in hosts)
        StreamResult(url: '$scheme://$host/film.mp4', source: host),
    ];

    testWidgets(
      'does not hold a film whose first source is dead: the second one plays',
      variant: texturePlatform,
      (tester) async {
        found = noAnswer;
        answers['b.test'] = healthy;
        await open(tester);
        engine
          ..calls.clear()
          ..fail(FailureKind.network);
        await settle(tester);
        await wait(tester, 2);
        expect(since(), [startsWith('open:https://b.test/')]);
        await firstFrame(tester, engine);
        expect(find.text(l10n.wifiSignInTitle), findsNothing);
      },
    );

    testWidgets(
      'nor one that is dead in mid-film, by the usual rules',
      variant: texturePlatform,
      (tester) async {
        found = noAnswer;
        answers['b.test'] = healthy;
        await open(tester);
        await breakOff(tester);
        for (var s = 0; s < 45 && since().isEmpty; s++) {
          await wait(tester, 1);
          expect(chip, findsNothing);
        }
        expect(since(), ['open:https://b.test/film.mp4@120000']);
      },
    );

    testWidgets(
      'nor one that something in between answers for with a page',
      variant: texturePlatform,
      (tester) async {
        // Whatever a server says over a sealed line, that is its own.
        answers['b.test'] = gone;
        answers['c.test'] = gone;
        await open(
          tester,
          sources: [
            ...on(const ['a.test'], scheme: 'http'),
            ...on(const ['b.test', 'c.test']),
          ],
        );
        await breakOff(tester, kind: FailureKind.source);
        await wait(tester, 3);
        expect(chip, findsNothing);
        expect(since(), ['open:https://b.test/film.mp4@120000']);
      },
    );

    testWidgets(
      'is found out later too: at each look the next two are asked, each once',
      variant: texturePlatform,
      (tester) async {
        found = noAnswer;
        answers['e.test'] = healthy;
        await open(
          tester,
          sources: on(const ['a.test', 'b.test', 'c.test', 'd.test', 'e.test']),
        );
        await breakOff(tester);
        await wait(tester, 3);
        expect(chip, findsOneWidget);
        expect(checked, containsAll(['b.test', 'c.test']));
        expect(checked, isNot(contains('d.test')));
        await wait(tester, 10);
        expect(checked, containsAll(['d.test', 'e.test']));
        expect(chip, findsNothing);
        expect(find.text(l10n.playerReconnecting), findsOneWidget);
        // Three servers in a row are down, and the film goes on at the next.
        for (var s = 0; s < 60 && since().isEmpty; s++) {
          await wait(tester, 1);
          expect(find.text(l10n.wifiSignInTitle), findsNothing);
        }
        expect(since(), ['open:https://e.test/film.mp4@120000']);
        await firstFrame(tester, engine);
        expect(find.text(l10n.wifiSignInTitle), findsNothing);
        expect(chip, findsNothing);
      },
    );

    testWidgets(
      'a server that takes its time to answer ends the wait',
      variant: texturePlatform,
      (tester) async {
        final late = Completer<CheckResult>();
        await pumpPlayerOn(
          tester,
          engine,
          isTv: true,
          preloadedStreams: _two,
          overrides: [
            signInProbeProvider.overrideWithValue(wifi),
            sourceCheckProvider.overrideWithValue(
              (link) =>
                  link == _two.last ? late.future : Future.value(noAnswer),
            ),
          ],
        );
        await breakOff(tester);
        await wait(tester, 5);
        expect(chip, findsOneWidget);
        late.complete(healthy);
        await settle(tester);
        expect(chip, findsNothing);
        await wait(tester, 40);
        expect(since(), ['open:https://b.test/film.mp4@120000']);
      },
    );

    testWidgets(
      'with one source it is the server of its picture that tells',
      variant: texturePlatform,
      (tester) async {
        found = noAnswer;
        answers['pictures.test'] = gone;
        await open(tester, sources: on(const ['a.test']), picture: picture);
        engine.fail(FailureKind.source);
        await settle(tester);
        await wait(tester, 20);
        expect(button(l10n.playerStartupTryAgain), findsOneWidget);
        expect(button(l10n.wifiSignInOpen), findsNothing);
        expect(checked.where((host) => host == 'pictures.test'), hasLength(1));

        // On another network its word is worth something again.
        await sendConnectivity(tester, const ['none']);
        await settle(tester);
        await sendConnectivity(tester, const ['wifi']);
        answers.clear();
        await tester.tap(button(l10n.playerStartupTryAgain));
        await settle(tester);
        engine.fail(FailureKind.source);
        await settle(tester);
        await wait(tester, 20);
        expect(button(l10n.wifiSignInOpen), findsOneWidget);
      },
    );

    testWidgets(
      'and where it is right, nobody else answers, and each is asked once',
      variant: texturePlatform,
      (tester) async {
        found = noAnswer;
        await open(
          tester,
          sources: on(const ['a.test', 'b.test', 'c.test', 'd.test']),
          picture: picture,
        );
        await breakOff(tester);
        await wait(tester, 3);
        expect(chip, findsOneWidget);
        checked.clear();
        await wait(tester, 90);
        expect(since(), isEmpty);
        expect(chip, findsOneWidget);
        expect(checked.where((host) => host != 'a.test'), [
          'd.test',
          'pictures.test',
        ]);
      },
    );
  });
}
