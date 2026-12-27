import 'dart:async' show unawaited;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart'
    show BarButton;
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// The player's orientation follows the video, and only the video. Each rule
/// is pinned on the real screen.
///
/// It turns sideways as the player opens, before there is any picture, since
/// nearly all films are wider than they are high. The engine then gives the size
/// of the picture as it is shown, so a clip shot in portrait is taller than it
/// is wide, and turns the handset back.
///
/// A shape has to hold for [PlayerPlatformService.shapeSettleDelay] rather
/// than arrive twice, because an engine reports only what has changed.
///
/// A handset also gets a rotate button: a press turns the device the other
/// way for the rest of that video, and the next one turns it to its own shape
/// again (the owner's design, 2026-10-11).
///
/// The pin is a pair — landscapeLeft and landscapeRight, portraitUp and
/// portraitDown — so the viewer can still turn the handset end for end.
void main() => onEveryEngine(_cases);

void _cases() {
  late List<List<String>> pinned;

  setUp(() {
    installEngineMocks();
    pinned = <List<String>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            pinned.add(List<String>.from(call.arguments as List<Object?>));
          }
          return null;
        });
  });

  tearDown(() {
    removeEngineMocks();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  const landscape = <String>[
    'DeviceOrientation.landscapeLeft',
    'DeviceOrientation.landscapeRight',
  ];
  const portrait = <String>[
    'DeviceOrientation.portraitUp',
    'DeviceOrientation.portraitDown',
  ];

  /// A report with the picture's size as it is [shown], or with none.
  Map<String, Object?> event({
    required int position,
    Size? shown,
    String state = 'playing',
  }) => <String, Object?>{
    ...snapshot(position: position, state: state),
    if (shown != null)
      'videoSize': <String, Object?>{
        'width': shown.width.round(),
        'height': shown.height.round(),
      },
  };

  /// A picture of this size plays.
  Map<String, Object?> upright(
    int width,
    int height, {
    required int position,
  }) => event(
    position: position,
    shown: Size(width.toDouble(), height.toDouble()),
  );

  /// Lets the shape hold for as long as the settle asks, without the engine
  /// saying anything more.
  Future<void> waitOutSettle(WidgetTester tester) => tester.pump(
    PlayerPlatformService.shapeSettleDelay + const Duration(milliseconds: 1),
  );

  /// The screen on a handset, which the orientation policy turns to fit the
  /// video and hands back to the system on the way out.
  Future<void> pumpPhone(WidgetTester tester) => pumpPlayer(
    tester,
    isTv: false,
    profile: const DeviceProfile(),
    panelPhysicalSize: const Size(1080, 1920),
    panelDevicePixelRatio: 3,
  );

  testWidgets('the handset turns sideways as the player opens, once', (
    tester,
  ) async {
    await pumpPhone(tester);
    expect(
      pinned,
      [landscape],
      reason: 'a film whose picture comes in an upright handset turns under it',
    );
    await settle(tester);

    await sendEvent(tester, upright(1920, 1080, position: 1500));
    await waitOutSettle(tester);
    expect(pinned, [landscape]);

    // The rest of the film, including a variant switch to a different
    // resolution of the same landscape picture. Same verdict, no more
    // messages, no more rotations.
    await sendEvent(tester, upright(1920, 1080, position: 3500));
    await sendEvent(tester, upright(1280, 720, position: 4500));
    await sendEvent(tester, upright(1280, 720, position: 5500));
    await waitOutSettle(tester);
    expect(pinned, [landscape]);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a portrait clip settles the device portrait', (tester) async {
    await pumpPhone(tester);
    await settle(tester);
    pinned.clear();

    await sendEvent(tester, upright(1080, 1920, position: 1500));
    expect(
      pinned,
      isEmpty,
      reason:
          'the shape the engine has only just reported is a candidate, not a '
          'verdict: an engine may revise it during startup',
    );
    await waitOutSettle(tester);

    expect(pinned, [portrait]);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a picture of a size nobody knows turns nothing', (tester) async {
    await pumpPhone(tester);
    await settle(tester);
    pinned.clear();

    await sendEvent(tester, event(position: 1500));
    await waitOutSettle(tester);
    await sendEvent(tester, event(position: 2500));
    await waitOutSettle(tester);

    expect(
      pinned,
      isEmpty,
      reason:
          'a coin flip behind a device rotation is worse than leaving the '
          'handset alone',
    );

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a shape revised during startup turns the handset once', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    pinned.clear();

    // A first reading, replaced a tick later by the one that sticks. Only the
    // shape that stuck may reach the OS: the viewer must not watch the device
    // swing landscape and back.
    await sendEvent(tester, upright(1920, 1080, position: 1500));
    await sendEvent(tester, upright(1080, 1920, position: 2500));
    await waitOutSettle(tester);

    expect(pinned, [portrait]);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a player paused on its first frame still settles', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    pinned.clear();

    // One report, and then silence: a paused engine has nothing further to say.
    await sendEvent(
      tester,
      event(position: 1500, state: 'paused', shown: const Size(1080, 1920)),
    );
    await waitOutSettle(tester);

    expect(pinned, [portrait]);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('leaving hands a turned handset back to the system', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    await sendEvent(tester, upright(1920, 1080, position: 1500));
    await waitOutSettle(tester);
    pinned.clear();

    await tester.pumpWidget(const SizedBox());

    expect(pinned, [<String>[]]);
  }, variant: texturePlatform);

  testWidgets('a player closed before the first frame hands the handset back', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    pinned.clear();

    // No size ever arrived - an unresolvable stream, or a viewer who changed
    // their mind while the spinner was up.
    await tester.pumpWidget(const SizedBox());

    expect(pinned, [<String>[]]);
  }, variant: texturePlatform);

  testWidgets('what stands over the player before the first picture is held as '
      'the viewer likes', (tester) async {
    await pumpPhone(tester);
    pinned.clear();

    // A site's check, or an extension's own screen.
    final navigator = Navigator.of(tester.element(find.byType(PlayerScreen)));
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => const Text('Are you a person?'),
        ),
      ),
    );
    await settle(tester);
    expect(find.text('Are you a person?'), findsOneWidget);
    expect(pinned, [<String>[]]);

    navigator.pop();
    await settle(tester);
    expect(pinned, [<String>[], landscape]);

    // Once a picture is there, its shape holds whatever comes over it.
    await sendEvent(tester, upright(1920, 1080, position: 1500));
    await waitOutSettle(tester);
    pinned.clear();
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => const Text('Are you a person?'),
        ),
      ),
    );
    await settle(tester);
    expect(pinned, isEmpty);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets("the viewer's own turn holds for sound without a picture too, "
      'whatever comes over the player', (tester) async {
    await pumpPhone(tester);
    await settle(tester);
    await sendEvent(tester, event(position: 1500));
    // It lies as the pin asked.
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pump();
    filmControls(tester).press(PlayerStop.rotate);
    await settle(tester);
    expect(pinned.last, portrait);
    pinned.clear();

    final navigator = Navigator.of(tester.element(find.byType(PlayerScreen)));
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => const Text('Are you a person?'),
        ),
      ),
    );
    await settle(tester);
    navigator.pop();
    await settle(tester);
    expect(pinned, isEmpty);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('closing during the settle rotates nothing after the fact', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    pinned.clear();

    // The shape arrived, the clock started, and the viewer left before it ran
    // out. A settle that outlived the screen would turn the device under
    // whatever they went back to.
    await sendEvent(tester, upright(1080, 1920, position: 1500));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(
      PlayerPlatformService.shapeSettleDelay + const Duration(milliseconds: 1),
    );

    expect(pinned, [<String>[]]);
  }, variant: texturePlatform);

  /// The rotate button, wherever the bars have room for it. Null when the player
  /// has none.
  BarButton? rotateButton(WidgetTester tester) =>
      barButton(tester, PlayerStop.rotate);
  void rotate(WidgetTester tester) =>
      filmControls(tester).press(PlayerStop.rotate);

  /// A landscape film settled on a handset held upright, and the handset
  /// turned the way the pin asked.
  Future<void> settledLandscape(WidgetTester tester) async {
    await sendEvent(tester, upright(1920, 1080, position: 1500));
    await waitOutSettle(tester);
    tester.view.physicalSize = const Size(1920, 1080);
    await tester.pump();
  }

  testWidgets('a press turns the handset the other way, at once', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    await settledLandscape(tester);
    pinned.clear();

    final button = rotateButton(tester);
    expect(button, isNotNull, reason: 'a handset gets the button');
    expect(
      button!.label,
      (await AppLocalizations.delegate.load(const Locale('en'))).rotate,
    );
    expect(button.on, isFalse, reason: 'the video still decides');

    rotate(tester);
    await tester.pump();

    expect(pinned, [portrait]);
    expect(
      rotateButton(tester)!.on,
      isTrue,
      reason: 'lit while the press holds against the video',
    );

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('the film does not turn it back for the rest of that video', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    await settledLandscape(tester);
    rotate(tester);
    await tester.pump();
    tester.view.physicalSize = const Size(1080, 1920);
    await tester.pump();
    pinned.clear();

    // The rest of the film, a variant switch to another resolution included.
    await sendEvent(tester, upright(1920, 1080, position: 2500));
    await sendEvent(tester, upright(1280, 720, position: 3500));
    await waitOutSettle(tester);

    expect(
      pinned,
      isEmpty,
      reason:
          'an automatic turn that undoes the button the viewer just pressed '
          'reads as a bug',
    );

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('the next episode leaves the handset as the viewer turned it', (
    tester,
  ) async {
    final first = Episode(
      name: 'One',
      url: 'https://example.com/e1.mp4',
      season: 1,
      episode: 1,
    );
    final second = Episode(
      name: 'Two',
      url: 'https://example.com/e2.mp4',
      season: 1,
      episode: 2,
    );
    late GatedDownloads downloads;
    await pumpPlayer(
      tester,
      item: MultimediaItem(
        title: 'Show',
        url: 'https://example.com/show',
        posterUrl: '',
        contentType: MultimediaContentType.series,
        episodes: [first, second],
        provider: 'Remote',
      ),
      episode: first,
      videoUrl: first.url,
      isTv: false,
      profile: const DeviceProfile(),
      panelPhysicalSize: const Size(1080, 1920),
      panelDevicePixelRatio: 3,
      overrides: [
        downloadServiceProvider.overrideWith(
          (ref) => downloads = GatedDownloads(ref),
        ),
      ],
    );
    await settledLandscape(tester);
    rotate(tester);
    await tester.pump();
    tester.view.physicalSize = const Size(1080, 1920);
    await tester.pump();
    pinned.clear();

    filmControls(tester).press(PlayerStop.next);
    await tester.pump();

    // The outgoing episode plays on through the disk lookup and the resolve,
    // and its ticks still carry its own shape.
    await sendEvent(tester, upright(1920, 1080, position: 3000));
    await waitOutSettle(tester);
    expect(pinned, isEmpty);

    downloads.gate.complete();
    await settle(tester);
    // What every native says once it has the next media: opening, with no
    // size yet, and then the next episode's own frames. Episode two is a
    // landscape picture, like episode one.
    await sendEvent(tester, event(position: 0, state: 'opening'));
    await sendEvent(tester, upright(1920, 1080, position: 1500));
    await waitOutSettle(tester);

    expect(pinned, isEmpty, reason: 'who lies down lies down for all of them');
    expect(rotateButton(tester)!.on, isTrue);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('leaving after a press hands the handset back to the system', (
    tester,
  ) async {
    await pumpPhone(tester);
    await settle(tester);
    await settledLandscape(tester);
    rotate(tester);
    await tester.pump();
    pinned.clear();

    await tester.pumpWidget(const SizedBox());

    expect(pinned, [<String>[]]);
  }, variant: texturePlatform);

  testWidgets('a tablet gets the button too', (tester) async {
    await pumpPlayer(
      tester,
      isTv: false,
      profile: const DeviceProfile(isTablet: true),
      panelPhysicalSize: const Size(1600, 2560),
      panelDevicePixelRatio: 2,
    );
    await settle(tester);
    await sendEvent(tester, upright(1920, 1080, position: 1500));

    expect(rotateButton(tester), isNotNull);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a tablet that ignores orientation requests gets no button', (
    tester,
  ) async {
    // An iPad on iPadOS 26.5 or 27, or an Android 16 tablet: the press would
    // do nothing.
    await pumpPlayer(
      tester,
      isTv: false,
      profile: const DeviceProfile(
        isTablet: true,
        obeysOrientationRequests: false,
      ),
      panelPhysicalSize: const Size(1600, 2560),
      panelDevicePixelRatio: 2,
    );
    await settle(tester);
    await sendEvent(tester, upright(1920, 1080, position: 1500));

    expect(rotateButton(tester), isNull);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);

  testWidgets('a television and a desktop get no rotate button', (
    tester,
  ) async {
    for (final profile in const [
      DeviceProfile(isTv: true),
      DeviceProfile(isDesktopOS: true),
    ]) {
      await pumpPlayer(tester, isTv: profile.isTv, profile: profile);
      await settle(tester);
      await sendEvent(tester, upright(1920, 1080, position: 1500));

      expect(
        rotateButton(tester),
        isNull,
        reason:
            'a television is landscape by construction, and a desktop is a '
            'window: neither has an orientation to turn',
      );
      expect(pinned, isEmpty);

      await tester.pumpWidget(const SizedBox());
    }
  }, variant: texturePlatform);

  testWidgets('the Player Controls switch hides it', (tester) async {
    await pumpPlayer(
      tester,
      isTv: false,
      profile: const DeviceProfile(),
      panelPhysicalSize: const Size(1080, 1920),
      panelDevicePixelRatio: 3,
      settings: const PlayerSettings(showRotate: false),
    );
    await settle(tester);
    await sendEvent(tester, upright(1920, 1080, position: 1500));

    expect(rotateButton(tester), isNull);

    await tester.pumpWidget(const SizedBox());
  }, variant: texturePlatform);
}
