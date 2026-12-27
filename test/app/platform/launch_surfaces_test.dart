// The launch surfaces: what the user sees before Flutter draws its first frame.
// SkyStream is dark only, so each one is black, and a phone set to light mode
// must not flash white first.
//
// Source guards, as android_platform_config_test.dart is for the manifest and
// the themes: they pin the text of the resources and the storyboard, not what a
// device draws, so the Android 12+ splash is also looked at on a phone in light
// mode. They read what the build reads. Comments are dropped before anything is
// checked, so a commented-out item or style counts as absent. And the folders
// of res/ are listed, not named, so a variant added later is held to the same
// rules as the ones there today.

import 'dart:convert' show utf8;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _res = 'android/app/src/main/res';
const _manifest = 'android/app/src/main/AndroidManifest.xml';
const _storyboard = 'ios/Runner/Base.lproj/LaunchScreen.storyboard';
const _black = '@android:color/black';
const _launchBackground = '@drawable/launch_background';

void main() {
  test('Android launches on black in light and dark mode', () {
    // The layer list is what LaunchTheme shows: one layer, black.
    final backgrounds = [
      for (final folder in _folders('drawable'))
        if (File('$_res/$folder/launch_background.xml').existsSync())
          '$_res/$folder/launch_background.xml',
    ];
    expect(
      backgrounds,
      isNotEmpty,
      reason:
          '$_res/drawable*/launch_background.xml: LaunchTheme has no layer '
          'list to show',
    );
    for (final path in backgrounds) {
      final layers = _read(path)
          .below('item')
          .map((item) => item.attributes['android:drawable'])
          .nonNulls
          .toList();
      expect(
        layers,
        [_black],
        reason:
            '$path: the layer list has exactly one '
            '<item android:drawable=...>, and it is $_black',
      );
    }

    // LaunchTheme's window background is the only link from the window to that
    // layer list, and on Android 7 to 11 (API 24 to 30), which is the TV sticks
    // and most phones before Android 12, it is all that shows at launch.
    final launchThemes = _definitions('LaunchTheme');
    for (final folder in ['values', 'values-night']) {
      expect(
        _foldersOf(launchThemes),
        contains(folder),
        reason:
            '$_res/$folder: LaunchTheme is not defined (a style in a comment '
            'is not)',
      );
    }
    for (final theme in launchThemes) {
      expect(
        _sets(theme.element, 'android:windowBackground'),
        [_launchBackground],
        reason:
            "${theme.path}: LaunchTheme's window background is one item, "
            '$_launchBackground, the black layer list',
      );
    }

    // NormalTheme is the window behind the app, and behind Flutter's first
    // frame, once the launch screen is gone.
    final normalThemes = _definitions('NormalTheme');
    for (final folder in ['values', 'values-night']) {
      expect(
        _foldersOf(normalThemes),
        contains(folder),
        reason:
            '$_res/$folder: NormalTheme is not defined (a style in a comment '
            'is not)',
      );
    }
    for (final theme in normalThemes) {
      expect(
        _sets(theme.element, 'android:windowBackground'),
        [_black],
        reason:
            "${theme.path}: NormalTheme's window background is one item, "
            '$_black',
      );
    }
  });

  test('Android shows the app behind the status bar, not the colour of the '
      'theme', () {
    // Up to Android 14 the bar is a band of its own, and MaterialComponents
    // paints it with colorPrimaryVariant, which is purple.
    for (final theme in [
      ..._definitions('LaunchTheme'),
      ..._definitions('NormalTheme'),
    ]) {
      expect(
        _sets(theme.element, 'android:statusBarColor'),
        ['@android:color/transparent'],
        reason:
            '${theme.path}: a theme in a qualified folder replaces the base '
            'one, so each sets a see-through android:statusBarColor',
      );
    }
  });

  test('the Android 12+ splash is black in light and dark mode', () {
    _checkSplash(_res);
  });

  test('the manifest starts MainActivity on LaunchTheme and hands it '
      'NormalTheme', () {
    final activities = _read(_manifest)
        .below('activity', {'android:name': '.MainActivity'});
    expect(
      activities,
      hasLength(1),
      reason: '$_manifest: one <activity android:name=".MainActivity">',
    );
    final activity = activities.single;
    expect(
      activity.attributes['android:theme'],
      '@style/LaunchTheme',
      reason:
          '$_manifest: MainActivity starts on @style/LaunchTheme, the black '
          'launch theme',
    );
    final normal = activity
        .childrenOf('meta-data', {
          'android:name': 'io.flutter.embedding.android.NormalTheme',
        })
        .map((meta) => meta.attributes['android:resource'])
        .toList();
    expect(
      normal,
      ['@style/NormalTheme'],
      reason:
          '$_manifest: MainActivity names @style/NormalTheme, which '
          'MainActivity.switchLaunchThemeForNormalTheme sets once the launch '
          'screen is up',
    );
  });

  test('iOS launches on black', () {
    final views = _read(_storyboard).below('view', {'key': 'view'});
    expect(
      views,
      hasLength(1),
      reason:
          "$_storyboard: one <view key=\"view\">, the launch screen's own view",
    );
    final colors = views.single.childrenOf('color', {'key': 'backgroundColor'});
    expect(
      colors,
      hasLength(1),
      reason: "$_storyboard: the launch screen's view sets one backgroundColor",
    );
    final color = colors.single.attributes;
    double? channel(String name) => double.tryParse(color[name] ?? '');
    // Interface Builder writes black as red, green and blue, or as one grey.
    final rgb = [channel('red'), channel('green'), channel('blue')];
    final black =
        channel('alpha') == 1.0 &&
        (rgb.every((value) => value == 0.0) || channel('white') == 0.0);
    expect(
      black,
      isTrue,
      reason:
          "$_storyboard: the launch screen's backgroundColor is opaque black "
          '(red, green and blue 0, or white 0, and alpha 1), not $color',
    );
  });

  test('the start-up platform helpers live under lib/app/platform', () {
    for (final path in [
      'lib/app/platform/linux_wakelock.dart',
      'lib/app/platform/android_text_editing.dart',
    ]) {
      expect(
        File(path).existsSync(),
        isTrue,
        reason: '$path: the start-up helper lives under lib/app/platform',
      );
    }
    for (final path in [
      'lib/core/utils/linux_wakelock.dart',
      'lib/shared/focus/android_text_editing.dart',
    ]) {
      expect(
        File(path).existsSync(),
        isFalse,
        reason: '$path: the start-up helper moved to lib/app/platform',
      );
    }
  });

  test('the reader drops comments and reads what is left', () {
    final xml = _parse('''
<?xml version="1.0" encoding="utf-8"?>
<resources>
  <!-- <style name="Gone" parent="P"> </style> -->
  <style parent='P' name="Kept">
    <!-- <item name="a">no</item> -->
    <item
        name="a"
    >
      yes
    </item>
    <item name="b"/>
    <item name="c" other="x > y">z</item>
  </style>
</resources>
''');
    final styles = xml.below('style');
    expect(
      [for (final style in styles) style.attributes['name']],
      ['Kept'],
      reason: 'a commented-out style is not read',
    );
    final style = styles.single;
    expect(style.attributes['parent'], 'P', reason: 'single quotes are read');
    expect(_sets(style, 'a'), [
      'yes',
    ], reason: 'a commented-out item is not read, and what is read is trimmed');
    expect(_sets(style, 'b'), [''], reason: 'a self-closing item has no value');
    expect(_sets(style, 'c'), ['z'], reason: 'a > inside a value is no tag');
  });

  // Backlog g22: the guard over fixtures, each a res folder that the real
  // one's rules pass, with one thing added.
  group('the splash rules, over a fixture', () {
    test('pass the fixture as it is', () {
      _checkSplash(_fixtureRes());
    });

    test('hold a LaunchTheme in any qualified folder to the splash: a '
        'values-television one with no splash item fails', () {
      final res = _fixtureRes();
      _write(res, 'values-television/styles.xml', _launchTheme());
      expect(
        () => _checkSplash(res),
        _failsWith('values-television/styles.xml: the system splash'),
      );
    });

    test('hold a LaunchTheme in any qualified folder to its base parent: a '
        'values-sw600dp one with another parent fails', () {
      final res = _fixtureRes();
      _write(
        res,
        'values-sw600dp/styles.xml',
        _launchTheme(parent: 'Theme.Other', splash: true),
      );
      expect(
        () => _checkSplash(res),
        _failsWith('values-sw600dp/styles.xml: LaunchTheme has the parent'),
      );
    });

    test("hold a night folder's LaunchTheme to values-night's parent, and "
        "any other's to values's", () {
      final res = _fixtureRes(nightParent: 'Theme.Night');
      _write(
        res,
        'values-night-television/styles.xml',
        _launchTheme(parent: 'Theme.Night', splash: true),
      );
      _write(res, 'values-television/styles.xml', _launchTheme(splash: true));
      _checkSplash(res);
      _write(
        res,
        'values-night-sw600dp/styles.xml',
        _launchTheme(splash: true),
      );
      expect(
        () => _checkSplash(res),
        _failsWith(
          'values-night-sw600dp/styles.xml: LaunchTheme has the parent',
        ),
      );
    });

    test('read a file that is not UTF-8 without failing', () {
      final res = _fixtureRes();
      File('$res/values/junk.xml').writeAsBytesSync([
        0x3C, 0xFF, 0xFE, 0x00, 0xC3, 0x28, 0x3E, //
      ]);
      _checkSplash(res);
    });

    test('skip a file whose name starts with a dot, as aapt2 does', () {
      final res = _fixtureRes();
      _write(res, 'values-v31/.styles.xml', _launchTheme());
      _checkSplash(res);
      expect([
        for (final theme in _definitions('LaunchTheme', res)) theme.path,
      ], isNot(contains(endsWith('/.styles.xml'))));
    });
  });
}

