/// Where people who watch a film together have their places in the player: a
/// button in the bars, a panel beside the film or over it, what they say over the
/// picture, and whom it waits for.
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfButton;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/film_party.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/core/providers/device_info_provider.dart'
    show DeviceProfile;
import 'package:skystream/features/player/presentation/input/player_readout.dart'
    show SaidFit;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/party/party_room.dart'
    show PartyRoom;
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _wide = Size(1280, 720);
const _phone = Size(844, 390);

class _Party extends ChangeNotifier implements FilmParty {
  bool canBe = true;
  RunningFilm? film;

  @override
  bool isOn = false;
  String? said;
  String? waitsFor;

  void turns({bool? isOn, String? said, String? waitsFor}) {
    this.isOn = isOn ?? this.isOn;
    this.said = said;
    this.waitsFor = waitsFor;
    notifyListeners();
  }

  @override
  bool isFor(FilmNow film) => canBe && !film.isLive;

  @override
  Widget panel(
    BuildContext context,
    RunningFilm film, {
    required VoidCallback close,
  }) {
    this.film = film;
    return Material(
      child: Column(
        children: [
          const TextField(),
          NfButton(label: 'Shut', stopId: 'shut', onPressed: close),
        ],
      ),
    );
  }

  @override
  Widget? messages(BuildContext context, RunningFilm film) =>
      said == null ? null : Text(said!);

  @override
  Widget? sign(BuildContext context, RunningFilm film) =>
      waitsFor == null ? null : Text(waitsFor!);
}

