import 'dart:isolate' show Isolate;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' show Color;

import 'package:flutter/painting.dart' show Size;
import 'package:flutter/widgets.dart' show BuildContext;

import '../tokens/nf_tokens.dart' show NfContext;
import 'artwork_kind.dart' show ArtworkKind;
import 'small_decode.dart' show decodeSmall, pixelsOf, smallDecodeOf;

/// How wide the picture is decoded to tell its colour, in pixels: some 2 KB for a
/// backdrop, and 6 KB for a poster.
const int kArtworkTintWidth = 32;

/// How long a picture may take. Its file is there, so one that takes longer is broken
/// or was put off with the app.
const Duration _patience = Duration(seconds: 15);

/// The colour that the page of a title may have under the picture at [url]: the
/// picture's own, very dark ([tintOf]).
///
/// It answers black for a picture without a colour, and null when the picture
/// can't be loaded, decoded or read, isn't there within 15 seconds, or when there is
/// nothing to fetch. It never ends in an error.
///
/// Call it once the picture shows, as `NfArtwork.onShape` tells: it is asked for
/// as an `NfArtwork` of [kind] in a [size] box asks for it, so the file is there
/// then. It is decoded [kArtworkTintWidth] wide and isn't kept, and its colour is
/// worked out on an isolate of its own. Keep the answer.
///
/// The scope and the pixel ratio are looked up as it is called: not from
/// `initState`. [context] isn't used after. It throws without an `NfArtworkScope`.
Future<Color?> artworkTintOf(
  BuildContext context, {
  required String url,
  required ArtworkKind kind,
  required Size size,
  Map<String, String>? headers,
}) async {
  final ground = context.nf.colors.base;
  final small = smallDecodeOf(
    context,
    url: url,
    kind: kind,
    size: size,
    headers: headers,
    pixels: kArtworkTintWidth,
  );
  final picture = small == null
      ? null
      : await decodeSmall(small, most: _patience);
  if (picture == null) return null;
  try {
    final pixels = await pixelsOf(picture);
    return pixels == null ? null : await _reckon(pixels, ground);
  } on Object {
    // The engine gives no pixels while the app is put away, or there is no room for
    // an isolate: a page without a colour is a whole page.
    return null;
  }
}

/// On its own, so that nothing but these two goes with it.
Future<Color> _reckon(Uint8List pixels, Color ground) =>
    Isolate.run(() => tintOf(pixels, ground: ground));

/// How light a tint is, always: with `NfColors.text3` on it at 4.5:1, which is the
/// quietest ink a page has, whatever the picture is like.
const double _light = .0085;

/// How much colour a tint has at the most (OKLCH's chroma): a lamp's brown, and no
/// more of it from a picture that is red all over.
const double _chroma = .034;

/// How much colour a picture has at the least for a tint, on the whole of it, and
/// from where on that is as light as it gets. A black-and-white film's has none. One
/// that is grey but for a tone which is seen has one too: its page would be the only
/// black one (the owner, 29 December 2026).
const double _least = .003, _full = .011;

/// The hues are told apart by so many steps round the circle.
const int _hues = 36;

/// How many steps on either side go with the hue that a picture has most of: 40
/// degrees.
const int _beside = 4;

