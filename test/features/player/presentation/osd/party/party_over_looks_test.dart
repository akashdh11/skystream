// What people who watch together have over the film stands on mpv's screen as the
// party's own widgets do: the messages and the sign, each with its face.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:skystream/common/playback/film_party.dart'
    show filmPartyProvider;
import 'package:skystream/common/playback/running_film.dart' show RunningFilm;
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/party/presentation/party_face.dart';
import 'package:skystream/features/party/presentation/party_over.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/party/party_over_scene.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';

import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/osd_scene_painter.dart';
import '../panel/osd_panel_picture.dart';
import 'party_alike.dart';
import 'stand_in_party.dart';

/// Both where the player's own window puts them (`party_over_film.dart`).
class _Over extends ConsumerWidget {
  const _Over(this.film, {required this.bars, required this.room});

  final RunningFilm film;
  final bool bars;
  final Rect Function() room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final party = ref.watch(filmPartyProvider)!;
    final metrics = PlayerMetrics(
      device: DeviceClass.desktop,
      window: MediaQuery.sizeOf(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    return ListenableBuilder(
      listenable: party,
      builder: (context, _) => Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fromRect(
            rect: room(),
            child: Align(
              alignment: AlignmentDirectional.bottomEnd,
              child: party.messages(context, film),
            ),
          ),
          Positioned(
            top: metrics.pillTop(titleUp: bars),
            left: metrics.side,
            right: metrics.side,
            child: Center(heightFactor: 1, child: party.sign(context, film)),
          ),
        ],
      ),
    );
  }
}

