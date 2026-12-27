// Which file of a release an update installs (plan 6F, Task 6F-10a). The cases
// for Linux moved here from v2's update service, with their promises.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/updates/release.dart';
import 'package:skystream/common/updates/update_file.dart';

ReleaseFile _file(String name) => ReleaseFile(
  name: name,
  address: Uri.https('files.example', '/$name'),
  size: 1,
);

/// A release as release.yml publishes it.
final List<ReleaseFile> _release = [
  for (final name in [
    'skystream-android-arm64-v8a-3.1.0.apk',
    'skystream-android-armeabi-v7a-3.1.0.apk',
    'skystream-android-x86_64-3.1.0.apk',
    'skystream-android-universal-3.1.0.apk',
    for (final processor in ['x64', 'arm64']) ...[
      'skystream-linux-$processor-3.1.0.tar.gz',
      'skystream-linux-$processor-3.1.0.deb',
      'skystream-linux-$processor-3.1.0.AppImage',
      'skystream-macos-$processor-3.1.0.zip',
      'skystream-macos-$processor-3.1.0.dmg',
      'skystream-windows-$processor-3.1.0.zip',
      'skystream-windows-$processor-3.1.0.exe',
    ],
  ])
    _file(name),
];

String? _chosen(UpdateTarget target, [List<ReleaseFile>? files]) =>
    target.choose(files ?? _release)?.name;

List<ReleaseFile> _without(String part) => [
  for (final file in _release)
    if (!file.name.contains(part)) file,
];

