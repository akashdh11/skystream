// What the player says over the picture: in which words, on which side, clear of
// the bars, and that it takes no touch.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show VideoFit;
import 'package:sky_test/sky_test.dart' show skipGoldens;
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_feedback.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../support/drawn_text.dart';

const _windows = {
  DeviceClass.phone: Size(844, 390),
  DeviceClass.tablet: Size(1180, 820),
  DeviceClass.desktop: Size(1440, 810),
  DeviceClass.tv: Size(960, 540),
};

final _hour = SeekBarModel(
  value: const PlaybackValue(
    position: Duration(minutes: 30),
    duration: Duration(hours: 1),
  ),
  facts: const SeekFacts(device: DeviceClass.phone),
);

class _Said {
  final readout = PlayerReadout();
  final mode = ValueNotifier(ChromeMode.hidden);
  int touched = 0;

  Future<void> show(
    WidgetTester tester, {
    DeviceClass device = DeviceClass.phone,
    Size? window,
    Locale locale = const Locale('en'),
    double textScale = 1,
    int maxVolume = 200,
    Color behind = const Color(0xFF000000),
    PlayerNotice? notice,
  }) async {
    tester.view
      ..physicalSize = window ?? _windows[device]!
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: ColoredBox(
            color: behind,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(onTap: () => touched++),
                PlayerFeedback(
                  device: device,
                  readout: readout,
                  mode: mode,
                  seekBar: ValueNotifier(_hour),
                  maxVolume: maxVolume,
                  notice: notice,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> say(WidgetTester tester, PlayerSaid said) async {
    readout.say(said, going: true);
    await tester.pump();
    expect(tester.takeException(), isNull);
  }
}

/// What a screen reader reads out, and that it does so by itself.
String _spoken(WidgetTester tester) {
  final node = tester.getSemantics(
    find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.liveRegion == true,
    ),
  );
  expect(node.flagsCollection.isLiveRegion, isTrue);
  return node.label;
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('with nothing to say there is nothing', (tester) async {
    final said = _Said();
    await said.show(tester);
    expect(find.byType(LayoutBuilder), findsNothing);
    await said.say(tester, const SaidVolume(40));
    expect(find.text('40%'), findsOneWidget);
    said.readout.clear();
    await tester.pump();
    expect(find.byType(LayoutBuilder), findsNothing);
  });

  testWidgets('what the film waits for stands at the top until that is over, '
      'and gives way to another pill for its moment', (tester) async {
    final semantics = tester.ensureSemantics();
    final said = _Said();
    await said.show(tester, notice: const ReconnectingNotice());
    final reconnecting = find.byKey(PlayerKeys.statusNotice);
    expect(reconnecting, findsOneWidget);
    expect(_spoken(tester), 'Reconnecting…');
    final alone = tester.getRect(reconnecting);

    said.mode.value = ChromeMode.full;
    await tester.pump();
    expect(tester.getRect(reconnecting).top, greaterThan(alone.top));

    await said.say(tester, const SaidVolume(40));
    expect(reconnecting, findsOneWidget);
    await said.say(tester, const SaidRate(1.5));
    expect(reconnecting, findsNothing);
    said.readout.clear();
    await tester.pump();
    expect(reconnecting, findsOneWidget);

    await said.show(tester);
    expect(reconnecting, findsNothing);
    semantics.dispose();
  });

  testWidgets('each thing in its words, and the same for a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final said = _Said();
    await said.show(tester);
    for (final (what, words, spoken) in <(PlayerSaid, String, String)>[
      (const SaidSeek(Duration(seconds: 30)), '30s', 'Forward 30 seconds'),
      (const SaidSeek(Duration(seconds: -10)), '10s', 'Rewind 10 seconds'),
      (const SaidVolume(40), '40%', 'Volume: 40%'),
      (const SaidBrightness(0.655), '66%', 'Brightness: 66%'),
      (const SaidRate(1.5), '1.5x', '1.5x'),
      (const SaidFit(VideoFit.stretch), 'Stretch', 'Stretch'),
      (const SaidRate(2, held: true), '2x', '2x'),
      (
        const SaidSubtitleDelay(Duration(milliseconds: -50)),
        'Subtitle delay: −50 ms',
        'Subtitle delay: −50 ms',
      ),
      (
        const SaidSubtitleDelay(Duration(milliseconds: 100)),
        'Subtitle delay: +100 ms',
        'Subtitle delay: +100 ms',
      ),
      (
        const SaidSubtitleDelay(Duration.zero),
        'Subtitle delay: 0 ms',
        'Subtitle delay: 0 ms',
      ),
      (
        const SaidTrack('English', audio: false),
        'Subtitles: English',
        'Subtitles: English',
      ),
      (const SaidTrack(null, audio: false), 'Subtitles: Off', 'Subtitles: Off'),
      (
        const SaidTrack('हिन्दी', audio: true),
        'Audio: हिन्दी',
        'Audio: हिन्दी',
      ),
      (
        const SaidSwipe(Duration(seconds: 45), 0.5125),
        '+45s (30:45)',
        '+45s (30:45)',
      ),
    ]) {
      await said.say(tester, what);
      expect(find.text(words), findsOneWidget, reason: '$what');
      expect(_spoken(tester), spoken);
    }
    semantics.dispose();
  });

  testWidgets('a seek is told on the side it goes to, in every language', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      final said = _Said();
      await said.show(tester, locale: locale);
      final middle = _windows[DeviceClass.phone]!.width / 2;
      await said.say(tester, const SaidSeek(Duration(seconds: 10)));
      expect(
        tester.getCenter(find.textContaining('10s')).dx,
        greaterThan(middle + 100),
      );
      await said.say(tester, const SaidSeek(Duration(seconds: -20)));
      expect(
        tester.getCenter(find.textContaining('20s')).dx,
        lessThan(middle - 100),
      );
      await said.say(tester, const SaidVolume(10));
      expect(tester.getCenter(find.textContaining('10%')).dx, lessThan(100));
      await said.say(tester, const SaidBrightness(0.2));
      expect(tester.getCenter(find.textContaining('20%')).dx, greaterThan(744));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a pill keeps clear of the title, and of the subtitles below', (
    tester,
  ) async {
    for (final device in DeviceClass.values) {
      final said = _Said();
      await said.show(tester, device: device);
      final window = _windows[device]!;
      final metrics = PlayerMetrics(device: device, window: window);
      Rect pill(String text) => tester.getRect(
        find
            .ancestor(of: find.text(text), matching: find.byType(DecoratedBox))
            .first,
      );

      await said.say(tester, const SaidRate(1.5));
      expect(pill('1.5x').top, greaterThanOrEqualTo(metrics.titleBand.top));
      expect(pill('1.5x').bottom, lessThan(window.height / 4));
      expect(pill('1.5x').center.dx, closeTo(window.width / 2, 0.6));

      said.mode.value = ChromeMode.full;
      await said.say(tester, const SaidRate(1.25));
      expect(pill('1.25x').top, greaterThan(metrics.titleBand.bottom));
      expect(pill('1.25x').bottom, lessThan(window.height / 2));

      // The seek bar alone comes up without the title.
      said.mode.value = ChromeMode.seekBar;
      await tester.pump();
      expect(pill('1.25x').top, lessThan(metrics.titleBand.bottom));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a swipe has the seek bar to show it while that is up', (
    tester,
  ) async {
    final said = _Said()..mode.value = ChromeMode.full;
    await said.show(tester);
    await said.say(tester, const SaidSwipe(Duration(seconds: 5), 0.6));
    expect(find.textContaining('+5s'), findsNothing);
    said.mode.value = ChromeMode.hidden;
    await tester.pump();
    expect(find.textContaining('+5s'), findsOneWidget);
  });

  testWidgets('a volume that stops at 100 % says how it goes on', (
    tester,
  ) async {
    final said = _Said();
    await said.show(tester);
    await said.say(tester, const SaidVolume(100));
    expect(find.textContaining('Swipe up again'), findsNothing);
    await said.say(tester, const SaidVolume(100, held: true));
    expect(find.text('Swipe up again to go past 100%'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('its rail is as wide at 0 % as at 200 %', (tester) async {
    for (final device in [DeviceClass.phone, DeviceClass.tv]) {
      final said = _Said();
      await said.show(tester, device: device);
      final widths = <double>{};
      for (final level in [0, 40, 100, 200]) {
        await said.say(tester, SaidVolume(level));
        final rail = find
            .ancestor(
              of: find.text('$level%'),
              matching: find.byType(DecoratedBox),
            )
            .first;
        widths.add(tester.getSize(rail).width);
      }
      expect(widths, hasLength(1), reason: device.name);
    }
  });

  testWidgets('the volume shows what is made louder in another colour', (
    tester,
  ) async {
    final metrics = PlayerMetrics(
      device: DeviceClass.phone,
      window: _windows[DeviceClass.phone]!,
    );
    final Size(:width, :height) = metrics.railLine;
    Rect from(double low, double high) =>
        Rect.fromLTRB(0, height * (1 - high), width, height * (1 - low));
    final line = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.size == metrics.railLine,
    );

    for (final (most, level, boost) in const [
      (200, 150, true),
      (200, 80, false),
      (100, 100, false),
    ]) {
      final said = _Said();
      await said.show(tester, maxVolume: most);
      await said.say(tester, SaidVolume(level));
      final shown = level / most;
      final painted = paints
        ..clipRRect()
        ..rect(rect: from(0, 1), color: metrics.track);
      if (boost) {
        painted
          ..rect(rect: from(0, 100 / most), color: metrics.icon)
          ..rect(rect: from(100 / most, shown), color: metrics.boost);
      } else {
        painted.rect(rect: from(0, shown), color: metrics.icon);
      }
      expect(line, painted, reason: '$level of $most');
      expect(line, paintsExactlyCountTimes(#drawRect, boost ? 3 : 2));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('in Arabic and Hebrew a figure is read from left to right', (
    tester,
  ) async {
    for (final language in const ['ar', 'he', 'ur']) {
      final l10n = lookupAppLocalizations(Locale(language));
      for (final (what, figure) in const <(PlayerSaid, String)>[
        (SaidSwipe(Duration(seconds: 45), 0.5125), '+45s (30:45)'),
        (SaidSwipe(Duration(seconds: -5), 0.5), '−5s (30:00)'),
        (SaidRate(1.25), '1.25x'),
        (SaidSeek(Duration(seconds: 10)), '10s'),
        (SaidVolume(140), '140%'),
        (SaidBrightness(0.4), '40%'),
        (SaidSubtitleDelay(Duration(milliseconds: -50)), '−50 ms'),
        (SaidSubtitleDelay(Duration(milliseconds: 100)), '+100 ms'),
      ]) {
        final said = _Said();
        await said.show(tester, locale: Locale(language));
        await said.say(tester, what);
        final drawn = drawnText(tester, find.textContaining(figure));
        expect(drawn, contains(figure), reason: '$what, $language');
        if (what is SaidSubtitleDelay) {
          expect(drawn, startsWith(figure), reason: 'after its name');
          expect(find.textContaining(l10n.subtitleDelay), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('the seconds of a seek can be read over a white picture', (
    tester,
  ) async {
    final said = _Said();
    await said.show(tester, behind: const Color(0xFFFFFFFF));
    await said.say(tester, const SaidSeek(Duration(seconds: 10)));
    final text = find.text('10s');
    final disc = tester.widget<DecoratedBox>(
      find.ancestor(of: text, matching: find.byType(DecoratedBox)).first,
    );
    final ground = Color.alphaBlend(
      (disc.decoration as BoxDecoration).color!,
      const Color(0xFFFFFFFF),
    );
    final ink = tester.widget<Text>(text).style!.color!;
    expect(
      (ink.computeLuminance() + 0.05) / (ground.computeLuminance() + 0.05),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('no touch ends at it', (tester) async {
    final said = _Said();
    await said.show(tester);
    await said.say(tester, const SaidSeek(Duration(seconds: 10)));
    await tester.tapAt(tester.getCenter(find.text('10s')));
    expect(said.touched, 1);
  });

  testWidgets('it fits, in long languages, large text and small windows', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('hi'), Locale('kn')]) {
      for (final (device, window) in const [
        (DeviceClass.phone, Size(390, 844)),
        (DeviceClass.phone, Size(568, 320)),
        (DeviceClass.desktop, Size(480, 320)),
        (DeviceClass.tv, Size(960, 540)),
      ]) {
        final said = _Said();
        await said.show(
          tester,
          device: device,
          window: window,
          locale: locale,
          textScale: 2,
        );
        for (final what in const <PlayerSaid>[
          SaidSeek(Duration(seconds: 1230)),
          SaidVolume(100, held: true),
          SaidVolume(200),
          SaidBrightness(1),
          SaidSubtitleDelay(Duration(milliseconds: -12500)),
          SaidTrack(
            'English (United Kingdom), for the hard of hearing, by somebody',
            audio: false,
          ),
        ]) {
          await said.say(tester, what);
          for (final text in find.byType(Text).evaluate()) {
            final rect = tester.getRect(find.byWidget(text.widget));
            expect(
              (Offset.zero & window).contains(rect.topLeft) &&
                  (Offset.zero & window).contains(rect.bottomRight),
              isTrue,
              reason: '$what, $locale, $window: $rect',
            );
          }
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('golden: what it looks like', skip: skipGoldens, (tester) async {
    for (final device in DeviceClass.values) {
      final said = _Said();
      await said.show(tester, device: device, behind: const Color(0xFFFFFFFF));
      for (final (name, what) in const <(String, PlayerSaid)>[
        ('seek', SaidSeek(Duration(seconds: 30))),
        ('boost', SaidVolume(140)),
        ('held', SaidVolume(100, held: true)),
        ('brightness', SaidBrightness(0.4)),
        ('track', SaidTrack('English', audio: false)),
      ]) {
        await said.say(tester, what);
        await expectLater(
          find.byType(PlayerFeedback),
          matchesGoldenFile('goldens/player_says_${name}_${device.name}.png'),
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}
