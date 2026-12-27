// The parts of the Android app that live in XML and Kotlin, where no widget
// test can reach them.
//
// These are source guards, and they are honest about it: they pin the text of
// the manifest, the two themes, the backup rules and MainActivity, not the
// behaviour of a device, and a text match is not proof that the resource
// compiler agreed.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show newerRoots;

const String _manifest = 'android/app/src/main/AndroidManifest.xml';
const String _lightStyles = 'android/app/src/main/res/values/styles.xml';
const String _darkStyles = 'android/app/src/main/res/values-night/styles.xml';
const String _backupRules = 'android/app/src/main/res/xml/backup_rules.xml';
const String _extractionRules =
    'android/app/src/main/res/xml/data_extraction_rules.xml';
const String _mainActivity =
    'android/app/src/main/kotlin/dev/akash/cloudstream/MainActivity.kt';

String _read(String path) {
  final File file = File(path);
  expect(file.existsSync(), isTrue, reason: '$path is missing');
  return file.readAsStringSync();
}

/// The body of `<style name="NormalTheme" ...>` in [source].
String _normalTheme(String source) {
  final int start = source.indexOf('<style name="NormalTheme"');
  expect(start, isNonNegative, reason: 'NormalTheme not found');
  final int end = source.indexOf('</style>', start);
  expect(end, greaterThan(start), reason: 'NormalTheme not closed');
  return source.substring(start, end);
}

