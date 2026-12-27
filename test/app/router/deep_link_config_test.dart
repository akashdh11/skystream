// Task 1E-14: the Android and iOS side of `skystreamapp://open/<location>`,
// where no widget test can reach it. Task 1G-15 moved the rule for which link
// MainActivity passes on to AppLinks.kt and applied it to the running app's
// links too; what the rule does is AppLinksTest's, a JVM test under
// android/app/src/test.
//
// These are source guards, as test/core/android_platform_config_test.dart's are,
// and they are honest about it: they pin the text of the manifest, MainActivity
// and Info.plist, not the behaviour of a device. A text match is not proof that
// the resource compiler or Xcode agreed; the preview build and a link sent to a
// device are. Where a running app lands on a link is deep_link_test.dart's.
//
// Each guard reads the source without its comments, so that a line commented
// out no longer counts.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _manifest = 'android/app/src/main/AndroidManifest.xml';
const _mainActivity =
    'android/app/src/main/kotlin/dev/akash/cloudstream/MainActivity.kt';
const _appLinks =
    'android/app/src/main/kotlin/dev/akash/cloudstream/AppLinks.kt';
const _infoPlist = 'ios/Runner/Info.plist';

/// [path]'s XML (the manifest, the plist) without its `<!-- -->` comments.
String _xml(String path) =>
    File(path).readAsStringSync().replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

/// A string literal of Kotlin, on one line.
final _kotlinString = RegExp(r'"(?:\\.|[^"\\\n])*"');

/// A Kotlin source's code without its comments, MainActivity's unless [path]
/// names another. A string literal is kept whole, so the `//` of `"file://"`
/// does not start a comment.
///
/// A `const val` that holds a string literal is read as that literal wherever
/// the file uses it, so a guard reads a constant hoisted out of an expression
/// as the expression it was (backlog g32).
String _kotlin([String path = _mainActivity]) {
  final code = File(path).readAsStringSync().replaceAllMapped(
    RegExp('${_kotlinString.pattern}|//[^\\n]*|/\\*[\\s\\S]*?\\*/'),
    (match) => match[0]!.startsWith('"') ? match[0]! : '',
  );
  final constants = {
    for (final constant in RegExp(
      r'\bconst\s+val\s+(\w+)\s*(?::\s*String\s*)?=\s*'
      '(${_kotlinString.pattern})',
    ).allMatches(code))
      constant[1]!: constant[2]!,
  };
  var inlined = code;
  constants.forEach((name, literal) {
    inlined = inlined.replaceAll(RegExp('(?<![\\w.])$name\\b'), literal);
  });
  return inlined;
}

/// The body of the function in [code] whose declaration [signature] matches:
/// what lies between its braces, counted outside string literals. Returns the
/// signature's match too, for its groups.
(String, RegExpMatch) _body(String code, RegExp signature) {
  final declaration = signature.firstMatch(code);
  expect(declaration, isNotNull, reason: 'no declaration matches $signature');
  // Every string literal blanked, so that a brace inside one is not counted.
  final masked = code.replaceAllMapped(
    _kotlinString,
    (match) => '"${' ' * (match[0]!.length - 2)}"',
  );
  final open = masked.indexOf('{', declaration!.end);
  var depth = 0;
  for (var i = open; i >= 0 && i < masked.length; i++) {
    if (masked[i] == '{') depth++;
    if (masked[i] == '}' && --depth == 0) {
      return (code.substring(open + 1, i), declaration);
    }
  }
  fail('the function that $signature declares has no body');
}

/// [text] with every run of white space removed, to compare code by what it
/// says and not by how it is wrapped.
String _squashed(String text) => text.replaceAll(RegExp(r'\s+'), '');

