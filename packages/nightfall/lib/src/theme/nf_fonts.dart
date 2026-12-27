import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart' show ByteData, FontLoader, rootBundle;

/// The Nightfall type family: Instrument Sans, bundled with this package.
///
/// Four static weights ship in `fonts/` (Regular 400, Medium 500, SemiBold 600
/// and Bold 700), cut from the upstream variable font, and the SIL Open Font
/// License 1.1 travels with them as `fonts/OFL.txt`. Flutter snaps any other
/// `FontWeight` to the nearest weight that ships, so an 800 or a 900 draws as
/// 700.
///
/// The theme gives its text styles [qualifiedFamily] as their `fontFamily`.
/// [loadNfFonts] registers the faces with the engine and [registerLicence]
/// lists the licence on the app's licence page.
abstract final class NfFonts {
  /// The family's own name: the one the font files carry, and the one the
  /// licence page lists.
  static const String family = 'Instrument Sans';

  /// The package that bundles the family.
  static const String package = 'nightfall';

  /// The `fontFamily` that draws in Instrument Sans.
  ///
  /// Flutter names a package's fonts `packages/<package>/<family>`, in the
  /// app's font manifest and in the lookup a `TextStyle` makes when it names a
  /// `package`. The engine registers the faces of a built app's manifest under
  /// that name before Dart runs, and [loadNfFonts] registers its own under the
  /// same one, so in a built app that calls it the family is registered twice,
  /// as one family, and the second registration changes nothing.
  static const String qualifiedFamily = 'packages/nightfall/Instrument Sans';

  /// What draws the letters Instrument Sans has none for: the device's own
  /// fonts, before the engine looks for any font that has the letter.
  ///
  /// Android calls its text font `sans-serif`, and the engine's search there
  /// leaves that one out: Greek and Cyrillic came from the Chinese font, which
  /// has no `ά`, so the accent stood behind the letter. Linux knows the name
  /// too.
  ///
  /// The rest are Apple's. The engine's search there takes a letter in bold for
  /// a text of 500: a text stood in bold, or one letter of it did. Of a font
  /// that is named here it takes the weight that is nearest to 500: medium, or
  /// regular where the system has the font in regular and bold alone, as an
  /// iPhone has most of these.
  ///
  /// `.AppleSystemUIFont` is the system's text font, by the name under which the
  /// engine looks up a text that names none: Cyrillic, Greek and letters such as
  /// `ệ`. It has no letters of the scripts below it. Arabic's font isn't named:
  /// it would draw Urdu too, which has a font of its own.
  ///
  /// A name that a system doesn't know is passed over. Windows knows none and
  /// searches as before.
  ///
  /// A style that names them can't name a `package`: Flutter puts the package's
  /// name before each of these as well, and no font would be found.
  static const List<String> fallback = [
    'sans-serif',
    '.AppleSystemUIFont',
    'Noto Sans Kannada',
    'Kohinoor Devanagari',
    'Kohinoor Bangla',
    'Kohinoor Gujarati',
    'Mukta Mahee',
    'Tamil Sangam MN',
    'Malayalam Sangam MN',
    'Arial Hebrew',
  ];

  /// The device's own font with letters that are all as wide, for a code that a
  /// person types over (`NfCodeBox`): its name on Android and Linux, on Apple's
  /// systems and on Windows. The kit bundles none.
  static const List<String> monospace = ['monospace', 'Menlo', 'Consolas'];

  /// The weights that ship.
  static const Set<int> weights = {400, 500, 600, 700};

  static bool _licenceRegistered = false;

  /// Lists the SIL Open Font License on the app's licence page, under the name
  /// [family].
  ///
  /// A font that ships as an asset is not listed there the way a package's
  /// LICENSE file is, so the text that travels with it is registered by hand.
  /// [asset] is the key of that text in the bundle: an app's has the
  /// `packages/nightfall/` prefix, and a package's own test bundle holds it
  /// without one, though a key with the prefix resolves there too.
  ///
  /// Idempotent: only the first call registers, whatever [asset] a later call
  /// names. [LicenseRegistry] collects its entries lazily, when the licence page
  /// opens, so what is guarded is the registration itself; a second one would
  /// list the family twice.
  static void registerLicence({
    String asset = 'packages/nightfall/fonts/OFL.txt',
  }) {
    if (_licenceRegistered) return;
    _licenceRegistered = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const <String>[
        family,
      ], await rootBundle.loadString(asset));
    });
  }
}

/// The file of each weight in `fonts/`, in the order they load.
const List<String> _files = [
  'InstrumentSans-Regular.ttf',
  'InstrumentSans-Medium.ttf',
  'InstrumentSans-SemiBold.ttf',
  'InstrumentSans-Bold.ttf',
];

Future<void>? _fontsLoading;

/// Loads the four weights of Instrument Sans into the engine, under
/// [NfFonts.qualifiedFamily], and then registers the OFL
/// ([NfFonts.registerLicence]) at the key of the same [assetPrefix].
///
/// A built app need not call it: the engine registers the family from the
/// app's font manifest before Dart runs, so the first frame is typeset in it
/// already, and the app calls [NfFonts.registerLicence] alone (1C Ruling 32).
/// A test has no manifest of fonts, and calls it before it draws. Kit tests call
/// it with `assetPrefix: ''`: a package's own test bundle holds its assets under
/// `fonts/…`, without the `packages/nightfall/` an app's bundle adds, though a
/// key with that prefix resolves there too.
///
/// The first call does the work and every later call returns that call's
/// [Future], whatever its [assetPrefix], so a test run shares one load. If the
/// load fails, that call fails and registers no licence, and the next call
/// tries again, with its own [assetPrefix] for the faces and the licence (1C
/// Ruling 163).
Future<void> loadNfFonts({String assetPrefix = 'packages/nightfall/'}) =>
    _fontsLoading ??= _loadFonts(assetPrefix)
        .catchError((Object error, StackTrace stack) {
          // A failure is not kept: the next call loads again.
          _fontsLoading = null;
          Error.throwWithStackTrace(error, stack);
        });

Future<void> _loadFonts(String assetPrefix) async {
  // The four faces are read together, and every one's error is heard: a
  // FontLoader awaits its faces one by one, so after the first that failed the
  // errors of the others would go unheard. Each read is a future of its own
  // (`_read`): `Future.wait` drops the values of a `SynchronousFuture`, which a
  // test's bundle hands out.
  final faces = await Future.wait([
    for (final file in _files) _read('${assetPrefix}fonts/$file'),
  ]);
  final loader = FontLoader(NfFonts.qualifiedFamily);
  for (final face in faces) {
    loader.addFont(Future<ByteData>.value(face));
  }
  await loader.load();
  // Once the faces have loaded, and at this call's key: a load that fails
  // registers no licence, so the call that tries again registers its own,
  // read from where its faces were (1C Ruling 163).
  NfFonts.registerLicence(asset: '${assetPrefix}fonts/OFL.txt');
}

/// The bytes of the asset [key], as a future of its own.
Future<ByteData> _read(String key) async => rootBundle.load(key);