void main() {
  test('Android 7 trusts the same newer roots as Dart does', () {
    const root = '            <certificates src="@raw/lets_encrypt_roots" />\n';
    String rules(String folder) =>
        _read('android/app/src/main/res/$folder/network_security_config.xml')
            .replaceAll(RegExp(r'\s*<!--.*?-->', dotAll: true), '');
    final base = rules('xml').split('</base-config>').first;
    expect(base, contains('<certificates src="system" />'));
    expect(base, contains(root));
    // From Android 8 on the system's own list has the last word. The rest is the same.
    expect(rules('xml-v26'), rules('xml').replaceFirst(root, ''));
    expect(
      _read('android/app/src/main/res/raw/lets_encrypt_roots.pem'),
      newerRoots.values.join(),
    );
    // Each isolate that uses the network has a list of its own.
    for (final isolate in [
      'lib/app/bootstrap/bootstrap.dart',
      'lib/features/player/data/proxy/proxy_isolate.dart',
      'packages/sky_downloads/lib/src/isolate_executor.dart',
    ]) {
      expect(_read(isolate), contains('  trustNewerRoots();\n'));
    }
  });

  group('display cutout', () {
    test('light and dark NormalTheme agree about the cutout', () {
      const String attribute = 'android:windowLayoutInDisplayCutoutMode';

      final String light = _normalTheme(_read(_lightStyles));
      final String dark = _normalTheme(_read(_darkStyles));

      expect(
        light,
        contains(attribute),
        reason: 'the light theme is the one that was already right',
      );
      expect(
        dark,
        contains(attribute),
        reason:
            'without it, fullscreen video on a notched or punch-hole phone is '
            'letterboxed away from the cutout in dark mode and not in light '
            'mode — the same phone, the same film, two different pictures',
      );
      expect(
        RegExp('$attribute">([a-zA-Z]+)<').firstMatch(dark)?.group(1),
        RegExp('$attribute">([a-zA-Z]+)<').firstMatch(light)?.group(1),
        reason: 'and they must agree on the value, not merely both set it',
      );
    });
  });

  group('data at rest', () {
    test('the application declares both backup rule files', () {
      final String manifest = _read(_manifest);
      expect(
        manifest,
        contains('android:fullBackupContent="@xml/backup_rules"'),
      );
      expect(
        manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
    });

    test('secure storage is excluded from backup and device transfer', () {
      // The values file holds the credential ciphertext; the key file holds
      // the AES key wrapped by an Android Keystore key that never leaves the
      // device, so a restored copy is undecryptable and produces a silent
      // signed-out state on the new handset.
      const List<String> prefsFiles = <String>[
        'FlutterSecureStorage.xml',
        'FlutterSecureStorage.xml.bak',
        'FlutterSecureKeyStorage.xml',
        'FlutterSecureKeyStorage.xml.bak',
      ];

      final String legacy = _read(_backupRules);
      for (final String prefs in prefsFiles) {
        expect(
          legacy,
          contains('<exclude domain="sharedpref" path="$prefs" />'),
          reason: 'Android 11 and below back up $prefs without this',
        );
      }

      final String modern = _read(_extractionRules);
      for (final String section in <String>[
        'cloud-backup',
        'device-transfer',
      ]) {
        final int start = modern.indexOf('<$section>');
        final int end = modern.indexOf('</$section>');
        expect(start, isNonNegative, reason: '<$section> missing');
        expect(end, greaterThan(start));
        final String body = modern.substring(start, end);
        for (final String prefs in prefsFiles) {
          expect(
            body,
            contains('<exclude domain="sharedpref" path="$prefs" />'),
            reason: '$prefs is still carried by $section',
          );
        }
      }
    });
  });

  group('the picture-in-picture media control receiver', () {
    test('is registered not-exported, under a namespaced action', () {
      final String source = _read(_mainActivity);

      expect(
        source,
        contains('ContextCompat.RECEIVER_NOT_EXPORTED'),
        reason:
            'an exported receiver lets any app on the device pause, resume or '
            'seek the film the user is watching',
      );
      expect(
        source,
        isNot(contains('RECEIVER_EXPORTED')),
        reason: 'RECEIVER_NOT_EXPORTED is a distinct constant; both is neither',
      );
      expect(
        source,
        contains('ACTION_MEDIA_CONTROL = "dev.akash.skystream.MEDIA_CONTROL"'),
        reason:
            'a bare "media_control" action is a name any other app can guess '
            'and, on Android 12 and below, send',
      );
    });

    test('no component other than the launcher activity is exported', () {
      final String manifest = _read(_manifest);

      // Every exported="true" in the file, with the tag it sits in.
      final Iterable<String> exported = RegExp(
        r'<(activity|service|receiver|provider)\b[^>]*?'
        r'android:exported="true"',
        dotAll: true,
      ).allMatches(manifest).map((RegExpMatch m) => m.group(0)!);

      expect(
        exported.length,
        1,
        reason:
            'exactly one component is reachable from outside the app: '
            'MainActivity, which has to be, because it is the launcher. '
            'Found: $exported',
      );
      expect(exported.single, contains('.MainActivity'));
    });
  });

  group("the notification of the downloads", () {
    const notice =
        'android/app/src/main/kotlin/dev/akash/cloudstream/downloads/'
        'DownloadNotice.kt';

    test('takes its icon by a name that the manifest has', () {
      final key = RegExp('ICON = "([^"]+)"')
          .firstMatch(_read(notice))
          ?.group(1);
      expect(key, isNotNull);
      expect(_read(_manifest), contains('android:name="$key"'));
    });

    test("has a channel with a name in the app's three languages", () {
      for (final (folder, name) in const [
        ('values', 'Downloads'),
        ('values-hi', 'डाउनलोड'),
        ('values-kn', 'ಡೌನ್‌ಲೋಡ್‌ಗಳು'),
      ]) {
        expect(
          _read('android/app/src/main/res/$folder/strings.xml'),
          contains('<string name="downloads_channel">$name</string>'),
        );
      }
    });
  });

  group('the notification while another player plays a torrent', () {
    const package = 'packages/flutter_torrent_server/android/src/main';

    test('has the icon that the manifest names', () {
      // The package falls back on one of Android's icons when the two part,
      // and nothing else would tell.
      final key = RegExp('ICON_KEY = "([^"]+)"')
          .firstMatch(
            _read(
              '$package/kotlin/com/example/flutter_torrent_server/'
              'ExternalPlayerService.kt',
            ),
          )
          ?.group(1);
      expect(key, isNotNull);
      final icon = RegExp(
        '<meta-data\\s+android:name="${RegExp.escape(key!)}"\\s+'
        'android:resource="@drawable/(\\w+)"',
      ).firstMatch(_read(_manifest))?.group(1);
      expect(icon, isNotNull, reason: 'the manifest has no icon for $key');
      _read('android/app/src/main/res/drawable/$icon.xml');
    });

    test('belongs to a service of a type that the app may run', () {
      final service = RegExp(r'<service\b[^>]*ExternalPlayerService[^>]*>')
          .firstMatch(_read('$package/AndroidManifest.xml'))
          ?.group(0);
      expect(service, contains('android:foregroundServiceType="dataSync"'));
      expect(service, contains('android:exported="false"'));
      expect(
        _read(_manifest),
        allOf(
          contains('"android.permission.FOREGROUND_SERVICE"'),
          contains('"android.permission.FOREGROUND_SERVICE_DATA_SYNC"'),
        ),
      );
    });
  });

  test(
    'WorkManagerStart starts WorkManager, whose own starter would end the app '
    'on a device without room (plan 7A)',
    () {
      final String manifest = _read(_manifest);
      expect(
        manifest,
        matches(
          RegExp(
            r'"androidx\.work\.WorkManagerInitializer"\s+tools:node="remove"',
          ),
        ),
      );
      expect(
        manifest,
        matches(
          RegExp(
            r'"dev\.akash\.skystream\.WorkManagerStart"\s+'
            r'android:value="androidx\.startup"',
          ),
        ),
      );
    },
  );

  test('a controller that joins and a screen that turns to HDR keep the film', () {
    // What isn't named here builds the activity anew, and the player's page is
    // gone with it: a gamepad or a remote is a change of `navigation`, a
    // television with a touch device one of `touchscreen`, and a screen that
    // shows HDR from now on one of `colorMode`.
    final changes = RegExp('android:configChanges="([^"]*)"')
        .allMatches(_read(_manifest))
        .map((match) => match.group(1)!.split('|'));
    expect(changes, isNotEmpty);
    expect(
      changes.first,
      containsAll(<String>[
        'colorMode',
        'keyboard',
        'keyboardHidden',
        'navigation',
        'touchscreen',
        'orientation',
        'screenSize',
      ]),
    );
  });

  group('the leave to save downloads (plan 5B, R13)', () {
    test('Android 10 may write into the shared storage by path', () {
      // Without the first, Android 10 refuses every path there even to an app
      // with the storage permission; without the second, that permission can't
      // be given (phase-5/research/5-older-android.md).
      final String manifest = _read(_manifest);
      expect(manifest, contains('android:requestLegacyExternalStorage="true"'));
      expect(
        RegExp(r'WRITE_EXTERNAL_STORAGE"\s+android:maxSdkVersion="(\d+)"')
            .firstMatch(manifest)
            ?.group(1),
        '29',
      );
    });

    test('Android 11 and later can ask for all files', () {
      expect(
        _read(_manifest),
        contains('android.permission.MANAGE_EXTERNAL_STORAGE'),
      );
    });

    test('MainActivity answers on the channel for the storage', () {
      expect(
        _read(_mainActivity),
        contains('DeviceStorage.register(messenger, packageManager)'),
      );
    });

    test("and on the one that takes away what v2's downloader left", () {
      expect(
        _read(_mainActivity),
        contains('V2Downloader.register(messenger, applicationContext)'),
      );
    });
  });

  test('an app for Android 17 has to ask for the home network', () {
    final target = int.parse(
      RegExp(r'extra\["projectTargetSdk"\] = (\d+)')
          .firstMatch(_read('android/build.gradle.kts'))![1]!,
    );
    if (target >= 37) {
      expect(
        _read(_manifest),
        contains('android.permission.ACCESS_LOCAL_NETWORK'),
        reason:
            'Android 17 keeps such an app from every server at home, with '
            'nothing but a time-out to see',
      );
    }
  });

  group('Flutter inside its fragment', () {
    test('is opaque, so pages shown through hybrid composition are seen', () {
      // A FlutterFragment is transparent by default, which puts Flutter's
      // surface above the whole window: challenge_browser's page, shown in
      // the check and sign-in sheets through hybrid composition, was drawn
      // beneath it and never seen. FlutterFragmentActivity builds it opaque.
      final String source = _read(_mainActivity);
      expect(source, contains('.renderMode(RenderMode.surface)'));
      expect(source, contains('.transparencyMode(TransparencyMode.opaque)'));
    });
  });

  group('picture-in-picture window shape', () {
    test('MainActivity shapes the window from the video size', () {
      // A source guard, not a behavioural one: the aspect ratio only exists on
      // a device. The Dart half is pinned by player_platform_service_test;
      // this is the other end of the same wire, where arguments that arrive
      // and are then dropped would still look green.
      final String source = _read(_mainActivity);

      expect(source, contains('builder.setAspectRatio(it)'));
      expect(
        source,
        contains("call.argument<Int>(\"videoWidth\")"),
        reason: 'the width Dart sends must actually be read',
      );
      expect(source, contains("call.argument<Int>(\"videoHeight\")"));
      expect(
        source,
        contains('coerceIn(1.0 / MAX_PIP_ASPECT, MAX_PIP_ASPECT)'),
        reason:
            'Android throws IllegalArgumentException out of '
            'enterPictureInPictureMode for a ratio beyond ~2.39:1, so an '
            'unclamped 2.76:1 transfer would crash the app entering PiP',
      );
    });
  });
}
