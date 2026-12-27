// The style page of the options panel: a change shows in the film, in the engine
// and in Settings, and is made where it stands.
import 'dart:convert' show utf8;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfSwitch, NfToastKind;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, hold, skipGoldens;
import 'package:skystream/features/player/application/engine_settings.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_row_tile.dart';
import 'package:skystream/features/player/presentation/screen/panel/subtitle_style_page.dart';
import 'package:skystream/features/player/presentation/screen/player_subtitles.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/settings/settings.dart' show subtitleBoldRow;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../app/support/test_preferences.dart';
import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/memory_preferences.dart';
import 'panel_tab_stage.dart';

final _l10n = AppLocalizationsEn();

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phoneLandscape;
const _desktop = FormFactorPreset.desktop;

String _row(String id) => 'player.panel.style.$id';

/// The text of the row [id] with its value.
String _said(WidgetTester tester, String id) {
  final tile = tester
      .widgetList<Widget>(find.byWidgetPredicate((w) => w is PanelStepperTile))
      .cast<PanelStepperTile<Object>>()
      .singleWhere((tile) => tile.row.id == id);
  return tile.row.value;
}

/// Goes down until the row with the stop [id] has the focus.
Future<void> downTo(WidgetTester tester, String id) async {
  for (var i = 0; focusedStopId() != id; i++) {
    expect(i, lessThan(14), reason: '$id is within reach');
    await pressAndSettle(tester, 'D');
  }
}

