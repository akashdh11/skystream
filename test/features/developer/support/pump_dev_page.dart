// Pumps the developer page the way the page's tests need it: in Settings' frame
// and on the app host (pumpAppScreen), with the fakes of the navigator and of the
// picker, and optionally a text entry, a page storage and a wrapper of its own.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfToastHost, TvTextEntry, TvTextEntryScope;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/developer/developer.dart';

import '../../../support/app_golden.dart';
import '../../../support/settings_frame.dart';
import 'fakes.dart';

/// Pumps the developer page as [preset] in [locale], with [nav] and [picker] as
/// its navigator and its picker ([FakeNavigator] and [FakePicker] with no file
/// when a test gives none).
///
/// [entry] answers for the person where the page asks for a link. [bucket] is
/// the page storage the page keeps its scroll in. [wrap] puts a widget of the
/// test's around the page, outside the entry and the storage. [overrides] go to
/// the page's scope after the navigator's and the picker's.
Future<void> pumpDevPage(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  FakeNavigator? nav,
  FakePicker? picker,
  TvTextEntry? entry,
  PageStorageBucket? bucket,
  Widget Function(Widget page)? wrap,
  List<Override> overrides = const [],
}) {
  var page = settingsPageAt('app/developer');
  if (bucket != null) page = PageStorage(bucket: bucket, child: page);
  if (entry != null) page = TvTextEntryScope(entry: entry, child: page);
  return pumpAppScreen(
    tester,
    wrap == null ? page : wrap(page),
    preset: preset,
    locale: locale,
    // A setting that can't be kept says so in a toast.
    around: (navigator) => NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: navigator,
    ),
    overrides: [
      // Beside Settings' list, which asks what the device can do.
      deviceFactsProvider.overrideWithValue(
        DeviceFacts(
          isTv: preset.isTv,
          isDesktopOs: preset.isDesktopOs,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 4000,
        ),
      ),
      appNavigatorProvider.overrideWithValue(nav ?? FakeNavigator()),
      devFilePickerProvider.overrideWithValue(picker ?? FakePicker()),
      ...overrides,
    ],
  );
}
