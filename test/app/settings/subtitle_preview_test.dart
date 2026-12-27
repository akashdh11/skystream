/// The preview over Settings' subtitle rows (plan 6B, Ruling 6B-R7): that it
/// draws a line as the player does, in the player's size, that it shows a value
/// from the moment it is set, and that it stays in sight.
library;

import 'dart:convert' show utf8;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType;
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfFonts, NfRow, NfToastHost;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_player_platform_interface/testing.dart'
    show FakePlayerEngine;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, hold, press;
import 'package:skystream/app/settings/subtitle_preview.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/settings/settings.dart'
    show ChoiceRow, SettingValue, settingEditsProvider;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/presentation/screen/player_subtitles.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart'
    show SettingsPageView;
import 'package:skystream/features/settings/presentation/settings_stepper.dart'
    show SettingsStepper;
import 'package:skystream/features/settings/settings.dart';

import '../../support/app_golden.dart';
import '../../support/builds.dart';
import '../../support/memory_preferences.dart';
import '../../support/player_settings_store.dart';
import '../../support/settings_frame.dart';
import '../support/test_preferences.dart';

const _sample = 'The quick brown fox';

/// A viewer's subtitles as they are stored, from a fresh install to one who
/// changed everything, and with what older versions left.
const _stored = <Map<String, Object>>[
  {},
  {'player_sub_size': 10.0},
  {'player_sub_size': 80.0, 'player_sub_outline': 'thick'},
  {'player_sub_color': 0xFFFFEB3B, 'player_sub_outline': 'none'},
  {'player_sub_color': 0xFF000000, 'player_sub_bg': 0xFFFFFFFF},
  {'player_sub_bg': 0xFF303030, 'player_sub_bg_opacity': 1.0},
  {'player_sub_bg': 0xFF303030, 'player_sub_bg_opacity': 0.0},
  {'player_sub_bg': 0x00FF8800, 'player_sub_bg_opacity': 0.35},
  {'player_sub_font': 'serif', 'player_sub_bold': true},
  {'player_sub_font': 'monospace', 'player_sub_text_opacity': 0.25},
  {'player_sub_color': 0x80EF5350, 'player_sub_text_opacity': 0.75},
  {
    'player_sub_size': 41.0,
    'player_sub_color': 0xFF4DD0E1,
    'player_sub_bg': 0xFF000000,
    'player_sub_bg_opacity': 0.8,
    'player_sub_outline': 'normal',
    'player_sub_raise': 0.2,
    'player_sub_bold': true,
    'player_sub_font': 'serif',
    'player_sub_text_opacity': 0.5,
  },
];

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a line looks as the player draws it, whatever is stored, on a '
      'phone, with Bold Text on, and on a TV', (tester) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    for (final (preset, boldText) in [
      (FormFactorPreset.phonePortrait, false),
      (FormFactorPreset.phonePortrait, true),
      (FormFactorPreset.tv, false),
    ]) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(boldText: boldText);
      for (final stored in _stored) {
        final prefs = await testPreferences(stored);
        await _pump(tester, const SubtitlePreview(), prefs, preset: preset);
        final preview = _drawnIn(tester, find.byType(SubtitlePreview));
        final settings = ProviderScope.containerOf(
          tester.element(find.byType(SubtitlePreview)),
        ).read(playerSettingsProvider).requireValue;

        await _pump(tester, await _player(settings), prefs, preset: preset);
        final player = _drawnIn(tester, find.byType(PlayerSubtitles));
        final reason = '$preset, Bold Text $boldText, $stored';
        expect(player.letters, isNotEmpty, reason: reason);
        if (!stored.containsKey('player_sub_font')) {
          expect(player.letters, contains(NfFonts.family), reason: reason);
        }
        expect(preview.letters, player.letters, reason: reason);
        expect(preview.box, player.box, reason: reason);
        expect(preview.room, player.room, reason: reason);
      }
    }
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('the largest line at the highest place fits the strip whole on '
        '$preset, at the size it will have there', (tester) async {
      final prefs = await testPreferences(const {
        'player_sub_size': 80.0,
        'player_sub_raise': 0.2,
        'player_sub_bg': 0xFF000000,
      });
      await _pump(tester, const SubtitlePreview(), prefs, preset: preset);
      final strip = tester.getRect(find.byType(SubtitlePreview));
      final line = tester.getRect(_line());
      final window = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(line.top, greaterThanOrEqualTo(strip.top - 0.01));
      expect(line.bottom, lessThanOrEqualTo(strip.bottom + 0.01));
      expect(
        tester
            .renderObject<RenderParagraph>(find.text(_sample).last)
            .size
            .height,
        moreOrLessEquals(1.2 * 80 * window.shortestSide / 528, epsilon: 1),
      );
      // Cut, not shrunk or wrapped, where it is wider.
      expect(line.center.dx, moreOrLessEquals(strip.center.dx, epsilon: 0.5));
    });
  }

  testWidgets('the system\'s text size changes nothing', (tester) async {
    final prefs = await testPreferences();
    await _pump(tester, const SubtitlePreview(), prefs);
    final before = tester.getRect(_line());
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.getRect(_line()), before);
  });

  testWidgets('a value shows in the next frame, however long the store takes, '
      'and stays when it is stored', (tester) async {
    final writes = <String>[];
    await _pump(tester, const SubtitlePreview(), _Slow(writes));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SubtitlePreview)),
    );
    final size = subtitleSizeRow(preview: (_) => const SizedBox());
    final opacity = subtitleBackgroundOpacityRow(
      preview: (_) => const SizedBox(),
    );
    SettingValue<Object?> of(ChoiceRow<Object?> row) => row.value;
    for (final (name, setting, value) in [
      ('size', size.value, 40),
      ('colour', of(subtitleColourRow), 0xFFEF5350),
      ('background', of(subtitleBackgroundRow), 0xFFFFFFFF),
      ('background opacity', opacity.value, 90),
      ('no background', of(subtitleBackgroundRow), null),
      ('background again', of(subtitleBackgroundRow), 0xFF303030),
      ('outline', of(subtitleOutlineRow), SubtitleOutline.thick),
      ('position', of(subtitlePositionRow), 0.1),
      ('bold', subtitleBoldRow.value, true),
      ('font', of(subtitleFontRow), SubtitleFont.monospace),
      ('text opacity', of(subtitleTextOpacityRow), 0.5),
    ]) {
      final before = _drawnIn(tester, find.byType(SubtitlePreview));
      writes.clear();
      container
          .read(settingEditsProvider.notifier)
          .set(setting, value, onLost: (_, error) => fail('$name: $error'));
      await tester.pump();
      final now = _drawnIn(tester, find.byType(SubtitlePreview));
      expect(now, isNot(before), reason: name);
      expect(writes, isEmpty, reason: name);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(writes, isNotEmpty, reason: name);
      expect(container.read(settingEditsProvider), isEmpty, reason: name);
      expect(
        _drawnIn(tester, find.byType(SubtitlePreview)),
        now,
        reason: '$name, stored',
      );
    }
  });

  testWidgets('a screen reader hears once that it is a preview, never the '
      'line, and nothing at a step', (tester) async {
    final semantics = tester.ensureSemantics();
    final prefs = await testPreferences();
    await _pump(tester, const SubtitlePreview(), prefs);
    expect(find.bySemanticsLabel(_sample), findsNothing);
    final node = tester.getSemantics(find.byType(SubtitlePreview));
    expect(node.label, 'Subtitle preview');
    expect(node.hasChildren, isFalse);
    expect(node.getSemanticsData().flagsCollection.isLiveRegion, isFalse);
    semantics.dispose();
  });

  group('on the page of a TV', () {
    testWidgets(
      'it stays where it is while the rows go by, takes no focus, and '
      'grows with → on the size',
      (tester) async {
        final prefs = await testPreferences();
        await _pump(
          tester,
          settingsPageAt('subtitles'),
          prefs,
          preset: FormFactorPreset.tv,
        );
        expectFocus('settings-subtitles.default');
        final strip = tester.getRect(find.byType(SubtitlePreview));
        double height() => tester.getRect(_line()).height;
        final first = height();

        await press(tester, 'D');
        expectFocus('settings-subtitles.language');
        await press(tester, 'D');
        expectFocus('settings-subtitles.size');
        await press(tester, 'R');
        expect(height(), greaterThan(first));
        expect(prefs.peekRaw('player_sub_size'), 23.0);

        // Every row, to the last one. The strip never moves.
        final stops = <String?>[
          'settings-subtitles.default',
          'settings-subtitles.language',
          focusedStopId(),
        ];
        for (
          var at = 0;
          at < 20 && stops.toSet().length == stops.length;
          at++
        ) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
          stops.add(focusedStopId());
          expect(tester.getRect(find.byType(SubtitlePreview)), strip);
        }
        expect(stops.toSet(), {
          for (final row in [
            'default',
            'language',
            'size',
            'colour',
            'background',
            'background-opacity',
            'outline',
            'position',
            'bold',
            'font',
            'text-opacity',
            'encoding',
            'reset',
          ])
            'settings-subtitles.$row',
        });
      },
    );

    testWidgets('a held → builds the row and the preview, and no other row', (
      tester,
    ) async {
      final prefs = await testPreferences();
      await _pump(
        tester,
        settingsPageAt('subtitles'),
        prefs,
        preset: FormFactorPreset.tv,
      );
      await press(tester, 'D');
      await press(tester, 'D');
      expectFocus('settings-subtitles.size');
      final built = await builtBy(tester, () => press(tester, 'R'));
      int of<T extends Widget>() => built.whereType<T>().length;
      final what = '${{for (final widget in built) widget.runtimeType}}';
      expect(of<SubtitlePreview>(), 1, reason: what);
      expect(of<SettingsStepper>(), 1, reason: what);
      expect(of<NfRow>(), 1, reason: what);
      expect(of<SettingsRowView>(), 0, reason: what);
      expect(of<SettingsPageView>(), 0, reason: what);

      await hold(tester, 'R', repeats: 30);
      await tester.pumpAndSettle();
      // One step, then fours, up to the end.
      expect(prefs.peekRaw('player_sub_size'), 80.0);
    });
  });

  testWidgets('on a phone lying down it is the first thing in the list, and '
      'scrolls away with it', (tester) async {
    final prefs = await testPreferences();
    await _pump(
      tester,
      settingsPageAt('subtitles'),
      prefs,
      preset: FormFactorPreset.phoneLandscape,
    );
    expect(find.byType(SubtitlePreview), findsOneWidget);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.byType(SubtitlePreview).hitTestable(), findsNothing);
  });
}