// ---------------------------------------------------------------------------
// The rules

/// The Android 12+ splash rules, over the res folder at [res]: the real one,
/// or a fixture's.
void _checkSplash(String res) {
  // The system splash takes its background from this attribute, or from the
  // window background only when that is a single colour, which a layer list
  // is not. A style in a qualified folder replaces the base one, so each of
  // these repeats it, and night outranks the API level, so Dark Mode needs
  // its own.
  //
  // The rules hold for every LaunchTheme outside values and values-night, not
  // only the API-level ones: a values-television or values-sw600dp one beats
  // values-v31 on a device it matches, a TV included, and with no splash item
  // brings the white splash back (backlog g22).
  final launchThemes = _definitions('LaunchTheme', res);
  for (final folder in ['values-v31', 'values-night-v31']) {
    expect(
      _foldersOf(launchThemes),
      contains(folder),
      reason:
          '$res/$folder: LaunchTheme is not defined (a style in a comment '
          'is not), so the Android 12+ splash is the system default there',
    );
  }
  for (final theme in launchThemes) {
    if (theme.folder == 'values' || theme.folder == 'values-night') continue;
    expect(
      _sets(theme.element, 'android:windowSplashScreenBackground'),
      [_black],
      reason:
          '${theme.path}: the system splash takes its background from one '
          'item, $_black',
    );
    // What it replaces: values-night's for a night folder, values's for any
    // other.
    final baseFolder = theme.folder.split('-').contains('night')
        ? 'values-night'
        : 'values';
    final base = launchThemes.where((other) => other.folder == baseFolder);
    expect(
      base,
      hasLength(1),
      reason:
          '$res/$baseFolder: LaunchTheme is not defined, so ${theme.path} '
          'has nothing to repeat',
    );
    expect(
      theme.element.attributes['parent'],
      base.single.element.attributes['parent'],
      reason:
          '${theme.path}: LaunchTheme has the parent of '
          "$res/$baseFolder's, as the base one is replaced, not added to",
    );
  }
}