final _shown = find.byWidgetPredicate(
  (widget) => widget is PartyMessages || widget is PartySignPill,
);

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  for (final its in alikeCases) {
    for (final bars in [false, true]) {
      testWidgets('${its.name}${bars ? ', bars' : ''}', (tester) async {
        final there = AlikeStage();
        final size = its.size;
        await there.show(
          tester,
          its,
          Builder(
            builder: (context) => _Over(
              there.stage.running!,
              bars: bars,
              room: () => partyMessagesRoom(
                OsdLook(
                  PlayerMetrics(
                    device: DeviceClass.desktop,
                    window: size,
                    textScaler: MediaQuery.textScalerOf(context),
                  ),
                  scale: 1,
                  measure: OsdTextMeasurer.loaded!,
                  direction: Directionality.of(context),
                ),
                bars: bars,
              ),
            ),
          ),
        );
        final party = there.partyOf(tester)
          ..begin(there.stage.running!, name: 'Mira');
        await settle(tester);
        final ravi = there.stage.friend('Ravi');
        await settle(tester);
        // The film waits for whoever says so.
        ravi.line.ready();
        await settle(tester);
        ravi.line.wait();
        await settle(tester);
        ravi.line.write('Hello');
        if (its.size.height > 700) {
          ravi.line
            ..write('This is where it gets good, so nobody says a word now')
            ..tellOfPause();
        }
        await settle(tester);

        final look = there.lookOf(tester);
        final glimpse = party.glimpse(look.mirrored ? _arabic : _english);
        expect(glimpse.sign, isNotNull, reason: 'the film waits for Ravi');
        expect(glimpse.chats, isNotEmpty);
        final scene = partyOverScene(
          look,
          glimpse,
          bars: bars,
          titleUp: bars,
          isTaken: false,
        );
        await savePictures(tester, 'over ${its.name}${bars ? ' bars' : ''}', [
          scene,
        ], of: Offset.zero & size);
        final by = 2.5 * its.letters;
        expectDrawnAs(tester, _shown, [scene], look.measure, by: by);
        expectBoxesAs(
          tester,
          find.descendant(of: _shown, matching: find.byType(DecoratedBox)),
          [scene],
          by: by,
        );
        expectBoxesAs(tester, find.byType(PartyFace), [scene], by: by);
        await there.end(tester);
      });
    }
  }

  group('where it stands', () {
    OsdLook lookFor(
      Size window, {
      TextDirection direction = TextDirection.ltr,
      DeviceClass device = DeviceClass.desktop,
    }) => OsdLook(
      PlayerMetrics(device: device, window: window),
      scale: 1,
      measure: OsdTextMeasurer.loaded!,
      direction: direction,
    );
    const window = Size(1440, 810);

    test('at the end side, over the bars and over the chip that skips', () {
      final look = lookFor(window);
      final metrics = look.metrics;
      final low = partyMessagesRoom(look, bars: false);
      expect(low.right, 1440 - metrics.side);
      expect(low.width, 360);
      expect(low.bottom, 810 - metrics.askBottom(bars: false));
      expect(low.top, metrics.titleBand.bottom + metrics.discGap);
      final up = partyMessagesRoom(look, bars: true);
      expect(
        metrics.seekTrack.center.dy - up.bottom,
        closeTo(metrics.askGap, 0.001),
      );
      final chip = Rect.fromLTWH(1200, up.bottom - 40, 190, 40);
      expect(
        partyMessagesRoom(look, bars: true, chip: chip).bottom,
        chip.top - metrics.discGap,
      );
      const high = Rect.fromLTWH(1200, 200, 190, 40);
      expect(partyMessagesRoom(look, bars: true, chip: high).top, 248);
    });

    test('at the left where the page goes from right to left', () {
      final look = lookFor(window, direction: TextDirection.rtl);
      final room = partyMessagesRoom(look, bars: false);
      expect(room.left, look.metrics.side);
      expect(room.width, 360);
    });

    test('and no wider than a narrow window', () {
      final look = lookFor(const Size(380, 600));
      final room = partyMessagesRoom(look, bars: false);
      expect(room.width, 380 - 2 * look.metrics.side);
    });

    test('the sign makes room for what the player says there', () {
      final look = lookFor(window);
      Rect signIn({required bool isTaken}) => partsOf(
        partyOverScene(
          look,
          const PartyGlimpse(sign: 'Waiting for Ravi', signFace: raviLook),
          bars: false,
          titleUp: false,
          isTaken: isTaken,
        ),
      ).map((it) => it.$1).whereType<OsdBox>().first.rect;
      expect(signIn(isTaken: false).center.dx, 720);
      expect(
        signIn(isTaken: true).top - signIn(isTaken: false).top,
        look.metrics.pillHeight + look.metrics.discGap,
      );
    });

    test('of messages without room for them all, the newest stay', () {
      final look = lookFor(const Size(700, 260));
      final scene = partyOverScene(
        look,
        PartyGlimpse(
          chats: [for (var i = 1; i < 4; i++) said(i, 'Message $i ' * 12)],
        ),
        bars: true,
        titleUp: true,
        isTaken: false,
      );
      final room = partyMessagesRoom(look, bars: true);
      final texts = partsOf(scene).map((it) => it.$1).whereType<OsdText>();
      expect(texts.last.more.last.text, startsWith('Message 3'));
      final pills = partsOf(scene)
          .map((it) => it.$1)
          .whereType<OsdBox>()
          .where((box) => box.rect.width > 100);
      expect(pills, hasLength(lessThan(3)));
      if (pills.length > 1) {
        expect(pills.first.rect.top, greaterThanOrEqualTo(room.top));
      }
    });

    test('no part of it takes a press', () {
      final scene = partyOverScene(
        lookFor(window),
        PartyGlimpse(
          sign: 'Waiting for Ravi',
          signFace: raviLook,
          chats: [said(1, 'Hello')],
        ),
        bars: false,
        titleUp: false,
        isTaken: false,
      );
      expect(partsOf(scene), isNotEmpty);
      expect(partsOf(scene).where((it) => it.$1.id != null), isEmpty);
    });
  });
}

final _english = lookupAppLocalizations(const Locale('en'));
final _arabic = lookupAppLocalizations(const Locale('ar'));
