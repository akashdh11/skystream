// The party's own widgets on a test's screen, to hold what mpv is to draw of the
// same party against.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/playback/running_film.dart' show FilmNow;
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass, PlayerMetrics;

import '../../../../party/support/party_stage.dart';
import '../../../support/osd_scene_painter.dart' show isSeen, partsOf;

export '../../../../party/support/party_stage.dart' show Friend, settle;

/// A screen of [size], in a language and with letters of a size.
typedef AlikeCase = ({String name, Size size, Locale locale, double letters});

const List<AlikeCase> alikeCases = [
  (name: 'wide', size: Size(1440, 810), locale: Locale('en'), letters: 1),
  (name: 'small', size: Size(720, 480), locale: Locale('en'), letters: 1),
  (name: 'arabic', size: Size(1280, 720), locale: Locale('ar'), letters: 1),
  (name: 'large', size: Size(1280, 720), locale: Locale('en'), letters: 2),
  (
    name: 'arabic large',
    size: Size(960, 540),
    locale: Locale('ar'),
    letters: 2,
  ),
];

/// A party of the app's, over stand-ins for its server and its film, with [child]
/// on the screen.
class AlikeStage {
  AlikeStage({String? name = 'Mira'}) : stage = PartyStage(name: name);

  final PartyStage stage;

  Future<void> show(WidgetTester tester, AlikeCase its, Widget child) async {
    stage.plays(
      FilmNow(
        item: MultimediaItem(title: 'Glass Harbor', url: 'here', posterUrl: ''),
      ),
    );
    await pumpParty(
      tester,
      stage,
      Builder(key: _child, builder: (_) => child),
      preset: FormFactorPreset.desktop,
      textScale: its.letters,
      locale: its.locale,
    );
    tester.view
      ..physicalSize = its.size
      ..devicePixelRatio = 1;
    await settle(tester);
  }

  static const _child = Key('child');

  WindowParty partyOf(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byKey(_child)),
    listen: false,
  ).read(windowPartyProvider)!;

  OsdLook lookOf(WidgetTester tester) {
    final context = tester.element(find.byKey(_child));
    return OsdLook(
      PlayerMetrics(
        device: DeviceClass.desktop,
        window: MediaQuery.sizeOf(context),
        textScaler: MediaQuery.textScalerOf(context),
      ),
      scale: 1,
      measure: OsdTextMeasurer.loaded!,
      direction: Directionality.of(context),
    );
  }

  /// Everybody goes, so that no timer is left.
  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    stage.end();
    await settle(tester, 100);
  }
}

/// Each widget of [shown] that can be seen has a box in [scenes] in the same place,
/// on which it stands, and no two have the same.
void expectBoxesAs(
  WidgetTester tester,
  Finder shown,
  Iterable<OsdScene> scenes, {
  double by = 1.5,
}) {
  final boxes = [
    for (final (part, offset) in scenes.expand(partsOf))
      if (part case OsdBox(:final rect, :final fill) when fill != null)
        rect.shift(offset),
  ];
  final elements = shown.evaluate().toList();
  expect(elements, isNotEmpty, reason: '$shown');
  for (final (i, element) in elements.indexed) {
    final box = element.renderObject! as RenderBox;
    if (!isSeen(element, box)) continue;
    final place = box.localToGlobal(Offset.zero) & box.size;
    double off(Rect drawn) => [
      drawn.left - place.left,
      drawn.top - place.top,
      drawn.right - place.right,
      drawn.bottom - place.bottom,
    ].map((side) => side.abs()).reduce((a, b) => a > b ? a : b);
    boxes.sort((a, b) => off(a).compareTo(off(b)));
    expect(
      boxes.isEmpty ? double.infinity : off(boxes.first),
      lessThanOrEqualTo(by),
      reason:
          '${element.widget.runtimeType} $i is at $place, and drawn at '
          '${boxes.firstOrNull}',
    );
    boxes.removeAt(0);
  }
}