// ---------------------------------------------------------------------------
// Reading the resources

/// The folders of res/ named [kind], or [kind] and its qualifiers, such as
/// `values-night-v31`, found by listing res/.
List<String> _folders(String kind, [String res = _res]) {
  final dir = Directory(res);
  expect(dir.existsSync(), isTrue, reason: '$res is missing');
  return [
    for (final entity in dir.listSync())
      if (entity is Directory &&
          RegExp('^$kind(-.+)?\$').hasMatch(p.basename(entity.path)))
        p.basename(entity.path),
  ]..sort();
}

/// The XML files of res/[folder], by path. A name that starts with a dot is
/// left out, as aapt2 leaves it out of the build.
List<String> _xmlFiles(String folder, [String res = _res]) => [
  for (final entity in Directory('$res/$folder').listSync())
    if (entity is File &&
        entity.path.endsWith('.xml') &&
        !p.basename(entity.path).startsWith('.'))
      '$res/$folder/${p.basename(entity.path)}',
]..sort();

/// One `<style name="...">` of res/values*/, and where it is.
typedef _Style = ({String folder, String path, _Element element});

/// Every definition of the style [name] in any XML file of any res/values*
/// folder, whatever the file is called.
List<_Style> _definitions(String name, [String res = _res]) => [
  for (final folder in _folders('values', res))
    for (final path in _xmlFiles(folder, res))
      for (final style in _read(path).below('style', {'name': name}))
        (folder: folder, path: path, element: style),
];

/// The folders that [styles] are defined in.
List<String> _foldersOf(List<_Style> styles) => [
  for (final style in styles) style.folder,
];