void main() {
  test('Android and iOS register skystreamapp://open', () {
    expect(
      _xml(_manifest),
      allOf(
        contains('android:scheme="skystreamapp"'),
        contains('android:host="open"'),
      ),
    );
    expect(_kotlin(), contains('.handleDeeplinking(true)'));
    expect(
      _xml(_infoPlist),
      allOf(
        contains('<string>skystreamapp</string>'),
        contains('<key>FlutterDeepLinkingEnabled</key>'),
      ),
    );
  });

  // Beyond the one above. Each test pins a clause it leaves unchecked.
  test('the intent filter is MainActivity\'s, and a browser or another app '
      'can reach it', () {
    final activity = RegExp(
      r'<activity\b[^>]*android:name="\.MainActivity"[^>]*>(.*?)</activity>',
      dotAll: true,
    ).firstMatch(_xml(_manifest));
    expect(activity, isNotNull, reason: '.MainActivity is not in the manifest');
    final links = [
      for (final filter in RegExp(
        r'<intent-filter>(.*?)</intent-filter>',
        dotAll: true,
      ).allMatches(activity!.group(1)!))
        if (filter.group(1)!.contains('skystreamapp')) filter.group(1)!,
    ];
    expect(
      links,
      hasLength(1),
      reason: '.MainActivity needs one intent filter for skystreamapp',
    );
    final link = links.single;
    expect(
      link,
      allOf(
        contains('android:name="android.intent.action.VIEW"'),
        // startActivity gives an implicit intent this category; a filter
        // without it never matches.
        contains('android:name="android.intent.category.DEFAULT"'),
        // A link in a browser or another app is sent with this one.
        contains('android:name="android.intent.category.BROWSABLE"'),
      ),
    );
    // The scheme and the host in one <data>, in either order.
    expect(
      RegExp(r'<data\b[^>]*>').allMatches(link).map((match) => match[0]!),
      contains(
        allOf(
          contains('android:scheme="skystreamapp"'),
          contains('android:host="open"'),
        ),
      ),
      reason: 'a <data> with both the scheme and the host',
    );
  });

  test('a link that starts the app is the fragment\'s initial route, and only '
      'our own link', () {
    // The embedding reads the intent for the initial route only when the
    // fragment has none, and its builder gives it "/" by itself: with
    // handleDeeplinking alone, a link reaches a running app and a cold start
    // drops it (seen on a device, 1E-14). Whatever the intent carries is not
    // passed on: go_router's constructor throws on a link that does not parse
    // (1E Ruling 55), so the scheme and the authority are compared whole, in
    // AppLinks.ownLink (1G-15). What the rule does at its edges is AppLinksTest's.
    expect(
      _squashed(_kotlin()),
      contains(
        _squashed('.initialRoute(AppLinks.ownLink(intent?.data) ?: "/")'),
      ),
    );
    expect(
      _squashed(_kotlin(_appLinks)),
      contains(
        _squashed(
          'fun ownLink(data: Uri?): String? = '
          'data?.takeIf { it.scheme == "skystreamapp" && '
          'it.authority.equals("open", ignoreCase = true) }?.toString()',
        ),
      ),
    );
  });

  test('withOwnLinkOnly leaves an intent with no link or our own as it is, and '
      'takes any other link off a copy that keeps the type', () {
    // Its three statements, whatever its parameter and its local are called.
    // An intent returned as it came, setData(null), which clears the type too,
    // or the test turned round each fails here (backlog g32).
    final (body, declaration) = _body(
      _kotlin(_appLinks),
      RegExp(r'fun\s+withOwnLinkOnly\(\s*(\w+)\s*:\s*Intent\s*\)\s*:\s*Intent'),
    );
    final intent = RegExp.escape(declaration[1]!);
    expect(
      body,
      matches(
        RegExp(
          '^\\s*val\\s+(\\w+)\\s*=\\s*$intent\\.data\\s*\\?:\\s*return\\s+$intent\\s+'
          'if\\s*\\(\\s*ownLink\\(\\s*\\1\\s*\\)\\s*!=\\s*null\\s*\\)\\s*'
          'return\\s+$intent\\s+'
          'return\\s+Intent\\(\\s*$intent\\s*\\)\\s*\\.setDataAndType\\(\\s*null\\s*,'
          '\\s*$intent\\.type\\s*\\)\\s*\$',
        ),
      ),
    );
  });

  test('a link that reaches the running app is only our own link', () {
    // An explicit intent skips the manifest's filter, and the engine pushes an
    // intent's data to the router, which replaces the stack and, over a
    // playing video, closes the player (1G-15). Both the superclass and the
    // fragment get the guarded intent, which keeps the action and extras the
    // plugins read; the fragment through LinksInTime, which keeps a link until
    // Dart has shown a frame. The guarded one is found by its name, whatever it is
    // called, and other lines may come between (backlog g32).
    final (body, declaration) = _body(
      _kotlin(),
      RegExp(r'override\s+fun\s+onNewIntent\(\s*(\w+)\s*:\s*Intent\s*\)'),
    );
    final intent = RegExp.escape(declaration[1]!);
    expect(
      body,
      matches(
        RegExp(
          'val\\s+(\\w+)\\s*=\\s*AppLinks\\.withOwnLinkOnly\\(\\s*'
          'AppLinks\\.withoutDownloaderTap\\(\\s*$intent\\s*\\)\\s*\\)'
          r'[\s\S]*\bsuper\.onNewIntent\(\s*\1\s*\)'
          r'[\s\S]*\blinks\.onNewIntent\(\s*\1\s*\)',
        ),
      ),
    );
    expect(
      body,
      isNot(contains(RegExp('onNewIntent\\(\\s*$intent\\s*\\)'))),
      reason: 'the intent as it came is handed to neither',
    );
    expect(
      _squashed(_kotlin()),
      contains('links=LinksInTime{flutterFragment?.onNewIntent(it)}'),
    );
    final (shown, _) = _body(
      _kotlin(),
      RegExp(r'override\s+fun\s+onFlutterUiDisplayed\(\s*\)'),
    );
    expect(shown, contains('links.onFlutterUiDisplayed()'));
  });

  test('no start of the app is a tap on a notification of the downloader', () {
    // Its plugin reads the activity's own intent as soon as it is attached,
    // which `super.onCreate` can already do (plan 5B, R23).
    final (body, _) = _body(
      _kotlin(),
      RegExp(r'override\s+fun\s+onCreate\(\s*\w+\s*:[^)]*\)'),
    );
    expect(
      body,
      matches(
        RegExp(
          r'\bintent\s*=\s*AppLinks\.withoutFollowedLink\(\s*'
          r'AppLinks\.withoutDownloaderTap\(\s*it\s*\)\s*\)'
          r'[\s\S]*\bsuper\.onCreate\(',
        ),
      ),
    );
  });

  test('iOS opens the scheme, and deep linking is on, not just named', () {
    final plist = _xml(_infoPlist);
    expect(
      plist,
      matches(
        RegExp(
          r'<key>CFBundleURLSchemes</key>\s*<array>\s*'
          r'<string>skystreamapp</string>',
        ),
      ),
    );
    expect(
      plist,
      matches(RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<true/>')),
    );
  });
}
