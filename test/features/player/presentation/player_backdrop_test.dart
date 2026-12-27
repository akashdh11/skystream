// What stands between a title's page and the film's first picture: the title's
// own, which goes on from the place that the page before has it in.
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager, FileResponse;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show ArtworkKind, NfArtwork, NfArtworkScope, PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show LaunchPicture;
import 'package:skystream/features/player/presentation/screen/kept_insets.dart';
import 'package:skystream/features/player/presentation/screen/player_backdrop.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show DeviceClass;

import '../../../support/silent_cache_manager.dart';

const _window = Size(1000, 600);
const _wide = 'https://art.example/wide.jpg';
const _before = LaunchPicture(
  url: 'https://art.example/page.jpg',
  headers: {'Referer': 'https://art.example/'},
  left: 100,
  top: -40,
  width: 800,
  height: 400,
);
const _poster = LaunchPicture(
  url: 'https://art.example/poster.jpg',
  isPoster: true,
  left: 600,
  top: 100,
  width: 200,
  height: 300,
);

/// A cache that has no picture at all.
class _NoPictures extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(Exception('no picture'));
}

final _navigator = GlobalKey<NavigatorState>();

/// An app with a page, and [backdrop] on another one that fades in over it for
/// 200 ms. Nothing of that has gone by yet.
Future<void> _push(
  WidgetTester tester,
  Widget backdrop, {
  BaseCacheManager? pictures,
  bool lessMotion = false,
  Size window = _window,
}) async {
  tester.view
    ..physicalSize = window
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (lessMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }
  await tester.pumpWidget(
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: pictures ?? SilentCacheManager(),
      child: MaterialApp(
        navigatorKey: _navigator,
        home: const SizedBox.expand(),
      ),
    ),
  );
  _navigator.currentState!.push(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => backdrop,
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
  // Flutter lays out the first frame of a page without showing it.
  await tester.pump();
  await tester.pump();
}

Widget _backdrop({
  DeviceClass device = DeviceClass.desktop,
  LaunchPicture? picture = _before,
  String? url = _wide,
}) => PlayerBackdrop(device: device, picture: picture, url: url, shown: true);

Rect _of(LaunchPicture picture) =>
    Rect.fromLTWH(picture.left, picture.top, picture.width, picture.height);

