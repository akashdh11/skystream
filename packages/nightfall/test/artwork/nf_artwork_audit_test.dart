// What `NfArtwork` gives the decode audit, and that the audit holds no listener
// on an image. The audit's own log is in `decode_audit_test.dart`.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';

void main() {
  group('the decode audit', () {
    testWidgets('records what was drawn, once, as it was drawn', (
      tester,
    ) async {
      recordDecodes();
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.card,
          width: 200,
          height: 113,
          fit: BoxFit.cover,
        ),
        preset: FormFactorPreset.tv,
      );
      await settle(tester);
      await tester.pumpAndSettle();
      final rec = ArtworkDecodeAudit.records.single;
      final want = artworkDecodeTarget(
        box: const Size(200, 113),
        devicePixelRatio: 2,
        kind: ArtworkKind.card,
      );
      expect(
        [
          rec.url,
          rec.kind,
          rec.box,
          rec.devicePixelRatio,
          rec.fit,
          rec.requestedWidth,
          rec.requestedHeight,
          rec.decoded.width,
        ],
        [
          u,
          ArtworkKind.card,
          const Size(200, 113),
          2.0,
          BoxFit.cover,
          want.width,
          null,
          want.width,
        ],
      );
      // The 780 × 1170 source at that width: the height follows the source,
      // give or take the engine's rounding.
      expect(rec.decoded.height, closeTo(want.width! * 1170 / 780, 1));
    });

    testWidgets(
      'records nothing while it is off, and nothing of a failed load',
      (tester) async {
        ArtworkDecodeAudit.clear();
        expect(ArtworkDecodeAudit.recording, isFalse);
        await scoped(tester, posterArtwork);
        await settle(tester);
        expect(ArtworkDecodeAudit.records, isEmpty);

        recordDecodes();
        await scoped(
          tester,
          const NfArtwork(
            url: 'https://img.example/404.png',
            kind: ArtworkKind.poster,
            width: 112,
            height: 168,
          ),
        );
        await settle(tester);
        expect(ArtworkDecodeAudit.records, isEmpty);
      },
    );

    // The audit reads the decoded size off the frame the image shows. An extra
    // listener on the image would keep it live in the image cache, and cost
    // what it measures (1F-3 brief).
    testWidgets(
      'it holds no listener on an image, while recording or after it records, and adds none when it is off',
      (tester) async {
        addTearDown(() => ArtworkDecodeAudit.recording = false);
        final listening = <bool, int>{};
        for (final recording in [false, true]) {
          ArtworkDecodeAudit.recording = recording;
          // Under Reduce Motion the `Image` lets go of its stream after its
          // first frame, so an image that is still live then has a listener
          // that is not the `Image`'s.
          await scoped(tester, posterArtwork, reduceMotion: true);
          // The load is on its way, and what listens to it is the image cache
          // and the `Image`, whatever the audit does.
          final stream = provider(tester).resolve(ImageConfiguration.empty);
          listening[recording] = _listeners(stream.completer!);
          // The self-check of the count: a listener of our own is one more.
          final probe = ImageStreamListener((info, _) => info.dispose());
          stream.addListener(probe);
          expect(
            _listeners(stream.completer!),
            listening[recording]! + 1,
            reason: 'the count of listeners',
          );
          stream.removeListener(probe);
          await settle(tester);
          final status = PaintingBinding.instance.imageCache.statusForKey(
            await provider(tester).obtainKey(ImageConfiguration.empty),
          );
          expect(
            [status.live, status.keepAlive],
            [false, true],
            reason: 'recording: $recording',
          );
        }
        expect(listening[true], listening[false]);
      },
    );
  });
}

/// How many listeners [completer] has, as it says in its description. The
/// count is not public: `hasListeners` is protected and says nothing of how
/// many.
int _listeners(ImageStreamCompleter completer) {
  final text = completer.toString();
  final match = RegExp(r'(\d+) listeners?').firstMatch(text);
  if (match == null) {
    throw StateError('The description of $completer gives no listeners.');
  }
  return int.parse(match[1]!);
}