void main() {
  group('Android', () {
    test('the file for the best processor the device has', () {
      expect(
        [
          _chosen(const AndroidTarget(['arm64-v8a', 'armeabi-v7a'])),
          _chosen(const AndroidTarget(['armeabi-v7a', 'armeabi'])),
          _chosen(const AndroidTarget(['x86_64', 'x86'])),
        ],
        [
          'skystream-android-arm64-v8a-3.1.0.apk',
          'skystream-android-armeabi-v7a-3.1.0.apk',
          'skystream-android-x86_64-3.1.0.apk',
        ],
      );
    });

    test('the next best where the best has none, then the universal one', () {
      const phone = AndroidTarget(['arm64-v8a', 'armeabi-v7a']);
      expect(
        _chosen(phone, _without('arm64-v8a')),
        'skystream-android-armeabi-v7a-3.1.0.apk',
      );
      expect(
        _chosen(phone, [
          for (final file in _without('arm64-v8a'))
            if (!file.name.contains('armeabi')) file,
        ]),
        'skystream-android-universal-3.1.0.apk',
      );
      expect(
        _chosen(phone, [_file('skystream-android-3.1.0.apk')]),
        'skystream-android-3.1.0.apk',
      );
    });

    test('an old x86 device is never sent the file for x86_64', () {
      expect(
        _chosen(const AndroidTarget(['x86'])),
        'skystream-android-universal-3.1.0.apk',
      );
      expect(
        _chosen(const AndroidTarget(['x86']), [
          _file('skystream-android-x86_64-3.1.0.apk'),
        ]),
        isNull,
      );
    });

    test('none for another processor, and no debug build', () {
      expect(
        _chosen(const AndroidTarget(['armeabi-v7a']), [
          _file('skystream-android-arm64-v8a-3.1.0.apk'),
          _file('skystream-android-universal-debug-3.1.0.apk'),
        ]),
        isNull,
      );
    });
  });

  group('Windows and a Mac', () {
    test('the installer and the disk image, for the processor', () {
      expect(
        [
          for (final isArm in [false, true]) ...[
            _chosen(WindowsTarget(isArm: isArm)),
            _chosen(MacTarget(isArm: isArm)),
          ],
        ],
        [
          'skystream-windows-x64-3.1.0.exe',
          'skystream-macos-x64-3.1.0.dmg',
          'skystream-windows-arm64-3.1.0.exe',
          'skystream-macos-arm64-3.1.0.dmg',
        ],
      );
    });

    test('the archive where there is nothing else', () {
      expect(
        [
          _chosen(const WindowsTarget(isArm: false), _without('.exe')),
          _chosen(const MacTarget(isArm: true), _without('.dmg')),
        ],
        ['skystream-windows-x64-3.1.0.zip', 'skystream-macos-arm64-3.1.0.zip'],
      );
    });

    test('one with an ARM processor runs the other file too, and never the '
        'other way round', () {
      expect(
        [
          _chosen(const WindowsTarget(isArm: true), _without('arm64')),
          _chosen(const MacTarget(isArm: true), _without('arm64')),
          _chosen(const WindowsTarget(isArm: false), _without('x64')),
          _chosen(const MacTarget(isArm: false), _without('x64')),
        ],
        [
          'skystream-windows-x64-3.1.0.exe',
          'skystream-macos-x64-3.1.0.dmg',
          null,
          null,
        ],
      );
    });
  });

  group('Linux', () {
    test('each install gets its own format, for its processor', () {
      expect(
        [
          _chosen(
            const LinuxTarget(isArm: false, install: LinuxInstall.appImage),
          ),
          _chosen(const LinuxTarget(isArm: true, install: LinuxInstall.deb)),
          _chosen(
            const LinuxTarget(isArm: false, install: LinuxInstall.tarball),
          ),
        ],
        [
          'skystream-linux-x64-3.1.0.AppImage',
          'skystream-linux-arm64-3.1.0.deb',
          'skystream-linux-x64-3.1.0.tar.gz',
        ],
      );
    });

    test('none when the release lacks the format: another one would put a '
        'second copy beside the first', () {
      expect(
        [
          _chosen(
            const LinuxTarget(isArm: false, install: LinuxInstall.appImage),
            _without('.AppImage'),
          ),
          _chosen(
            const LinuxTarget(isArm: false, install: LinuxInstall.deb),
            _without('.deb'),
          ),
        ],
        [null, null],
      );
    });

    test('never a file for the other processor', () {
      expect(
        [
          _chosen(
            const LinuxTarget(isArm: true, install: LinuxInstall.deb),
            _without('arm64'),
          ),
          _chosen(
            const LinuxTarget(isArm: false, install: LinuxInstall.deb),
            _without('x64'),
          ),
        ],
        [null, null],
      );
    });

    test('x86_64 and amd64 name the x64 build too, and a name without a '
        'processor serves either', () {
      const deb = LinuxTarget(isArm: false, install: LinuxInstall.deb);
      for (final name in [
        'skystream-linux-x86_64.deb',
        'skystream-linux-amd64.deb',
        'skystream-linux.deb',
      ]) {
        expect(_chosen(deb, [_file(name)]), name);
      }
      expect(
        _chosen(const LinuxTarget(isArm: true, install: LinuxInstall.deb), [
          _file('skystream-linux.deb'),
        ]),
        'skystream-linux.deb',
      );
    });
  });

  test('an iPhone can install none', () {
    expect(_chosen(const NoFileTarget()), isNull);
  });

  group('how the app was installed on Linux', () {
    LinuxInstall install(
      String executable, [
      Map<String, String> environment = const {},
    ]) => linuxInstallOf(environment: environment, executable: executable);

    test('an AppImage: the runtime set APPIMAGE and APPDIR, and the binary '
        'runs from inside APPDIR', () {
      expect(
        install('/tmp/.mount_SkyStrAbC123/opt/skystream/skystream', {
          'APPIMAGE': '/home/u/Apps/SkyStream.AppImage',
          'APPDIR': '/tmp/.mount_SkyStrAbC123',
        }),
        LinuxInstall.appImage,
      );
    });

    test('APPIMAGE left behind by another AppImage that started the app is no '
        'AppImage install', () {
      expect(
        install('/opt/skystream/skystream', {
          'APPIMAGE': '/home/u/Apps/Launcher.AppImage',
          'APPDIR': '/tmp/.mount_LauncXyZ789',
        }),
        LinuxInstall.deb,
      );
    });

    test('the .deb installs to /opt/skystream', () {
      expect(install('/opt/skystream/skystream'), LinuxInstall.deb);
    });

    test('anything else is the tarball, unpacked wherever its owner chose', () {
      expect(
        [
          install('/home/u/skystream/skystream'),
          install('/opt/skystream-old/skystream'),
        ],
        [LinuxInstall.tarball, LinuxInstall.tarball],
      );
    });
  });
}
