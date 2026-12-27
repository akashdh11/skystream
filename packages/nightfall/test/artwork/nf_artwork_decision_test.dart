// The decision of `NfArtwork`: what it asks the resolver and the cache manager
// for, when it asks again and when it does not, and what it does when the URL
// changes, fails or maps to a file that was shown already.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';
import '../support/kit_harness.dart';

void main() {
  group('the URL', () {
    testWidgets(
      'no URL and an empty one are alike: the title in caps, and no fetch',
      (tester) async {
        for (final url in [null, '']) {
          final cache = await scoped(
            tester,
            NfArtwork(
              url: url,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              fallbackTitle: 'Hollow Peak',
            ),
          );
          await settle(tester);
          expect(
            [
              cache.requests,
              find.byType(Image).evaluate().length,
              find.text('HOLLOW PEAK').evaluate().length,
            ],
            [isEmpty, 0, 1],
            reason: '$url',
          );
        }
      },
    );

    testWidgets('it needs no scope when it has nothing to fetch', (
      tester,
    ) async {
      await pumpKit(
        tester,
        const NfArtwork(
          url: null,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
      );
      expect(tester.takeException(), isNull);
      // And says what is missing when it has.
      await pumpKit(tester, posterArtwork);
      expect(
        (tester.takeException()! as FlutterError).message,
        contains('NfArtworkScope'),
      );
    });

    testWidgets(
      'the resolver\'s URL is the one fetched, with the headers the artwork was given',
      (tester) async {
        const resolved = 'https://img.example/p.png?w=336';
        recordDecodes();
        final r = TaggingArtworkResolver();
        final cache = await scoped(
          tester,
          const NfArtwork(
            url: u,
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
            headers: {'Referer': 'https://site.example/'},
          ),
          resolver: r,
          reuse: FakeArtworkCacheManager(
            files: {
              resolved: [await pngFile(tester, 780, 1170)],
            },
          ),
        );
        expect([for (final q in cache.requests) q.url], [resolved]);
        expect(cache.requests.single.headers, {
          'Referer': 'https://site.example/',
        });
        expect(r.widths, [336]);
        // What the audit has is the file that was decoded, which is the
        // resolver's answer and not the URL the artwork was given.
        await settle(tester);
        expect(ArtworkDecodeAudit.records.single.url, resolved);
      },
    );

    testWidgets(
      'another URL clears the old image and fades its own in; the next box change keeps it',
      (tester) async {
        const second = 'https://img.example/q.png';
        final url = ValueNotifier<String>(u);
        final width = ValueNotifier(112.0);
        final cache = await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([url, width]),
            builder: (c, _) => NfArtwork(
              url: url.value,
              kind: ArtworkKind.poster,
              width: width.value,
              height: 168,
            ),
          ),
        );
        // A square, so that it is not mistaken for the first.
        cache.files[second] = [await pngFile(tester, 600, 600)];
        await settle(tester);
        await tester.pumpAndSettle();
        expect(
          [shownRaw(tester).image!.height, shownImage(tester).opacity!.value],
          [closeTo(520, 1), 1.0],
        );

        url.value = second;
        await tester.pump();
        // The first picture does not stand in for the second.
        expect(
          [shownRaw(tester).image, shownImage(tester).gaplessPlayback],
          [isNull, false],
        );
        await settle(tester);
        expect(
          [
            shownRaw(tester).image!.width,
            shownRaw(tester).image!.height,
            shownImage(tester).opacity!.value,
          ],
          [347, 347, lessThan(1)],
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(shownImage(tester).opacity!.value, closeTo(.5, .2));
        await tester.pumpAndSettle();

        // Another box, the same URL: the picture stays until the new one is
        // there, and the new one is no first decode.
        width.value = 160;
        await tester.pump();
        expect(
          [shownRaw(tester).image!.width, shownImage(tester).gaplessPlayback],
          [347, true],
        );
        final target = artworkDecodeTarget(
          box: const Size(160, 168),
          devicePixelRatio: 3,
          kind: ArtworkKind.poster,
        ).width!;
        // The old picture is on screen all the while, so the wait is for the
        // new one.
        await settle(
          tester,
          until: () => shownRaw(tester).image!.width == target,
        );
        expect(
          [
            shownRaw(tester).image!.width,
            shownRaw(tester).image!.height,
            shownImage(tester).opacity!.value,
            tester.binding.hasScheduledFrame,
          ],
          [target, target, 1.0, false],
        );
      },
    );

    // 1F-3 fix round 1, item 1: two URLs that the resolver maps to one file make
    // the same provider, and the artwork is on another URL all the same.
    testWidgets(
      'two URLs of one file: the picture stays, whole, and a box that changes after that is gapless and does not fade',
      (tester) async {
        final url = ValueNotifier('$u?a');
        final width = ValueNotifier(112.0);
        final cache = await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([url, width]),
            builder: (c, _) => NfArtwork(
              url: url.value,
              kind: ArtworkKind.poster,
              width: width.value,
              height: 168,
            ),
          ),
          resolver: _FoldingResolver(),
        );
        await settle(tester);
        await tester.pumpAndSettle();
        expect(
          [shownRaw(tester).image!.width, shownImage(tester).opacity!.value],
          [347, 1.0],
        );

        // Another URL of the same file, which the image cache has decoded: the
        // picture stays, whole, and nothing is fetched or scheduled.
        url.value = '$u?b';
        await tester.pump();
        expect(
          [
            shownRaw(tester).image?.width,
            shownImage(tester).opacity!.value,
            tester.binding.hasScheduledFrame,
            cache.requests.length,
          ],
          [347, 1.0, false, 1],
        );

        // A box that changes after that is decoded again under the picture that
        // is there, as it is for any URL that has been shown, and does not fade.
        width.value = 160;
        await tester.pump();
        expect(
          [
            shownRaw(tester).image?.width,
            shownImage(tester).gaplessPlayback,
            shownImage(tester).opacity!.value,
          ],
          [347, true, 1.0],
        );
        final target = artworkDecodeTarget(
          box: const Size(160, 168),
          devicePixelRatio: 3,
          kind: ArtworkKind.poster,
        ).width!;
        await settle(
          tester,
          until: () => shownRaw(tester).image!.width == target,
        );
        expect(
          [
            shownRaw(tester).image!.width,
            shownImage(tester).opacity!.value,
            tester.binding.hasScheduledFrame,
          ],
          [target, 1.0, false],
        );
      },
    );

    // Item 2: what a decision needs is built before it is recorded, so that a
    // decision that throws is made again.
    testWidgets(
      'a decision that throws is made again by the next one, and the artwork then shows its picture',
      (tester) async {
        final redraw = ValueNotifier(0);
        await scoped(
          tester,
          ValueListenableBuilder<int>(
            valueListenable: redraw,
            builder: (c, n, _) => SizedBox(
              width: 112,
              height: 168,
              child: NfArtwork.expand(
                url: u,
                kind: ArtworkKind.poster,
                semanticLabel: '$n',
              ),
            ),
          ),
          resolver: _ThrowsOnce(),
        );
        // The resolver threw, the framework reported it, and there is no picture.
        expect(tester.takeException(), isA<StateError>());
        expect(find.byType(Image), findsNothing);
        // The same inputs, built again: asked again, and answered.
        redraw.value++;
        await tester.pump();
        await settle(tester);
        expect(find.byType(Image), findsOneWidget);
        expect(shownRaw(tester).image, isNotNull);
      },
    );
  });

  group('the failure of one URL', () {
    testWidgets(
      'another URL leaves nothing of it: its box is loading again, and not failed',
      (tester) async {
        final url = ValueNotifier<String>('https://img.example/404.png');
        await scoped(
          tester,
          ListenableBuilder(
            listenable: url,
            builder: (c, _) => NfArtwork(
              url: url.value,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              fallbackTitle: 'Hollow Peak',
            ),
          ),
        );
        await settle(tester);
        expect(find.byIcon(NfIcons.imageOff), findsOneWidget);
        url.value = u;
        await tester.pump();
        // The new picture is on its way.
        expect(
          [
            find.byIcon(NfIcons.imageOff).evaluate().length,
            find.text('Hollow Peak').evaluate().length,
            find.byType(Image).evaluate().length,
          ],
          [0, 0, 1],
        );
        await settle(tester);
        expect(shownRaw(tester).image, isNotNull);
      },
    );
  });

  group('one decode, one fade', () {
    testWidgets(
      'the provider is made again when what it was made from changes, and not when it was not',
      (tester) async {
        final width = ValueNotifier(300.0);
        final redraw = ValueNotifier(0);
        await scoped(
          tester,
          ListenableBuilder(
            listenable: Listenable.merge([width, redraw]),
            builder: (c, _) => SizedBox(
              width: width.value,
              height: width.value * 1.5,
              // A new widget with each build, so that it builds again.
              child: NfArtwork.expand(
                url: u,
                kind: ArtworkKind.poster,
                semanticLabel: '${redraw.value}',
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        final first = provider(tester);
        // Builds that change nothing, and a box that moves inside one step of
        // the ladder (300 and 304 both decode at 305): the same provider, so
        // that the `Image` keeps its stream.
        redraw.value++;
        await tester.pump();
        width.value = 304;
        await tester.pump();
        expect(identical(provider(tester), first), isTrue);
        expect(first.width, 305);
        // The next step.
        width.value = 306;
        await tester.pump();
        expect(
          [identical(provider(tester), first), provider(tester).width],
          [false, 318],
        );
      },
    );

    testWidgets(
      'one that goes on from another box keeps its decode while its own grows',
      (tester) async {
        const before = Size(300, 450);
        final grown = ValueNotifier(false);
        await scoped(
          tester,
          ListenableBuilder(
            listenable: grown,
            builder: (c, _) => Column(
              children: [
                if (!grown.value)
                  NfArtwork(
                    url: u,
                    kind: ArtworkKind.poster,
                    width: before.width,
                    height: before.height,
                  ),
                if (grown.value)
                  const SizedBox(
                    width: 380,
                    height: 560,
                    child: NfArtwork.expand(
                      url: u,
                      kind: ArtworkKind.poster,
                      decodeFor: before,
                    ),
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await settle(tester);
        final first = provider(tester);
        grown.value = true;
        await tester.pump();
        expect(provider(tester), first);
        // Out of the memory cache: there in its first frame, with no fade.
        expect(shownRaw(tester).image, isNotNull);
        expect(tester.getSize(find.byType(NfArtwork)), const Size(380, 560));
      },
    );

    testWidgets(
      'every input of the decision makes it again: kind, fit, headers, density, resolver and manager',
      (tester) async {
        var kind = ArtworkKind.poster;
        var fit = BoxFit.cover;
        Map<String, String>? headers;
        late StateSetter rebuild;
        final first = RecordingArtworkResolver();
        final scope =
            ValueNotifier<(RecordingArtworkResolver, FakeArtworkCacheManager)>((
              first,
              FakeArtworkCacheManager(),
            ));
        await pumpKit(
          tester,
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return Center(
                child: NfArtwork(
                  url: u,
                  kind: kind,
                  width: 100,
                  height: 200,
                  fit: fit,
                  headers: headers,
                ),
              );
            },
          ),
          // The scope is above the navigator, and a change of it is what a
          // change of the app's resolver or cache manager looks like.
          around: (navigator) => ValueListenableBuilder(
            valueListenable: scope,
            builder: (context, now, _) => NfArtworkScope(
              resolver: now.$1,
              cacheManager: now.$2,
              child: navigator,
            ),
          ),
        );
        var last = provider(tester);
        Future<void> changes(String input, void Function() change) async {
          change();
          await tester.pump();
          expect(
            identical(provider(tester), last),
            isFalse,
            reason: 'a new $input leaves the provider as it was',
          );
          last = provider(tester);
        }

        await changes('kind', () => rebuild(() => kind = ArtworkKind.card));
        await changes('fit', () => rebuild(() => fit = BoxFit.contain));
        await changes(
          'header',
          () => rebuild(() => headers = const {'Referer': 'a'}),
        );
        await changes('density', () => tester.view.devicePixelRatio = 2);
        await changes(
          'cache manager',
          () => scope.value = (first, FakeArtworkCacheManager()),
        );
        // Another resolver may answer with the same URL, and then it is the
        // same decode and the same provider; it is asked all the same.
        final second = RecordingArtworkResolver();
        final before = first.widths.length;
        scope.value = (second, scope.value.$2);
        await tester.pump();
        expect(
          [second.widths.length, first.widths.length - before],
          [1, 0],
          reason: 'a new resolver is asked, and the old one is not',
        );
        expect(identical(provider(tester), last), isTrue);
      },
    );

    testWidgets(
      'the resolver is asked once for each box, and never by a build',
      (tester) async {
        final redraw = ValueNotifier(0);
        final r = RecordingArtworkResolver();
        await scoped(
          tester,
          ValueListenableBuilder<int>(
            valueListenable: redraw,
            builder: (c, n, _) => NfArtwork(
              url: u,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
              semanticLabel: '$n',
            ),
          ),
          resolver: r,
        );
        for (var i = 0; i < 3; i++) {
          redraw.value++;
          await tester.pump();
        }
        expect(r.widths, [336]);
      },
    );
  });
}

/// A resolver that gives every URL the file under [u], whatever query it has:
/// two URLs of one image.
class _FoldingResolver extends RecordingArtworkResolver {
  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) => super.resolve(
    url.split('?').first,
    kind: kind,
    physicalWidth: physicalWidth,
  );
}

/// A resolver that throws on its first call, and answers as it is asked after
/// that.
class _ThrowsOnce extends RecordingArtworkResolver {
  bool _thrown = false;

  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) {
    if (!_thrown) {
      _thrown = true;
      throw StateError('The resolver is not ready.');
    }
    return super.resolve(url, kind: kind, physicalWidth: physicalWidth);
  }
}
