import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;
import 'package:nightfall/src/artwork/artwork_release.dart' show ArtworkRelease;

void main() {
  group('the mixin', () {
    testWidgets(
      'an artwork mounted hidden starts out released, before it has decided anything, and one mounted visible does not',
      (tester) async {
        await tester.pumpWidget(
          const TickerMode(enabled: false, child: _Host()),
        );
        expect(tester.state<_HostState>(find.byType(_Host)).released, isTrue);
        await tester.pumpWidget(const _Host());
        expect(tester.state<_HostState>(find.byType(_Host)).released, isFalse);
      },
    );

    testWidgets(
      'is told a key at once, or it says so in debug: artwork holds and lets go of nothing it has no key for',
      (tester) async {
        await tester.pumpWidget(const _Host());
        final host = tester.state<_HostState>(find.byType(_Host));
        expect(
          () => host.decide(_LateKey()),
          throwsA(
            isA<AssertionError>().having(
              (e) => e.message,
              'message',
              allOf(contains('No image-cache key for'), contains('_LateKey')),
            ),
          ),
        );
        final provider = _AtOnceKey();
        host.decide(provider);
        expect(ArtworkRegistry.holderCount(provider), 1);
        await tester.pumpWidget(const SizedBox());
        expect(ArtworkRegistry.holderCount(provider), 0);
      },
    );

    testWidgets(
      'an artwork that has decided on nothing has nothing to let go: hidden, it asks for no frame a second later, and one that has decided does',
      (tester) async {
        // Plan 3C, Task 3C-8: the hero's specimen, with no backdrop, is the
        // gallery's first artwork, and a TV's full screen hides it.
        final shown = ValueNotifier<bool>(true);
        addTearDown(shown.dispose);
        await tester.pumpWidget(
          ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (context, on, _) =>
                TickerMode(enabled: on, child: const _Host()),
          ),
        );
        final host = tester.state<_HostState>(find.byType(_Host));
        shown.value = false;
        await tester.pump();
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(
          [tester.binding.hasScheduledFrame, host.released],
          [false, false],
          reason: 'no decision: [frame scheduled, released]',
        );
        // Shown again, it decides, and hidden again it lets go after its
        // second, with the frame that builds it without the picture.
        shown.value = true;
        await tester.pump();
        host.decide(_AtOnceKey());
        shown.value = false;
        await tester.pump();
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pump();
        expect(host.released, isTrue);
      },
    );

    // Plan 3C, Ruling 3C-56: a decision dropped while the artwork is hidden
    // lets go of what it showed after that frame, as a new one does, and
    // leaves no timer to ask for a frame later. The order matters: the
    // `TickerMode` tells the artwork it is hidden before the artwork is
    // updated, so one hidden and dropped in one build has armed its timer.
    for (final oneBuild in [false, true]) {
      testWidgets(
        'a decision dropped while hidden (${oneBuild ? 'hidden and dropped in one build' : 'hidden, then dropped'}) lets go of its key once the next frame is drawn, and asks for no frame 2 s later',
        (tester) async {
          addTearDown(imageCache.clear);
          addTearDown(imageCache.clearLiveImages);
          final provider = _AtOnceKey();
          // The key is in the image cache, as a decode on its way is.
          imageCache.putIfAbsent(provider, _Pending.new);
          final shown = ValueNotifier<bool>(true);
          final picture = ValueNotifier<ImageProvider<Object>?>(provider);
          addTearDown(shown.dispose);
          addTearDown(picture.dispose);
          await tester.pumpWidget(
            ListenableBuilder(
              listenable: Listenable.merge([shown, picture]),
              builder: (context, _) => TickerMode(
                enabled: shown.value,
                child: _DecidingHost(picture: picture.value),
              ),
            ),
          );
          expect(ArtworkRegistry.holderCount(provider), 1);
          shown.value = false;
          if (!oneBuild) await tester.pump();
          picture.value = null;
          // The build that drops the decision; its key goes after its frame.
          await tester.pump();
          expect(
            [
              imageCache.statusForKey(provider).tracked,
              ArtworkRegistry.holderCount(provider),
              tester
                  .state<_DecidingHostState>(find.byType(_DecidingHost))
                  .released,
            ],
            [false, 0, true],
            reason: '[tracked, holders, released]',
          );
          // The frame that lets the image cache dispose the entry's handle,
          // and then nothing.
          await tester.pump();
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse);
        },
      );
    }
  });
}

/// A state that decides from its widget's [picture], as `NfArtwork` does from
/// its URL: as it mounts, once it has read its ticker mode, and as its widget
/// changes.
class _DecidingHost extends StatefulWidget {
  const _DecidingHost({required this.picture});

  final ImageProvider<Object>? picture;

  @override
  State<_DecidingHost> createState() => _DecidingHostState();
}

class _DecidingHostState extends State<_DecidingHost>
    with ArtworkRelease<_DecidingHost> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    artworkDecided(widget.picture, sameUrl: false);
  }

  @override
  void didUpdateWidget(_DecidingHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.picture != widget.picture) {
      artworkDecided(widget.picture, sameUrl: false);
    }
  }

  @override
  void artworkReleased() {}

  @override
  bool get artworkFailed => false;

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// A load that never ends: what keeps a key in the image cache.
class _Pending extends ImageStreamCompleter {}

/// A state that mixes [ArtworkRelease] in and nothing else, to tell it decisions
/// that no `NfArtwork` makes.
class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with ArtworkRelease<_Host> {
  void decide(ImageProvider<Object>? picture) =>
      artworkDecided(picture, sameUrl: false);

  @override
  void artworkReleased() {}

  @override
  bool get artworkFailed => false;

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// A provider whose key comes at once, as `NfArtworkImage`'s does: itself.
class _AtOnceKey extends ImageProvider<Object> {
  @override
  Future<Object> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<Object>(this);

  @override
  ImageStreamCompleter loadImage(Object key, ImageDecoderCallback decode) =>
      throw UnimplementedError();
}

/// A provider whose key comes late, in a microtask.
class _LateKey extends _AtOnceKey {
  @override
  Future<Object> obtainKey(ImageConfiguration configuration) =>
      Future<Object>.value(this);
}
