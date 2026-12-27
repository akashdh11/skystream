/// What `runnerConfigurations`, `runnerBasePaths` and `xcconfigValue` read, on
/// fixture files written to a scratch folder.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/xcode_project.dart';

/// A cut-down `project.pbxproj` in Xcode's own layout: a Runner and a
/// RunnerTests target, a group with no path (iOS's Flutter group) and nested
/// groups with paths (macOS's Runner/Configs).
const _pbxproj = r'''
// !$*UTF8*$!
{
	archiveVersion = 1;
	objectVersion = 54;
	objects = {

/* Begin PBXFileReference section */
		F1 /* Debug-preview.xcconfig */ = {isa = PBXFileReference; lastKnownFileType = text.xcconfig; name = "Debug-preview.xcconfig"; path = "Flutter/Debug-preview.xcconfig"; sourceTree = "<group>"; };
		F2 /* AppInfo.xcconfig */ = {isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = AppInfo.xcconfig; sourceTree = "<group>"; };
/* End PBXFileReference section */

/* Begin PBXGroup section */
		G0 = {
			isa = PBXGroup;
			children = (
				G1 /* Flutter */,
				G2 /* Runner */,
			);
			sourceTree = "<group>";
		};
		G1 /* Flutter */ = {isa = PBXGroup; children = (F1 /* Debug-preview.xcconfig */, ); name = Flutter; sourceTree = "<group>"; };
		G2 /* Runner */ = {isa = PBXGroup; children = (G3 /* Configs */, ); path = Runner; sourceTree = "<group>"; };
		G3 /* Configs */ = {isa = PBXGroup; children = (F2 /* AppInfo.xcconfig */, ); path = Configs; sourceTree = "<group>"; };
/* End PBXGroup section */

		T1 /* Runner */ = {isa = PBXNativeTarget; buildConfigurationList = L1 /* Build configuration list for PBXNativeTarget "Runner" */; name = Runner; };
		T2 /* RunnerTests */ = {isa = PBXNativeTarget; buildConfigurationList = L2; name = RunnerTests; };
		C1 /* Debug-preview */ = {
			isa = XCBuildConfiguration;
			baseConfigurationReference = F1 /* Debug-preview.xcconfig */;
			buildSettings = {
				APP_DISPLAY_NAME = "SkyStream Preview";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				OTHER_FLAGS = "say \"hi\"";
				PRODUCT_BUNDLE_IDENTIFIER = dev.akash.skystream.preview;
			};
			name = "Debug-preview";
		};
		C2 /* Release */ = {isa = XCBuildConfiguration; baseConfigurationReference = F2; buildSettings = { }; name = Release; };
		C3 /* Unbased */ = {isa = XCBuildConfiguration; buildSettings = { SWIFT_VERSION = 5.0; }; name = Unbased; };
		C4 /* Debug */ = {isa = XCBuildConfiguration; buildSettings = { PRODUCT_NAME = RunnerTests; }; name = Debug; };
		L1 = {isa = XCConfigurationList; buildConfigurations = (C1, C2, C3, ); defaultConfigurationName = Release; };
		L2 = {isa = XCConfigurationList; buildConfigurations = (C4, ); };
		P0 /* Project object */ = {isa = PBXProject; mainGroup = G0; targets = (T1, T2, ); };
	};
	rootObject = P0 /* Project object */;
}
''';

void main() {
  group('runnerConfigurations', () {
    test("returns the Runner target's settings and base file names only", () {
      expect(runnerConfigurations(_pbxproj), {
        'Debug-preview': {
          'APP_DISPLAY_NAME': 'SkyStream Preview',
          'LD_RUNPATH_SEARCH_PATHS':
              r'$(inherited) @executable_path/Frameworks',
          'OTHER_FLAGS': 'say "hi"',
          'PRODUCT_BUNDLE_IDENTIFIER': 'dev.akash.skystream.preview',
          'base': 'Debug-preview.xcconfig',
        },
        'Release': {'base': 'AppInfo.xcconfig'},
        'Unbased': {'SWIFT_VERSION': '5.0'},
      });
    });

    test('rejects text that is not a property list', () {
      expect(
        () => runnerConfigurations('{ objects = { A = { isa = X; }; '),
        throwsFormatException,
      );
    });
  });

  test('targetConfigurations reads any one target, and only one', () {
    expect(targetConfigurations(_pbxproj, 'RunnerTests'), {
      'Debug': {'PRODUCT_NAME': 'RunnerTests'},
    });
    expect(
      () => targetConfigurations(_pbxproj, 'Missing'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('Expected one Missing target, found 0'),
        ),
      ),
    );
  });

  test('runnerBasePaths resolves each base through its groups', () {
    expect(runnerBasePaths(_pbxproj), {
      'Debug-preview': 'Flutter/Debug-preview.xcconfig',
      'Release': 'Runner/Configs/AppInfo.xcconfig',
    });
  });

  group('xcconfigValue', () {
    late Directory scratch;
    setUp(() => scratch = Directory.systemTemp.createTempSync('xcconfig_'));
    tearDown(() => scratch.deleteSync(recursive: true));

    /// Writes [text] as the xcconfig [name] and returns its path.
    String xcconfig(String name, String text) =>
        (File('${scratch.path}/$name')..writeAsStringSync(text)).path;

    test('the last assignment wins, includes read in place', () {
      xcconfig('Base.xcconfig', 'NAME = Base\nID = base.id\n');
      final path = xcconfig(
        'Preview.xcconfig',
        '#include? "Pods/missing.xcconfig"\n'
            'ID = early.id\n'
            '#include "Base.xcconfig"\n'
            'NAME = Preview // the shown name\n'
            '// NAME = Commented\n'
            'NAME[sdk=macosx*] = Conditional\n',
      );
      expect(xcconfigValue(path, 'NAME'), 'Preview');
      expect(xcconfigValue(path, 'ID'), 'base.id');
    });

    test('a missing #include is an error and an unset key throws', () {
      final path = xcconfig('A.xcconfig', 'NAME = A\n');
      expect(() => xcconfigValue(path, 'ID'), throwsStateError);
      final broken = xcconfig('B.xcconfig', '#include "Missing.xcconfig"\n');
      expect(
        () => xcconfigValue(broken, 'NAME'),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