void main() {
  final art = find.byType(NfArtwork);
  final whole = Offset.zero & _window;

  group("the page's picture", () {
    testWidgets('grows from its place there to the whole window, and goes back '
        'the same way', (tester) async {
      for (final picture in [_before, _poster]) {
        await _push(tester, _backdrop(picture: picture));
        expect(tester.getRect(art), _of(picture));
        await tester.pump(const Duration(milliseconds: 80));
        final onItsWay = tester.getRect(art);
        expect(onItsWay.width, greaterThan(picture.width));
        expect(onItsWay.width, lessThan(_window.width));
        await tester.pumpAndSettle();
        expect(tester.getRect(art), whole);

        _navigator.currentState!.pop();
        await tester.pump();
        expect(tester.getRect(art), whole);
        await tester.pump(const Duration(milliseconds: 199));
        expect(
          tester.getRect(art).width,
          moreOrLessEquals(picture.width, epsilon: 20),
        );
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('is the one that page has: its address, its headers, the size '
        'it is decoded for and the part of it one sees', (tester) async {
      for (final (picture, kind, alignment) in [
        (_before, ArtworkKind.backdrop, Alignment.center),
        (_poster, ArtworkKind.poster, Alignment.topCenter),
      ]) {
        await _push(tester, _backdrop(picture: picture));
        await tester.pumpAndSettle();
        final drawn = tester.widget<NfArtwork>(art);
        expect(drawn.url, picture.url);
        expect(drawn.headers, picture.headers);
        expect(drawn.kind, kind);
        expect(drawn.alignment, alignment);
        expect(drawn.fit, BoxFit.cover);
        expect(drawn.decodeFor, _of(picture).size);
        expect(drawn.decodeScale, 1);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('has the whole window at once on a TV, with less motion, and '
        'in a window that has another size by now', (tester) async {
      await _push(tester, _backdrop(device: DeviceClass.tv));
      expect(tester.getRect(art), whole);
      await tester.pumpWidget(const SizedBox());

      await _push(tester, _backdrop(), lessMotion: true);
      expect(tester.getRect(art), whole);
      await tester.pumpWidget(const SizedBox());
      tester.platformDispatcher.clearAllTestValues();

      await _push(tester, _backdrop());
      tester.view.physicalSize = const Size(600, 1000);
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.getRect(art), Offset.zero & const Size(600, 1000));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('on an upright phone it lies above the sources and ends in black '
      'there', (tester) async {
    const phone = Size(390, 844);
    for (final (picture, url) in [(_poster, null), (null, _wide)]) {
      await _push(
        tester,
        _backdrop(device: DeviceClass.phone, picture: picture, url: url),
        window: phone,
      );
      await tester.pumpAndSettle();
      final place = tester.getRect(art);
      // As far as behind the round corners of the list, which has three fifths.
      expect(place.topLeft, Offset.zero);
      expect(place.width, phone.width);
      expect(place.bottom, moreOrLessEquals(844 * .4 + 20, epsilon: .01));
      final shade = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(PlayerBackdrop),
          matching: find.byType(DecoratedBox),
        ),
      );
      final gradient =
          (shade.decoration as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors.last, const Color(0xFF000000));
      expect(
        gradient.stops!.last * phone.height,
        moreOrLessEquals(place.bottom, epsilon: .01),
      );
      await tester.pumpWidget(const SizedBox());
    }
    // Held sideways the sources are beside it.
    await _push(
      tester,
      _backdrop(device: DeviceClass.phone),
      window: phone.flipped,
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(art), Offset.zero & phone.flipped);
  });

  testWidgets("without one the title's wide picture is there, and without that "
      'either it is black', (tester) async {
    await _push(tester, _backdrop(picture: null));
    expect(tester.widget<NfArtwork>(art).url, _wide);
    expect(tester.getRect(art), whole);
    await tester.pumpWidget(const SizedBox());

    // One after the other they turn out not to load.
    await _push(tester, _backdrop(), pictures: _NoPictures());
    final asked = <String?>{};
    for (var i = 0; i < 12; i++) {
      asked.addAll([
        for (final art in tester.widgetList<NfArtwork>(art)) art.url,
      ]);
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(asked, [_before.url, _wide]);
    expect(art, findsNothing);
    final ground = find.descendant(
      of: find.byType(PlayerBackdrop),
      matching: find.byType(ColoredBox),
    );
    expect(tester.widget<ColoredBox>(ground).color, const Color(0xFF000000));
  });

  group("as the film's first picture comes", () {
    Future<void> film(
      WidgetTester tester, {
      required bool shown,
      DeviceClass device = DeviceClass.phone,
      bool weak = false,
      bool lessMotion = false,
    }) => tester.pumpWidget(
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: _window, disableAnimations: lessMotion),
            child: PlayerBackdrop(
              device: device,
              picture: _before,
              url: _wide,
              shown: shown,
              weak: weak,
            ),
          ),
        ),
      ),
    );

    testWidgets('it fades away over it, and is back at once when there is none '
        'any more', (tester) async {
      await film(tester, shown: true);
      await film(tester, shown: false);
      await tester.pump(const Duration(milliseconds: 100));
      final fade = find.ancestor(
        of: art,
        matching: find.byType(FadeTransition),
      );
      final seen = tester.widget<FadeTransition>(fade.first).opacity.value;
      expect(seen, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      expect(art, findsNothing, reason: 'it costs the film nothing');

      await film(tester, shown: true);
      expect(tester.widget<FadeTransition>(fade.first).opacity.value, 1);
    });

    testWidgets(
      'it goes at once on a TV, a weak computer and with less motion',
      (tester) async {
        for (final (name, go)
            in <(String, Future<void> Function({required bool shown}))>[
              (
                'TV',
                ({required shown}) =>
                    film(tester, shown: shown, device: DeviceClass.tv),
              ),
              (
                'weak computer',
                ({required shown}) => film(
                  tester,
                  shown: shown,
                  device: DeviceClass.desktop,
                  weak: true,
                ),
              ),
              (
                'less motion',
                ({required shown}) =>
                    film(tester, shown: shown, lessMotion: true),
              ),
            ]) {
          await go(shown: true);
          expect(art, findsOneWidget, reason: name);
          await go(shown: false);
          await tester.pump();
          expect(art, findsNothing, reason: name);
        }
      },
    );
  });

  testWidgets(
    "the upper edge and the sides stay taken as the system's bars go, "
    'until the window is another one',
    (tester) async {
      addTearDown(tester.view.reset);
      late EdgeInsets seen;
      late EdgeInsets padding;
      var states = 0;
      Future<void> window(
        Size size, {
        required double top,
        double left = 0,
        Object? player,
      }) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size
          ..viewPadding = FakeViewPadding(top: top, left: left)
          ..padding = FakeViewPadding(top: top, left: left);
        await tester.pumpWidget(
          KeptInsets(
            key: ValueKey(player),
            child: Builder(
              builder: (context) {
                seen = MediaQuery.viewPaddingOf(context);
                padding = MediaQuery.paddingOf(context);
                return _Counted(() => states++);
              },
            ),
          ),
        );
      }

      const tablet = Size(1200, 800);
      await window(tablet, top: 24);
      expect(seen.top, 24);
      await window(tablet, top: 0, left: 12);
      expect(
        (seen, padding),
        (
          const EdgeInsets.only(top: 24, left: 12),
          const EdgeInsets.only(top: 24, left: 12),
        ),
      );
      // Something larger is there than before.
      await window(tablet, top: 40);
      expect(seen.top, 40);
      await window(const Size(800, 1200), top: 0);
      expect(seen.top, 0);
      expect(states, 1, reason: "the film's surface never begins anew");

      // A phone on its side, with the system's buttons at one end.
      const phone = Size(800, 360);
      await window(phone, top: 0, left: 48, player: 2);
      await window(phone, top: 0, player: 2);
      expect(seen, const EdgeInsets.only(left: 48));
      expect(padding, seen);
    },
  );
}

/// Tells when it begins.
class _Counted extends StatefulWidget {
  const _Counted(this.begins);

  final VoidCallback begins;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.begins();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