/// What [style] sets [attribute] to: the value of each `<item>` that sets it.
List<String> _sets(_Element style, String attribute) => [
  for (final item in style.childrenOf('item', {'name': attribute})) item.text,
];

/// The file at [path], which must exist, read by [_parse]. Bytes that are not
/// UTF-8 are read as U+FFFD, so a binary file reads as text with no tags in it
/// rather than stopping the guard.
_Element _read(String path) {
  final file = File(path);
  expect(file.existsSync(), isTrue, reason: '$path is missing');
  return _parse(utf8.decode(file.readAsBytesSync(), allowMalformed: true));
}

/// One element of an XML file: the little of XML these files use.
class _Element {
  _Element(this.name, this.attributes);

  final String name;
  final Map<String, String> attributes;
  final List<_Element> children = [];
  final StringBuffer _text = StringBuffer();

  /// What is written directly inside the element, without its margins.
  String get text => _text.toString().trim();

  bool _matches(String name, Map<String, String> attributes) =>
      this.name == name &&
      attributes.entries.every((a) => this.attributes[a.key] == a.value);

  /// The children called [name] that have these [attributes].
  List<_Element> childrenOf(
    String name, [
    Map<String, String> attributes = const {},
  ]) => [
    for (final child in children)
      if (child._matches(name, attributes)) child,
  ];

  /// The elements below this one called [name] that have these [attributes],
  /// in file order.
  List<_Element> below(
    String name, [
    Map<String, String> attributes = const {},
  ]) => [
    for (final child in children) ...[
      if (child._matches(name, attributes)) child,
      ...child.below(name, attributes),
    ],
  ];
}

final _comment = RegExp(r'<!--[\s\S]*?-->');
// A tag: a slash if it closes, its name, its attributes, a slash if it closes
// itself. The attributes are read quote by quote, so a > inside a value is
// no end of tag.
final _tag = RegExp(
  r'''<(/?)([\w:.-]+)((?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*(/?)>''',
);
final _attribute = RegExp(r'''([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');

/// [source] as the build reads it: without its comments, as a tree.
_Element _parse(String source) {
  final text = source.replaceAll(_comment, '');
  final root = _Element('', {});
  final open = [root];
  var last = 0;
  for (final tag in _tag.allMatches(text)) {
    open.last._text.write(text.substring(last, tag.start));
    last = tag.end;
    final name = tag[2]!;
    if (tag[1] == '/') {
      final at = open.lastIndexWhere((element) => element.name == name);
      if (at > 0) open.removeRange(at, open.length);
      continue;
    }
    final element = _Element(name, {
      for (final a in _attribute.allMatches(tag[3]!)) a[1]!: a[2] ?? a[3]!,
    });
    open.last.children.add(element);
    if (tag[4] != '/') open.add(element);
  }
  return root;
}

// ---------------------------------------------------------------------------
// Fixtures

const _parent = 'Theme.MaterialComponents.DayNight.NoActionBar';

/// A res folder that passes the splash rules, in a temporary folder that the
/// test deletes when it ends: LaunchTheme in values and values-night with the
/// black layer list, and in values-v31 and values-night-v31 with the black
/// splash too.
///
/// The night folders' LaunchTheme has [nightParent] for its parent.
String _fixtureRes({String nightParent = _parent}) {
  final dir = Directory.systemTemp.createTempSync('launch_surfaces_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final res = dir.path;
  _write(res, 'values/styles.xml', _launchTheme());
  _write(res, 'values-night/styles.xml', _launchTheme(parent: nightParent));
  _write(res, 'values-v31/styles.xml', _launchTheme(splash: true));
  _write(
    res,
    'values-night-v31/styles.xml',
    _launchTheme(parent: nightParent, splash: true),
  );
  return res;
}

/// Writes [text] to [path] under [res], making its folder.
void _write(String res, String path, String text) => File('$res/$path')
  ..parent.createSync(recursive: true)
  ..writeAsStringSync(text);

/// A resources file that defines LaunchTheme over [parent], on the black layer
/// list, with the black splash when [splash].
String _launchTheme({String parent = _parent, bool splash = false}) =>
    '''
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="$parent">
        <item name="android:windowBackground">$_launchBackground</item>
${splash ? '        <item name="android:windowSplashScreenBackground">$_black</item>\n' : ''}    </style>
</resources>
''';

/// A matcher for a rule that fails, with a reason that contains [text].
Matcher _failsWith(String text) => throwsA(
  isA<TestFailure>().having((e) => e.message, 'message', contains(text)),
);
