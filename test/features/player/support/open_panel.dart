/// The options panel over an engine that a test drives itself, without the
/// player's screen.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart'
    show showPlayerPanel;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart'
    show PanelMemory;

import '../../../app/support/test_preferences.dart';
import '../../../support/app_golden.dart' show pumpAppScreen;
import '../../../support/player_settings_store.dart';
import 'panel_finders.dart';

/// Goes down to the row called [name] as a remote does, and presses it.
Future<void> pressPanelRow(WidgetTester tester, String name) async {
  for (var i = 0; focusedPanelRow() != name; i++) {
    expect(i, lessThan(20), reason: '$name is within reach');
    await press(tester, 'D');
    await tester.pumpAndSettle();
  }
  await press(tester, 'O');
  await tester.pumpAndSettle();
}

/// Opens the options panel on [tab], with the app's own rows and over nothing,
/// for what [playback] plays. Something of it has the focus.
Future<void> openPanelOn(
  WidgetTester tester,
  PlayerPanelTab tab, {
  required PlaybackNotifier playback,
  required PlayerTrackActions actions,
  SideCarSubtitles? sideCars,
  FormFactorPreset preset = FormFactorPreset.desktop,
}) async {
  final preferences = await testPreferences();
  final data = ValueNotifier(PanelData.empty);
  addTearDown(data.dispose);
  late BuildContext player;
  await pumpAppScreen(
    tester,
    Builder(
      builder: (context) {
        player = context;
        return const SizedBox.expand();
      },
    ),
    preset: preset,
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      deviceFactsProvider.overrideWithValue(
        DeviceFacts(
          isTv: preset.device == DeviceClass.tv,
          isDesktopOs: preset.device == DeviceClass.desktop,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 8192,
        ),
      ),
      ...playerSettingsInPreferences,
    ],
  );
  unawaited(
    showPlayerPanel(
      player,
      playback: playback,
      actions: actions,
      data: data,
      sideCars: sideCars,
      initialTab: tab,
      focusOnOpen: true,
      memory: PanelMemory(),
    ),
  );
  await tester.pumpAndSettle();
  expect(panelRowsThat(), findsWidgets);
}
