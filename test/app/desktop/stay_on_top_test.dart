/// Stay on Top as the row in Settings has it: what a save asks of the window, and
/// what it keeps.
library;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfTheme;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/desktop/window_state.dart';
import 'package:skystream/app/shell/desktop_platform.dart';
import 'package:skystream/app/shell/desktop_title_bar.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/features/settings/settings.dart' show stayOnTopRow;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/settings_tree_check.dart';
import '../support/test_preferences.dart';

const _window = MethodChannel('window_manager');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final row = stayOnTopRow(value: const StayOnTop(), works: staysOnTopWorks);

  late Preferences prefs;
  late ProviderContainer container;
  final asked = <Object?>[];
  var refuses = false;

  setUp(() async {
    asked.clear();
    refuses = false;
    messenger.setMockMethodCallHandler(_window, (call) async {
      asked.add((call.method, call.arguments));
      if (refuses) throw PlatformException(code: 'refused');
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_window, null));
    prefs = await testPreferences();
    container = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
  });

  test(
    'a save moves the window and is kept; the same again asks nothing',
    () async {
      for (final on in [true, false]) {
        asked.clear();
        await row.value.save(container.read, on);
        await row.value.save(container.read, on);
        expect(asked, hasLength(1));
        expect('${asked.single}', '(setAlwaysOnTop, {isAlwaysOnTop: $on})');
        expect(prefs.peek(PrefKeys.alwaysOnTop), on);
        expect(container.read(row.value.current), on);
      }
    },
  );

  test('a window that refuses fails the save, and nothing is kept', () async {
    refuses = true;
    await expectLater(
      row.value.save(container.read, true),
      throwsA(isA<PlatformException>()),
    );
    expect(prefs.peek(PrefKeys.alwaysOnTop), isFalse);
    expect(container.read(row.value.current), isFalse);
  });

  testWidgets("the title bar's pin follows the row, and a press on it lets the "
      'window go', (tester) async {
    var isOnTop = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_window, (
      call,
    ) async {
      if (call.method == 'setAlwaysOnTop') {
        isOnTop = (call.arguments as Map)['isAlwaysOnTop'] as bool;
      }
      return switch (call.method) {
        'isFullScreen' || 'isMaximized' => false,
        'isAlwaysOnTop' => isOnTop,
        _ => null,
      };
    });
    // As the app's chain has it.
    await pumpNf(
      tester,
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, child) => DesktopTitleBar(
            onToggleAlwaysOnTop: () =>
                ref.read(alwaysOnTopProvider.notifier).toggle(),
            isAlwaysOnTop: ref.watch(alwaysOnTopProvider),
            child: child!,
          ),
          child: const ColoredBox(color: Color(0xFF000000)),
        ),
      ),
      preset: FormFactorPreset.desktop,
      theme: NfTheme.build(device: DeviceClass.desktop),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
    await tester.pump(const Duration(milliseconds: 300));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(700, 4));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final pin = find.byMaterialTooltip('Stay on top');
    bool isPinned() => tester
        .widgetList<Semantics>(
          find.ancestor(of: pin, matching: find.byType(Semantics)),
        )
        .map((it) => it.properties.toggled)
        .nonNulls
        .first;
    expect(isPinned(), isFalse);

    await row.value.save(container.read, true);
    // The frame that brings the bar the row's value, then its look at the window.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect((isOnTop, isPinned()), (true, true));

    await tester.tap(pin);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect((isOnTop, isPinned()), (false, false));
    expect(container.read(row.value.current), isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  test('the row is there where the desktop lets an app do it, and says how it '
      'stands', () {
    addTearDown(() => debugWaylandSession = null);
    ContainerSettingsScope on(DeviceClass device, TargetPlatform platform) =>
        ContainerSettingsScope(container, device: device, platform: platform);
    bool isShown(ContainerSettingsScope scope) => row.shownWhen!(scope);
    for (final platform in [
      TargetPlatform.windows,
      TargetPlatform.macOS,
      TargetPlatform.linux,
    ]) {
      debugWaylandSession = false;
      expect(isShown(on(DeviceClass.desktop, platform)), isTrue);
      debugWaylandSession = true;
      expect(
        isShown(on(DeviceClass.desktop, platform)),
        platform != TargetPlatform.linux,
      );
    }
    expect(isShown(on(DeviceClass.tablet, TargetPlatform.android)), isFalse);
    final l10n = lookupAppLocalizations(const Locale('en'));
    final scope = on(DeviceClass.desktop, TargetPlatform.windows);
    expect(
      (row.title(l10n), row.line(l10n, scope)),
      ('Stay on top', 'Disabled'),
    );
  });
}