void main() {
  Future<PanelTabStage> open(
    WidgetTester tester,
    FormFactorPreset preset, {
    EngineCapabilities capabilities = FakePlayerEngine.everything,
    Map<String, Object> stored = const {},
    Preferences? store,
  }) async {
    final stage = PanelTabStage(PanelData.empty, capabilities: capabilities)
      ..preferences = store ?? await testPreferences(stored);
    await stage.pump(tester, preset, tab: PlayerPanelTab.subtitles);
    await downTo(tester, 'player.panel.subtitles.style');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    return stage;
  }

  testWidgets('one change reaches the line over the film, the engine and '
      'Settings', (tester) async {
    final files = SideCarSubtitles(
      fetch: (_, _) async =>
          utf8.encode('1\n00:00:00,000 --> 00:59:00,000\nHello\n'),
    );
    addTearDown(files.dispose);
    final [file] = files.replaceSourceTracks([
      (
        url: Uri.parse('https://a.test/en.srt'),
        label: 'English file',
        language: null,
        headersFor: null,
      ),
    ]);
    await files.select(file);
    final stage = PanelTabStage(PanelData.empty)..sideCars = files;
    stage.actions = EngineTrackActions(stage.playback, sideCars: files);
    // What the player does with the settings: draws by them, and hands them on.
    stage.under = Consumer(
      builder: (context, ref, _) {
        ref.listen(playerSettingsProvider, (_, now) {
          if (now.value case final settings?) {
            stage.engine.setSubtitleStyle(engineSubtitleStyleFrom(settings));
          }
        });
        return PlayerSubtitles(
          device: _tv.device,
          playback: stage.playback,
          files: files,
          settings:
              ref.watch(playerSettingsProvider).value ?? const PlayerSettings(),
        );
      },
    );
    await stage.pump(tester, _tv, tab: PlayerPanelTab.subtitles);
    final before = tester.getSize(find.text('Hello').last).height;
    await downTo(tester, 'player.panel.subtitles.style');
    await pressAndSettle(tester, 'O');
    expectFocus(_row('size'));

    await pressAndSettle(tester, 'R R');
    expect(_said(tester, 'size'), '24');
    expect(
      tester.getSize(find.text('Hello').last).height,
      moreOrLessEquals(before * 24 / 22, epsilon: 1),
    );
    expect(stage.engine.lastStyle!.fontScale, moreOrLessEquals(24 / 22));
    expect(stage.preferences!.peekRaw('player_sub_size'), 24.0);

    await pressAndSettle(tester, 'B');
    expectFocus('player.panel.subtitles.style');
    expect(find.text('24 · White'), findsOneWidget);
  });

  testWidgets(
    'on a TV the arrows go through the values, a held one faster, and '
    'OK leaves them alone',
    (tester) async {
      final stage = await open(tester, _tv);
      expectFocus(_row('size'));
      await hold(tester, 'R', repeats: 3);
      await tester.pumpAndSettle();
      expect(_said(tester, 'size'), '35');
      await pressAndSettle(tester, 'O');
      expect(_said(tester, 'size'), '35');
      expectFocus(_row('size'));

      // The colours go round, and a scale has ends.
      await pressAndSettle(tester, 'D L');
      expect(_said(tester, 'colour'), isNot('White'));
      await pressAndSettle(tester, 'R');
      expect(_said(tester, 'colour'), 'White');
      await pressAndSettle(tester, 'D D D D L L');
      expectFocus(_row('position'));
      expect(_said(tester, 'position'), 'Bottom');
      expect(stage.preferences!.peekRaw('player_sub_raise'), isNull);
    },
  );

  testWidgets(
    'without a box there is no row for how opaque it is, and the focus '
    'stays where it is',
    (tester) async {
      await open(tester, _tv);
      await pressAndSettle(tester, 'D D L');
      expectFocus(_row('background'));
      expect(_said(tester, 'background'), 'Off');
      await pressAndSettle(tester, 'D');
      expectFocus(_row('outline'));
      await pressAndSettle(tester, 'U R D');
      expectFocus(_row('background-opacity'));
      expect(_said(tester, 'background-opacity'), '75%');
    },
  );

  testWidgets(
    'Reset keeps the focus as the row for how opaque the box is comes '
    'back above it',
    (tester) async {
      final stage = await open(
        tester,
        _tv,
        stored: const {
          'player_sub_bg': 0xFF303030,
          'player_sub_bg_opacity': 0.0,
        },
      );
      final reached = <String?>{};
      for (var i = 0; focusedStopId() != _row('reset'); i++) {
        expect(i, lessThan(14));
        await pressAndSettle(tester, 'D');
        reached.add(focusedStopId());
      }
      expect(reached, isNot(contains(_row('background-opacity'))));
      await pressAndSettle(tester, 'O');
      expectFocus(_row('reset'));
      expect(stage.preferences!.peekRaw('player_sub_bg_opacity'), isNot(0.0));
      for (var i = 0; focusedStopId() != _row('background-opacity'); i++) {
        expect(i, lessThan(14), reason: 'the row is there again');
        await pressAndSettle(tester, 'U');
      }
    },
  );

  testWidgets('a switch flips where it stands', (tester) async {
    final stage = await open(tester, _desktop);
    final container = ProviderScope.containerOf(
      tester.element(find.text('Bold')),
    );
    bool bold() => container.read(subtitleBoldRow.value.current);
    await tester.tap(find.text('Bold'));
    await tester.pumpAndSettle();
    expect(bold(), isTrue);
    expect(find.text('Enabled'), findsOneWidget);
    await tester.tap(find.text('Bold'));
    await tester.pumpAndSettle();
    expect(bold(), isFalse);
    expect(stage.told, isEmpty, reason: 'the panel is open');
  });

  testWidgets('what cannot be saved is said by the player, whose toasts are '
      'the ones on screen', (tester) async {
    final stage = await open(tester, _tv, store: FullPreferences());
    expect(focusedStopId(), _row('size'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(stage.toasts.current?.kind, NfToastKind.error);
    expect(find.textContaining("Couldn't save this."), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  for (final preset in [_tv, _phone]) {
    testWidgets('a switch is a card with its state at the end, '
        '${preset.name}', (tester) async {
      final handle = tester.ensureSemantics();
      final stage = await open(tester, preset);
      if (preset == _tv) {
        await downTo(tester, _row('bold'));
      } else {
        await tester.scrollUntilVisible(
          find.text('Bold'),
          120,
          scrollable: find
              .descendant(
                of: find.byType(SubtitleStylePage),
                matching: find.byType(Scrollable),
              )
              .first,
        );
      }
      await tester.pumpAndSettle();
      bool isOn() => tester.widget<NfSwitch>(find.byType(NfSwitch)).value;
      expect(isOn(), isFalse);
      // Which of its neighbours is on the screen depends on how it got here.
      final other = find.text('Font').evaluate().isEmpty ? 'Position' : 'Font';
      expect(
        tester.getTopLeft(find.text('Bold')).dx,
        tester.getTopLeft(find.text(other)).dx,
        reason: 'its name stands under the other names',
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Bold'))),
        isSemantics(hasToggledState: true, isToggled: false),
      );
      if (preset == _tv) {
        await pressAndSettle(tester, 'O');
        expectFocus(_row('bold'));
      } else {
        await tester.tap(find.text('Bold'));
        await tester.pumpAndSettle();
      }
      expect(isOn(), isTrue);
      expect(stage.told, isEmpty, reason: 'the panel is open');
      handle.dispose();
    });
  }

  testWidgets('the outline is taken back to none chosen, so that letters '
      'without a box keep a line round them', (tester) async {
    final stage = await open(
      tester,
      _phone,
      stored: const {
        'player_sub_bg_opacity': 0.0,
        'player_sub_outline': 'thick',
      },
    );
    final row = find.byWidgetPredicate(
      (widget) => widget is PanelStepperTile && widget.row.id == 'outline',
    );
    await tester.scrollUntilVisible(
      row,
      80,
      scrollable: find
          .descendant(
            of: find.byType(SubtitleStylePage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(_said(tester, 'outline'), 'Thick');
    final reset = find.descendant(
      of: row,
      matching: find.bySemanticsLabel(_l10n.resetToDefault),
    );
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(_said(tester, 'outline'), 'Thin');
    expect(stage.preferences!.peekRaw('player_sub_outline'), isNull);
    expect(
      tester.widget<PanelStepperTile<Object>>(row).row.canReset,
      isFalse,
      reason: 'nothing is left to take back',
    );
  });

  testWidgets(
    'a finger has a button back to the default, and the last row puts '
    'everything back',
    (tester) async {
      final stage = await open(
        tester,
        _phone,
        stored: const {
          'player_sub_size': 40.0,
          'player_sub_color': 0xFFFFEB3B,
          'player_sub_bold': true,
        },
      );
      expect(_said(tester, 'size'), '40');
      await tester.tap(find.bySemanticsLabel(_l10n.resetToDefault).first);
      await tester.pumpAndSettle();
      expect(_said(tester, 'size'), '22');
      expect(_said(tester, 'colour'), 'Yellow');

      await tester.scrollUntilVisible(
        find.text('Reset subtitle appearance'),
        120,
        scrollable: find
            .descendant(
              of: find.byType(SubtitleStylePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset subtitle appearance'));
      await tester.pumpAndSettle();
      expect(stage.preferences!.peekRaw('player_sub_color'), 0xFFFFFFFF);
      expect(stage.preferences!.peekRaw('player_sub_bold'), false);
    },
  );

  testWidgets('subtitles with a look of their own can take the person’s, where '
      'the engine can do both', (tester) async {
    final stage = await open(tester, _tv);
    await downTo(tester, _row('styled'));
    expect(_said(tester, 'styled'), 'As made');
    await pressAndSettle(tester, 'R');
    expect(_said(tester, 'styled'), 'My style');
    expect(stage.preferences!.peek(PrefKeys.playerStyledSubtitlesMine), isTrue);
  });

  testWidgets('no page for an engine that draws them its own way alone', (
    tester,
  ) async {
    final stage = PanelTabStage(
      PanelData.empty,
      capabilities: FakePlayerEngine.everything.copyWith(
        subtitleStyleFields: const {},
        assStyleOverride: false,
        subtitleEncoding: false,
      ),
    );
    await stage.pump(tester, _phone, tab: PlayerPanelTab.subtitles);
    expect(find.text('Search online'), findsOneWidget);
    expect(find.text('Subtitle style'), findsNothing);
  });

  group('Pictures:', () {
    setUpAll(loadAppTestFonts);

    for (final (name, preset) in [
      ('tv', _tv),
      ('phone', _phone),
      ('phone_upright', FormFactorPreset.phonePortrait),
      ('desktop', _desktop),
    ]) {
      testWidgets('golden: style, $name', skip: skipGoldens, (tester) async {
        await open(tester, preset);
        await expectLater(
          find.byType(WidgetsApp),
          matchesGoldenFile('goldens/player_panel_style_$name.png'),
        );
      });
    }
  });
}