/// [screen] in the app's frame over [prefs], whose player settings are kept by
/// [store] when it has one.
Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  Preferences prefs, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  await pumpAppScreen(
    tester,
    NfToastHost(
      key: UniqueKey(),
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: screen is SubtitlePreview
          ? Align(alignment: Alignment.topCenter, child: screen)
          : screen,
    ),
    preset: preset,
    overrides: [
      preferencesProvider.overrideWithValue(prefs),
      deviceFactsProvider.overrideWithValue(
        DeviceFacts(
          isTv: preset == FormFactorPreset.tv,
          isDesktopOs: false,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 4096,
        ),
      ),
      ...playerSettingsInPreferences,
    ],
  );
  await tester.pumpAndSettle();
}

/// The player's own view of a subtitle file, with the sample due.
Future<Widget> _player(PlayerSettings settings) async {
  final engine = FakePlayerEngine();
  final playback = PlaybackNotifier(engine);
  addTearDown(playback.dispose);
  final subtitles = SideCarSubtitles(
    fetch: (_, _) async =>
        utf8.encode('1\n00:00:00,000 --> 00:59:00,000\n$_sample\n\n'),
  );
  addTearDown(subtitles.dispose);
  final [track] = subtitles.replaceSourceTracks([
    (
      url: Uri.parse('https://x/a.srt'),
      label: null,
      language: null,
      headersFor: null,
    ),
  ]);
  await subtitles.select(track);
  // Under the app's theme, as the player's page is.
  return Material(
    type: MaterialType.transparency,
    child: PlayerSubtitles(
      device: DeviceClass.desktop,
      playback: playback,
      files: subtitles,
      settings: settings,
    ),
  );
}