/// The tint of a picture, whose [pixels] are four bytes each, red, green, blue and
/// alpha: the page's own [ground], black, for one without a colour.
///
/// It has the hue that the picture has most of, counted by how colourful it is
/// there, and not the mean of all of them, which is grey where two meet. Its light
/// is one and the same for every picture, so a white one makes no pale page and
/// words read on each.
Color tintOf(Uint8List pixels, {required Color ground}) {
  final along = List<double>.filled(_hues, 0);
  final across = List<double>.filled(_hues, 0);
  final much = List<double>.filled(_hues, 0);
  var count = 0;
  for (var at = 0; at + 3 < pixels.length; at += 4) {
    if (pixels[at + 3] < 128) continue;
    count++;
    final (:lightness, :a, :b) = _oklabOf(
      channelLight[pixels[at]],
      channelLight[pixels[at + 1]],
      channelLight[pixels[at + 2]],
    );
    // What is nearly black has a hue by chance: it counts for less.
    final weight = math.min(1.0, lightness / .25);
    final chroma = math.sqrt(a * a + b * b) * weight;
    if (chroma < .004) continue;
    final turn = math.atan2(b, a) / (2 * math.pi) % 1;
    final hue = (turn * _hues).floor() % _hues;
    along[hue] += a * weight;
    across[hue] += b * weight;
    much[hue] += chroma;
  }
  if (count == 0) return ground;

  double about(List<double> of, int hue) {
    var sum = 0.0;
    for (var step = -_beside; step <= _beside; step++) {
      sum += of[(hue + step) % _hues];
    }
    return sum;
  }

  var most = 0;
  for (var hue = 1; hue < _hues; hue++) {
    if (about(much, hue) > about(much, most)) most = hue;
  }
  final strength = ((about(much, most) / count - _least) / (_full - _least))
      .clamp(0.0, 1.0);
  if (strength == 0) return ground;
  final hue = math.atan2(about(across, most), about(along, most));
  final (:red, :green, :blue) = _linearOf(
    // About where the light below lies.
    lightness: .21,
    a: _chroma * math.cos(hue),
    b: _chroma * math.sin(hue),
  );
  final light = .2126 * red + .7152 * green + .0722 * blue;
  final by = _light / light;
  final tint = Color.lerp(
    ground,
    ground.withValues(
      red: _channelOf(red * by),
      green: _channelOf(green * by),
      blue: _channelOf(blue * by),
    ),
    strength,
  )!;
  // One that no screen tells from the ground is none, and costs a page nothing.
  return tint.toARGB32() == ground.toARGB32() ? ground : tint;
}

/// What each value of a channel is in light.
final List<double> channelLight = [
  for (var value = 0; value < 256; value++)
    if (value / 255 case final part)
      part <= .04045
          ? part / 12.92
          : math.pow((part + .055) / 1.055, 2.4).toDouble(),
];

/// What a channel with so much [light] is, in the 255 steps of a screen.
double _channelOf(double light) =>
    (255 *
            (light <= .0031308
                ? 12.92 * light
                : 1.055 * math.pow(light, 1 / 2.4) - .055))
        .round()
        .clamp(0, 255) /
    255;

/// A colour by its light, as OKLab has it (Björn Ottosson, 2020).
({double lightness, double a, double b}) _oklabOf(
  double red,
  double green,
  double blue,
) {
  double root(double value) => math.pow(value, 1 / 3).toDouble();
  final l = root(.4122214708 * red + .5363325363 * green + .0514459929 * blue);
  final m = root(.2119034982 * red + .6806995451 * green + .1073969566 * blue);
  final s = root(.0883024619 * red + .2817188376 * green + .6299787005 * blue);
  return (
    lightness: .2104542553 * l + .7936177850 * m - .0040720468 * s,
    a: 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
    b: .0259040371 * l + .7827717662 * m - .8086757660 * s,
  );
}

/// The light of an OKLab colour, none of its channels below nothing.
({double red, double green, double blue}) _linearOf({
  required double lightness,
  required double a,
  required double b,
}) {
  double cube(double value) => value * value * value;
  final l = cube(lightness + .3963377774 * a + .2158037573 * b);
  final m = cube(lightness - .1055613458 * a - .0638541728 * b);
  final s = cube(lightness - .0894841775 * a - 1.2914855480 * b);
  return (
    red: math.max(0, 4.0767416621 * l - 3.3077115913 * m + .2309699292 * s),
    green: math.max(0, -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s),
    blue: math.max(0, -.0041960863 * l - .7034186147 * m + 1.7076147010 * s),
  );
}
