import 'dart:math' as math;
import 'dart:ui' show TargetImageSize;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_provider.dart'
    show scaledDecodeTarget;

void main() {
  test('nominal aspects: posters and profiles 2:3; cards, backdrops and stills 16:9; logos never cropped', () {
    expect(
      [for (final k in ArtworkKind.values) k.nominalAspect],
      [2 / 3, 2 / 3, 16 / 9, 16 / 9, null, 2 / 3, 16 / 9],
    );
  });

  test('cover: the drawn width × DPR (height-driven when the box is taller than the source); the resolver gets it rounded', () {
    // box, DPR, kind → resolverWidth, decode width
    const cases = <(Size, double, ArtworkKind, int, int)>[
      (Size(112, 168), 3, ArtworkKind.poster, 336, 347), // phone
      (Size(112, 168), 2, ArtworkKind.poster, 224, 224), // TV (native dp)
      (Size(176, 264), 1, ArtworkKind.poster, 176, 176), // desktop
      (Size(200, 113), 3, ArtworkKind.card, 603, 609), // phone 16:9
      (Size(192, 108), 2, ArtworkKind.card, 384, 395), // TV 16:9
      (Size(300, 169), 1, ArtworkKind.card, 300, 305), // desktop 16:9
      (Size(390, 500), 3, ArtworkKind.backdrop, 2667, 2774), // taller than 16:9
      (Size(960, 540), 2, ArtworkKind.backdrop, 1920, 1962),
      (Size(72, 72), 3, ArtworkKind.avatar, 216, 216),
      (Size(104, 58.5), 2, ArtworkKind.still, 208, 208),
    ];
    for (final (box, dpr, kind, resolver, decode) in cases) {
      final t = artworkDecodeTarget(
        box: box,
        devicePixelRatio: dpr,
        kind: kind,
      );
      expect(
        [t.resolverWidth, t.width, t.height, t.policy],
        [resolver, decode, null, ResizeImagePolicy.exact],
        reason: '$box @$dpr $kind',
      );
    }
  });

  test(
    'the light of a poster has 48 by 72 pixels in any box, on any screen, of '
    'the smallest poster there is',
    () {
      for (final (box, dpr) in const [
        (Size(390, 500), 3.0),
        (Size(5120, 700), 1.0),
        (Size(900, 280), 2.0),
      ]) {
        final target = scaledDecodeTarget(
          box: box,
          devicePixelRatio: dpr,
          kind: ArtworkKind.posterLight,
          fit: BoxFit.fill,
          decodeScale: 1,
        );
        expect(
          [target.width, target.height, target.policy, target.resolverWidth],
          [48, 72, ResizeImagePolicy.exact, 92],
          reason: '$box',
        );
      }
    },
  );

  test('contain bounds both sides and keeps the aspect', () {
    final t = artworkDecodeTarget(
      box: const Size(300, 120),
      devicePixelRatio: 2,
      kind: ArtworkKind.logo,
      fit: BoxFit.contain,
    );
    expect(
      [t.width, t.height, t.policy, t.resolverWidth],
      [609, 240, ResizeImagePolicy.fit, 600],
    );
  });

  test('the ladder: exact below 256 px, 16 steps per octave above, within the 5 % budget', () {
    expect(
      [
        for (final px in [64.0, 10.2, 255.5, 256.0, 512.0])
          quantizeDecodeWidth(px),
      ],
      [64, 11, 256, 256, 512],
    );
    for (var px = 20.0; px < 6000; px += 0.25) {
      expect(
        quantizeDecodeWidth(px) / px,
        lessThanOrEqualTo(1.05),
        reason: '$px',
      );
    }
    expect(
      {for (var w = 300; w <= 330; w++) quantizeDecodeWidth(w.toDouble())},
      {305, 318, 332},
    );
  });

  // Beyond the brief: the fits it leaves open, each pinned with a case that
  // tells it from its neighbours; the degenerate boxes; the value type; the
  // pass-through and the interface; and what the ladder promises past the
  // brief's samples.

  test('contain, scaleDown and none bound both sides on the ladder, with the fit policy: a side over 256 px climbs it too', () {
    // box, DPR, kind → width, height, resolverWidth. The first is the brief's
    // contain case, whose 240 sits below the 256 px where the ladder starts, so
    // it cannot tell a quantized side from a rounded one; the others can. The
    // kind plays no part. (A fill stretches, and so decodes exactly: its rows
    // are in the table below.)
    const cases = <(Size, double, ArtworkKind, int, int, int)>[
      (Size(300, 120), 2, ArtworkKind.logo, 609, 240, 600),
      (Size(300, 500), 2, ArtworkKind.logo, 609, 1024, 600),
      (Size(200, 300), 2, ArtworkKind.poster, 413, 609, 400),
      (Size(200, 300), 2, ArtworkKind.card, 413, 609, 400),
    ];
    for (final fit in [BoxFit.contain, BoxFit.scaleDown, BoxFit.none]) {
      for (final (box, dpr, kind, width, height, resolver) in cases) {
        final t = artworkDecodeTarget(
          box: box,
          devicePixelRatio: dpr,
          kind: kind,
          fit: fit,
        );
        expect(
          [t.width, t.height, t.policy, t.resolverWidth],
          [width, height, ResizeImagePolicy.fit, resolver],
          reason: '$fit $box @$dpr $kind',
        );
      }
    }
  });

  test('the other fits, a row each: cover with no aspect, fitWidth, fitHeight, fill, and the resolver rounding to the nearest pixel', () {
    const exact = ResizeImagePolicy.exact;
    const fitted = ResizeImagePolicy.fit;
    const poster = ArtworkKind.poster;
    const card = ArtworkKind.card;
    const logo = ArtworkKind.logo;
    // fit, box, DPR, kind → width, height, policy, resolverWidth
    const rows = <_Row>[
      // Cover of a kind with no aspect has no height term, the box's width
      // alone: a logo is never cropped, so nothing says how wide its source
      // is for a height. The tall box would answer 400 if the term were a
      // square's.
      (BoxFit.cover, Size(100, 400), 1, logo, 100, null, exact, 100),
      (BoxFit.cover, Size(300, 120), 2, logo, 609, null, exact, 600),
      // fitWidth is cover without the height term. Cover would answer 413
      // and 400 for the first row, where the box is taller than a poster,
      // and 609 and 603 for the second, whose height term only moves the
      // resolver's width.
      (BoxFit.fitWidth, Size(100, 300), 2, poster, 200, null, exact, 200),
      (BoxFit.fitWidth, Size(200, 113), 3, card, 609, null, exact, 600),
      // fitHeight bounds the height only. The resolver gets the width that
      // height draws, the height × the kind's aspect × DPR, or for a logo
      // the box's width × DPR.
      (BoxFit.fitHeight, Size(112, 168), 3, poster, null, 512, exact, 336),
      (BoxFit.fitHeight, Size(160, 240), 2.5, poster, null, 609, exact, 400),
      (BoxFit.fitHeight, Size(192, 500), 1, card, null, 512, exact, 889),
      (BoxFit.fitHeight, Size(300, 120), 2, logo, null, 240, exact, 600),
      // fill stretches the image to the box, so it decodes both sides
      // exactly (1F Ruling 10). The fit policy would decode a bitmap that
      // keeps the source's aspect inside the box, and the stretch would then
      // blow it up on one side; a poster in a wide box is the worst of it.
      (BoxFit.fill, Size(300, 120), 2, poster, 609, 240, exact, 600),
      (BoxFit.fill, Size(200, 300), 2, poster, 413, 609, exact, 400),
      // The resolver gets the drawn width to the nearest pixel, where the
      // decode rounds up: a drawn 100.3 px is 100 for the resolver and 101
      // for the decode, and 100.7 is 101 for both, so no round-up and no
      // round-down passes both. A poster's height of 150.4 draws it 100.27
      // wide, and 150.9 draws 100.6.
      (BoxFit.cover, Size(100.3, 10), 1, poster, 101, null, exact, 100),
      (BoxFit.cover, Size(100.7, 10), 1, poster, 101, null, exact, 101),
      (BoxFit.fitWidth, Size(100.3, 10), 1, poster, 101, null, exact, 100),
      (BoxFit.fitWidth, Size(100.7, 10), 1, poster, 101, null, exact, 101),
      (BoxFit.contain, Size(100.3, 10), 1, poster, 101, 10, fitted, 100),
      (BoxFit.contain, Size(100.7, 10), 1, poster, 101, 10, fitted, 101),
      (BoxFit.fill, Size(100.3, 10), 1, poster, 101, 10, exact, 100),
      (BoxFit.fill, Size(100.7, 10), 1, poster, 101, 10, exact, 101),
      (BoxFit.fitHeight, Size(10, 150.4), 1, poster, null, 151, exact, 100),
      (BoxFit.fitHeight, Size(10, 150.9), 1, poster, null, 151, exact, 101),
    ];
    for (final (fit, box, dpr, kind, width, height, policy, resolver) in rows) {
      final t = artworkDecodeTarget(
        box: box,
        devicePixelRatio: dpr,
        kind: kind,
        fit: fit,
      );
      expect(
        [t.width, t.height, t.policy, t.resolverWidth],
        [width, height, policy, resolver],
        reason: '$fit $box @$dpr $kind',
      );
    }
  });

  test('a sub-pixel or empty box still decodes, at 1 px, and is never resolved at less: the ladder has a floor of 1', () {
    expect(
      [
        for (final px in [0.0, -0.0, 1e-12, 0.3, 1.0]) quantizeDecodeWidth(px),
      ],
      [1, 1, 1, 1, 1],
    );
    expect(quantizeDecodeWidth(1.5), 2, reason: 'a floor, not a clamp to 1');

    // What each fit decodes a box smaller than a pixel to. The resolver's width
    // is 1 for every fit and for a kind with an aspect and one without (1F
    // Ruling 9): a resolver that reads a width of 0 as "no width" returns the
    // original file, and a box growing from nothing must not download that.
    const sizes = <BoxFit, (int?, int?)>{
      BoxFit.cover: (1, null),
      BoxFit.fitWidth: (1, null),
      BoxFit.fitHeight: (null, 1),
      BoxFit.contain: (1, 1),
      BoxFit.scaleDown: (1, 1),
      BoxFit.fill: (1, 1),
      BoxFit.none: (1, 1),
    };
    expect(sizes.keys.toSet(), BoxFit.values.toSet(), reason: 'every fit');
    for (final box in const [Size(0.2, 0.2), Size.zero]) {
      for (final kind in [ArtworkKind.poster, ArtworkKind.logo]) {
        for (final MapEntry(key: fit, value: (width, height))
            in sizes.entries) {
          final t = artworkDecodeTarget(
            box: box,
            devicePixelRatio: 1,
            kind: kind,
            fit: fit,
          );
          expect(
            [t.width, t.height, t.resolverWidth],
            [width, height, 1],
            reason: '$fit $kind $box',
          );
          // What a ResizeImage hands the engine: sizes that must be positive.
          expect(
            () => TargetImageSize(width: t.width, height: t.height),
            returnsNormally,
            reason: '$fit $kind $box',
          );
        }
      }
    }
  });

  test('a box that is unbounded or negative, or a DPR that is not finite and positive, asserts in debug', () {
    // The widget refuses such a box (1F-3): this function does not guess.
    for (final fit in BoxFit.values) {
      for (final box in const [
        Size(double.infinity, 100),
        Size(100, double.infinity),
        Size(double.nan, 100),
        Size(100, double.nan),
        Size(-1, 100),
        Size(100, -1),
        Size.infinite,
      ]) {
        expect(
          () => artworkDecodeTarget(
            box: box,
            devicePixelRatio: 2,
            kind: ArtworkKind.poster,
            fit: fit,
          ),
          throwsAssertionError,
          reason: '$fit $box',
        );
      }
      for (final dpr in const [0.0, -1.0, double.nan, double.infinity]) {
        expect(
          () => artworkDecodeTarget(
            box: const Size(100, 100),
            devicePixelRatio: dpr,
            kind: ArtworkKind.poster,
            fit: fit,
          ),
          throwsAssertionError,
          reason: '$fit DPR $dpr',
        );
      }
    }
  });

  test('a target is a value: equal by every field, hashed by them, and described by them', () {
    ArtworkDecodeTarget target({
      int? width = 609,
      int? height,
      ResizeImagePolicy policy = ResizeImagePolicy.exact,
      int resolverWidth = 603,
    }) => ArtworkDecodeTarget(
      width: width,
      height: height,
      policy: policy,
      resolverWidth: resolverWidth,
    );

    final base = target();
    final twin = target();
    expect(identical(twin, base), isFalse);
    expect([twin == base, twin.hashCode == base.hashCode], [true, true]);

    // Each int field differing alone, and the width's 609 moved to the height:
    // unequal, and hashed differently.
    final others = {
      'width': target(width: 610),
      'height': target(height: 609),
      'no width': target(width: null),
      'width as height': target(width: null, height: 609),
      'resolverWidth': target(resolverWidth: 604),
    };
    for (final MapEntry(key: field, value: other) in others.entries) {
      expect(other == base, isFalse, reason: field);
      expect(other.hashCode == base.hashCode, isFalse, reason: field);
    }
    // The policy alone is unequal too. Its hash rests on the identity hash of
    // an enum value, so no different hash is asserted for it: equal values
    // hashing equal is the contract.
    expect(target(policy: ResizeImagePolicy.fit) == base, isFalse);

    // What 1F-3 does with it: a key that finds its entry again. The brief's
    // phone card, 603 px drawn and 609 decoded, is the four numbers of `base`.
    Map<ArtworkDecodeTarget, String> memoOfCard() => {
      artworkDecodeTarget(
        box: const Size(200, 113),
        devicePixelRatio: 3,
        kind: ArtworkKind.card,
      ): 'decoded',
    };
    expect(memoOfCard()[memoOfCard().keys.single], 'decoded');
    expect(memoOfCard()[base], 'decoded');
    expect(memoOfCard()[target(resolverWidth: 604)], isNull);

    expect(
      base.toString(),
      'ArtworkDecodeTarget(width: 609, height: null, policy: exact, resolverWidth: 603)',
    );
    expect(
      target(
        width: null,
        height: 240,
        policy: ResizeImagePolicy.fit,
        resolverWidth: 600,
      ).toString(),
      'ArtworkDecodeTarget(width: null, height: 240, policy: fit, resolverWidth: 600)',
    );
  });

  // The field's doc says the resolver width is never less than 1, because a
  // resolver may read a width of 0 as "no width" and hand back the original file
  // (1F Ruling 9). `artworkDecodeTarget` guarantees it, and so does the
  // constructor that is public (f1).
  test(
    'a target of a resolver width below 1 is refused in debug, and 1 is not',
    () {
      for (final width in [0, -1, -603]) {
        expect(
          () => ArtworkDecodeTarget(
            policy: ResizeImagePolicy.exact,
            resolverWidth: width,
          ),
          throwsAssertionError,
          reason: '$width',
        );
      }
      expect(
        const ArtworkDecodeTarget(
          policy: ResizeImagePolicy.exact,
          resolverWidth: 1,
        ).resolverWidth,
        1,
      );
    },
  );

  test('the pass-through resolver hands every URL back as it came', () {
    const ArtworkUrlResolver resolver = PassThroughArtworkUrlResolver();
    for (final kind in ArtworkKind.values) {
      for (final width in const [0, 1, 336, 4096]) {
        for (final url in const [
          'https://img.example/t/p/w500/Abc.jpg',
          ' https://IMG.example/a b.png?x=1&y=2#f ',
          '',
        ]) {
          expect(
            resolver.resolve(url, kind: kind, physicalWidth: width),
            url,
            reason: '$kind $width "$url"',
          );
        }
      }
    }
  });

  test('the interface compiles as an app writes it: kind and physicalWidth required, a String that is never null (compile-time contract)', () {
    // Nothing is asserted at run time. If the signature drifts, this file stops
    // compiling, which is the failure: `_Sizing` has to override it with both
    // parameters required, and the result has to be accepted where a String is
    // wanted. (A `final String _ = ...` would not do: the VM's compiler skips
    // the type check of a wildcard variable, and a test is compiled by it.)
    final ArtworkUrlResolver resolver = _Sizing();
    _wantsString(
      resolver.resolve(
        'https://img.example/p.jpg',
        kind: ArtworkKind.poster,
        physicalWidth: 336,
      ),
    );
  });

  test('float noise never costs a pixel or a step', () {
    // 100 × 1.1 is 110.00000000000001: a pixel more, but for the 1e-9.
    expect(quantizeDecodeWidth(100 * 1.1), 110);
    expect(quantizeDecodeWidth(0.1 * 3 * 100), 30);
    // A width a hair over a rung of the ladder stays on it: this is the rung
    // 318 is the ceiling of, and 332 would be the next.
    final rung = math.pow(2, 133 / 16).toDouble();
    expect(quantizeDecodeWidth(rung), 318);
    expect(quantizeDecodeWidth(rung * (1 + 1e-12)), 318);
  });

  test('the ladder never under-asks, never steps back, and has 16 rungs to an octave', () {
    var last = 0;
    for (var px = 1.0; px < 9000; px += 0.25) {
      final q = quantizeDecodeWidth(px);
      expect(q, greaterThanOrEqualTo(px), reason: 'under-asks at $px');
      expect(q, greaterThanOrEqualTo(last), reason: 'steps back at $px');
      last = q;
    }
    // From just over each knee to the next: 16 widths.
    for (final knee in const [256, 512, 1024, 2048, 4096]) {
      expect(
        {
          for (var w = knee + 1; w <= 2 * knee; w++)
            quantizeDecodeWidth(w.toDouble()),
        },
        hasLength(16),
        reason: 'the octave over $knee',
      );
    }
  });
}

/// A row of the table of fits: the fit, the box, the DPR and the kind, then what
/// the target should be, its width, height, policy and resolverWidth.
typedef _Row = (
  BoxFit,
  Size,
  double,
  ArtworkKind,
  int?,
  int?,
  ResizeImagePolicy,
  int,
);

/// What takes a `String` and nothing more: a call with a `String?` does not
/// compile.
void _wantsString(String _) {}

/// A resolver as an app writes one, from outside the kit.
class _Sizing implements ArtworkUrlResolver {
  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) => url;
}