/// The line with its box and the room over it.
Finder _line() => find
    .ancestor(of: find.text(_sample).last, matching: find.byType(DecoratedBox))
    .first;

/// How a line is drawn: each layer of its letters, from the back, its box, and
/// the room round it and in it.
typedef _Drawn = ({String letters, Color? box, String room, Rect? at});

_Drawn _drawnIn(WidgetTester tester, Finder root) {
  final boxes = find.descendant(
    of: root,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          (widget.decoration as BoxDecoration).gradient == null,
    ),
  );
  final box = tester.widget<DecoratedBox>(boxes.first);
  final around = tester.widget<Padding>(
    find.ancestor(of: boxes.first, matching: find.byType(Padding)).first,
  );
  return (
    letters: [
      for (final text in tester.widgetList<RichText>(
        find.descendant(of: root, matching: find.byType(RichText)),
      ))
        _look(text),
    ].join(' / '),
    box: (box.decoration as BoxDecoration).color,
    room: '${around.padding}, ${(box.child! as Padding).padding}',
    at: tester.getRect(boxes.first),
  );
}

/// A layer of letters in words, so that a difference can be read.
String _look(RichText text) {
  var style = const TextStyle();
  void take(InlineSpan span, TextStyle above) {
    final here = above.merge(span.style);
    if (span is! TextSpan) return;
    if (span.text != null) style = here;
    for (final child in span.children ?? const <InlineSpan>[]) {
      take(child, here);
    }
  }

  take(text.text, style);
  final stroke = style.foreground;
  return [
    text.text.toPlainText(),
    style.fontSize?.toStringAsFixed(3),
    style.fontFamily,
    style.fontFamilyFallback,
    style.fontWeight,
    style.fontStyle,
    style.height,
    style.letterSpacing,
    if (stroke == null)
      style.color
    else
      '${stroke.style} ${stroke.strokeWidth} ${stroke.strokeJoin} '
          '${stroke.color}',
    text.textAlign,
    text.textDirection,
  ].join(' · ');
}

/// Preferences that take 50 ms to write, and say when they have.
final class _Slow extends MemoryPreferences {
  _Slow(this.writes);

  final List<String> writes;

  @override
  Future<void> setRaw(String name, Object? value) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await super.setRaw(name, value);
    writes.add(name);
  }
}