void main() {
  late FakePlayerEngine engine;
  late _Party party;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    party = _Party();
  });
  tearDown(removeEngineMocks);

  Future<void> play(
    WidgetTester tester, {
    Size window = _wide,
    DeviceProfile profile = const DeviceProfile(isDesktopOS: true),
    bool isTv = false,
    bool hasParty = true,
  }) async {
    addTearDown(party.dispose);
    await pumpPlayerOn(
      tester,
      engine,
      isTv: isTv,
      profile: isTv ? null : profile,
      window: window,
      overrides: [if (hasParty) filmPartyProvider.overrideWithValue(party)],
    );
    await firstFrame(tester, engine);
    await revealPlayerControls(tester);
    engine.calls.clear();
  }

  final panel = find.byKey(PlayerKeys.party);
  final video = find.byKey(PlayerKeys.video);

  Future<void> press(WidgetTester tester) async {
    filmControls(tester).press(PlayerStop.people);
    await settle(tester);
  }

  testWidgets('Without one there is no button and nothing in the tree', (
    tester,
  ) async {
    await play(tester, hasParty: false);
    expect(barButton(tester, PlayerStop.people), isNull);
    expect(panel, findsNothing);
    expect(find.byKey(PlayerKeys.partyMessages), findsNothing);
  });

  testWidgets('The button is lit while a party runs, and gone where there can '
      'be none', (tester) async {
    await play(tester);
    expect(playerButton(PlayerStop.people), findsOneWidget);
    expect(barButton(tester, PlayerStop.people)!.on, isFalse);
    party.turns(isOn: true);
    await tester.pump();
    expect(barButton(tester, PlayerStop.people)!.on, isTrue);
    party
      ..canBe = false
      ..turns();
    await tester.pump();
    expect(barButton(tester, PlayerStop.people), isNull);
  });

  group('In a wide window', () {
    testWidgets('they stand beside the film, which goes on as it was', (
      tester,
    ) async {
      await play(tester);
      final surface = tester.element(video);
      await tester.tap(playerButton(PlayerStop.people));
      await settle(tester);
      expect(
        tester.getRect(panel),
        Rect.fromLTWH(
          _wide.width - PartyRoom.width,
          0,
          PartyRoom.width,
          _wide.height,
        ),
      );
      expect(
        tester.getRect(video),
        Offset.zero & Size(_wide.width - PartyRoom.width, _wide.height),
      );
      expect(tester.element(video), same(surface), reason: 'one engine view');
      expect(party.film?.now.value.length, filmLength);

      // The bars are those of the narrower film, and stay.
      await revealPlayerControls(tester);
      expect(
        tester.getRect(find.byKey(PlayerKeys.seekBar)).right,
        lessThan(_wide.width - PartyRoom.width),
      );
      await tester.tap(playerButton(PlayerStop.people));
      await settle(tester);
      expect(panel, findsNothing);
      expect(tester.getRect(video), Offset.zero & _wide);
      expect(told(engine), isNot(contains('pause')));
    });

    testWidgets('what is written there is no key of the film', (tester) async {
      await play(tester);
      await press(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(tester);
      expect(told(engine), contains('pause'), reason: 'It is still the film');
      engine.calls.clear();

      await tester.tap(find.byType(TextField));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await settle(tester);
      expect(told(engine), isEmpty);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode,
        isA<FocusNode>().having((node) => node.hasFocus, 'has it', isTrue),
      );

      await tester.tapAt(const Offset(300, 300));
      await settle(tester);
      engine.calls.clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pump(const Duration(seconds: 1));
      expect(told(engine), contains(startsWith('seek:')));
    });

    testWidgets('a keyboard on the screen lifts what is written, and not the '
        'film', (tester) async {
      await play(tester);
      await press(tester);
      final field = find.byType(TextField);
      final shut = tester.getRect(find.byKey(PlayerKeys.party));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await settle(tester);
      expect(
        tester.getRect(video),
        Offset.zero & Size(_wide.width - PartyRoom.width, _wide.height),
      );
      expect(tester.getRect(find.byKey(PlayerKeys.party)), shut);
      expect(
        tester.getSize(
          find.ancestor(of: field, matching: find.byType(Material)).first,
        ),
        Size(PartyRoom.width, _wide.height - 300),
      );
    });

    testWidgets('Escape there and Back at the film close them, and no more', (
      tester,
    ) async {
      await play(tester);
      await press(tester);
      await tester.tap(find.byType(TextField));
      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(panel, findsNothing);
      expect(find.byKey(PlayerKeys.screen), findsOneWidget);

      await press(tester);
      expect(panel, findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(panel, findsNothing);
      expect(find.byKey(PlayerKeys.screen), findsOneWidget);

      await press(tester);
      await tester.tap(find.text('Shut'));
      await settle(tester);
      expect(panel, findsNothing);
    });

    testWidgets('the options panel lies over them, and the lines keep the room '
        'that is left', (tester) async {
      await play(tester);
      await press(tester);
      await revealPlayerControls(tester);
      filmControls(tester).press(PlayerStop.options);
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsOneWidget);
      expect(panel, findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byKey(PlayerKeys.panel), findsNothing);
      expect(panel, findsOneWidget);
    });

    testWidgets('pulled narrow it is the film\'s alone again', (tester) async {
      await play(tester);
      await press(tester);
      tester.view.physicalSize = const Size(800, 600);
      await settle(tester);
      expect(panel, findsNothing);
      expect(tester.getRect(video), Offset.zero & const Size(800, 600));
      tester.view.physicalSize = _wide;
      await settle(tester);
      expect(panel, findsNothing);
    });

    testWidgets('they stay while another source is opened', (tester) async {
      await play(tester);
      await press(tester);
      engine.fail(FailureKind.decoder);
      await settle(tester);
      expect(panel, findsOneWidget);
    });
  });

  testWidgets('On a phone they come over the film, and Back closes them', (
    tester,
  ) async {
    await play(tester, window: _phone, profile: const DeviceProfile());
    await press(tester);
    expect(panel, findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.getRect(video), Offset.zero & _phone);
    expect(playerButton(PlayerStop.people), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(PlayerKeys.screen), findsOneWidget);

    await press(tester);
    await tester.tap(find.text('Shut'));
    await settle(tester);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('On a TV the remote is in the panel at once', (tester) async {
    await play(tester, window: tvSize, isTv: true);
    filmControls(tester).press(PlayerStop.people);
    await settle(tester);
    expect(focusedWithin(PlayerKeys.party), isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(panel, findsNothing);
    expect(find.byKey(PlayerKeys.screen), findsOneWidget);
  });

  group('Over the picture', () {
    final messages = find.byKey(PlayerKeys.partyMessages);

    testWidgets('what they say stands above the bars, and lower without them', (
      tester,
    ) async {
      await play(tester);
      party.turns(isOn: true, said: 'That dragon is huge');
      await tester.pump();
      final said = find.text('That dragon is huge');
      final high = tester.getRect(said);
      // As far over the seek bar's line as the skip button stands.
      const metrics = PlayerMetrics(device: DeviceClass.desktop, window: _wide);
      expect(high.bottom, metrics.seekTrack.center.dy - metrics.askGap);
      expect(high.right, greaterThan(_wide.width - 80));

      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(chromeShown(tester), isFalse);
      expect(tester.getRect(said).bottom, greaterThan(high.bottom));

      // A press goes to the film.
      await tester.tapAt(tester.getCenter(said));
      await settle(tester);
      expect(chromeShown(tester), isTrue);

      await press(tester);
      expect(messages, findsNothing, reason: 'The panel says it');
    });

    testWidgets('whom it waits for stands at the top in the middle', (
      tester,
    ) async {
      await play(tester);
      party.turns(isOn: true, waitsFor: 'Waiting for Ravi');
      await tester.pump();
      final sign = tester.getRect(find.text('Waiting for Ravi'));
      expect(sign.center.dx, moreOrLessEquals(_wide.width / 2, epsilon: 1));
      expect(sign.top, lessThan(_wide.height / 3));
      // It gives way to what the player says itself there.
      filmControls(tester).readout.say(const SaidFit(VideoFit.crop));
      await tester.pump();
      expect(
        tester.getRect(find.text('Waiting for Ravi')).top,
        greaterThan(sign.bottom),
      );
    });

    testWidgets('nothing of a party that has ended', (tester) async {
      await play(tester);
      party.turns(isOn: true, said: 'Bye');
      await tester.pump();
      expect(messages, findsOneWidget);
      party.turns(isOn: false, said: 'Bye');
      await tester.pump();
      expect(messages, findsNothing);
    });
  });
}
