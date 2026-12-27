// The developer options in Settings, as the app has them (plan 6F, R6): each row
// plays what it says, the address is asked for as a link, a page that went
// meanwhile plays nothing, one picker at a time, and the switch counts at
// once. What a row looks like, how the page is laid out and its Back are
// test/features/settings/settings_page_test.dart's.
import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfRow, TvTextEntry;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/developer/developer.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import 'support/fakes.dart';
import 'support/pump_dev_page.dart';

final _l10n = AppLocalizationsEn();

/// A text entry that answers with [answer] and records every question.
class _Entry implements TvTextEntry {
  _Entry(this.answer);
  final FutureOr<String?> answer;
  final asked = <Map<String, Object?>>[];

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async {
    asked.add({
      'initial': initial,
      'hint': hint,
      'title': title,
      'submitLabel': submitLabel,
      'obscure': obscure,
      'keyboardType': keyboardType,
      'textInputAction': textInputAction,
    });
    return answer;
  }
}

const _file = 'Play local video file';
const _address = 'Stream URL';
const _torrent = 'Stream torrent';

Finder _row(String title) => find.widgetWithText(NfRow, title);

Future<void> _tap(WidgetTester tester, String title) async {
  await tester.ensureVisible(_row(title));
  await tester.pumpAndSettle();
  await tester.tap(_row(title));
  await tester.pump();
}

void main() {
  setUpAll(loadAppTestFonts);

  late Preferences prefs;
  setUp(() async => prefs = await testPreferences());

  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    FakeNavigator? nav,
    FakePicker? picker,
    TvTextEntry? entry,
  }) async {
    await pumpDevPage(
      tester,
      preset: preset,
      locale: locale,
      nav: nav,
      picker: picker,
      entry: entry,
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    await tester.pumpAndSettle();
  }

  group('the page', () {
    testWidgets('says what each row is, in two groups, under the size of the '
        'window', (tester) async {
      await pump(tester, preset: FormFactorPreset.tabletPortrait);
      expect(
        [
          for (final row in tester.widgetList<NfRow>(find.byType(NfRow)))
            (row.title, row.line),
        ],
        [
          (_file, 'Play any video from device'),
          (_address, 'Play from network URL'),
          (_torrent, 'Select a local torrent file to play'),
          (_l10n.viewLogs, 'View application activity & errors'),
          ('QoE log', 'Writes playback timings to the app log'),
        ],
      );
      expect(find.text(_l10n.debugTools), findsOneWidget);
      expect(find.text('Diagnostics'), findsOneWidget);
      expect(find.text('Display: 834 × 1194 dp at 2.0×'), findsOneWidget);
    });

    testWidgets('the size reads left to right in every language, at the start '
        'of the line', (tester) async {
      await pump(tester, locale: const Locale('ar'));
      final text = find.descendant(
        of: find.byType(DevDisplayReadout),
        matching: find.byType(Text),
      );
      expect(Directionality.of(tester.element(text)), TextDirection.ltr);
      expect(tester.getRect(text).right, 390 - 20);
    });

    testWidgets('a TV starts on the first row, moves as a list, and has "Save '
        'report"', (tester) async {
      final nav = FakeNavigator();
      await pump(
        tester,
        preset: FormFactorPreset.tv,
        nav: nav,
        entry: _Entry('http://host/a.mp4'),
      );
      const page = 'settings-app-developer';
      expectFocus('$page.play-file');
      for (final stop in [
        'play-address',
        'play-torrent',
        'logs',
        'report',
        'qoe-log',
        // It stays on the last row.
        'qoe-log',
      ]) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('$page.$stop');
      }
      await press(tester, 'UUUU');
      expectFocus('$page.play-address');
      await press(tester, 'O');
      await tester.pump();
      expect(nav.launches.single.videoUrl, 'http://host/a.mp4');
      expect(find.text('Display: 960 × 540 dp at 2.0×'), findsOneWidget);
    });
  });

  group('the rows that play', () {
    testWidgets('open the player with what they say', (tester) async {
      final nav = FakeNavigator();
      final picker = FakePicker(
        const PickedDevFile(name: 'a.mkv', path: '/d/a.mkv'),
      );
      await pump(
        tester,
        nav: nav,
        picker: picker,
        entry: _Entry('https://host/x/b.m3u8'),
      );
      for (final row in [_file, _address, _torrent]) {
        await _tap(tester, row);
      }
      expect(picker.asked, [true, false]);
      expect(picker.titles, ['Play local video file', 'Stream torrent']);
      expect(
        nav.launches.map((l) => (l.item.title, l.item.provider, l.videoUrl)),
        [
          ('a.mkv', 'Local', '/d/a.mkv'),
          ('b.m3u8', 'Remote', 'https://host/x/b.m3u8'),
          ('a.mkv', 'Torrent', '/d/a.mkv'),
        ],
      );
    });

    // The player matches the English ids alone (stream_resolver.dart's
    // `_directStream`): a translated one sent a link to the plugins, and a
    // picked torrent whose path lacks `.torrent` played as a plain file.
    testWidgets("send the player's own provider id in Hindi and Kannada", (
      tester,
    ) async {
      for (final locale in const [Locale('hi'), Locale('kn')]) {
        final nav = FakeNavigator();
        final l10n = lookupAppLocalizations(locale);
        await pump(
          tester,
          locale: locale,
          nav: nav,
          picker: FakePicker(const PickedDevFile(name: 'a.mkv', path: '/d/a')),
          entry: _Entry('https://host/x/b.m3u8'),
        );
        for (final row in [
          l10n.playLocalVideo,
          l10n.streamUrl,
          l10n.streamTorrent,
        ]) {
          await _tap(tester, row);
        }
        expect(nav.launches.map((l) => l.item.provider), [
          'Local',
          'Remote',
          'Torrent',
        ], reason: '$locale');
      }
    });

    testWidgets('ask for an address as typed', (tester) async {
      final entry = _Entry(null);
      await pump(tester, entry: entry);
      await _tap(tester, _address);
      expect(entry.asked.single, {
        'initial': '',
        'hint': 'Enter video URL (http, magnet, etc.)',
        'title': 'Stream URL',
        'submitLabel': 'Play',
        'obscure': false,
        'keyboardType': TextInputType.url,
        'textInputAction': TextInputAction.go,
      });
    });

    testWidgets('play nothing for a cancel, an empty answer and a blank one', (
      tester,
    ) async {
      final nav = FakeNavigator();
      for (final answer in [null, '', '  \n']) {
        await pump(tester, nav: nav, entry: _Entry(answer));
        await _tap(tester, _address);
      }
      expect(nav.launches, isEmpty);
    });

    testWidgets('title a link with no name in it Network Stream', (
      tester,
    ) async {
      final nav = FakeNavigator();
      await pump(tester, nav: nav, entry: _Entry('magnet:?xt=urn:btih:abc'));
      await _tap(tester, _address);
      expect(nav.launches.single.item.title, _l10n.networkStream);
    });

    testWidgets('play nothing when the page went while a link was typed or a '
        'file was picked', (tester) async {
      final nav = FakeNavigator();
      final typed = Completer<String?>();
      final picker = FakePicker()..gate = Completer<PickedDevFile?>();
      await pump(tester, nav: nav, entry: _Entry(typed.future), picker: picker);
      await _tap(tester, _address);
      await tester.pumpWidget(const SizedBox());
      typed.complete('https://host/a.mp4');
      await tester.pump();

      await pump(tester, nav: nav, picker: picker);
      await _tap(tester, _file);
      expect(picker.asked, [true]);
      await tester.pumpWidget(const SizedBox());
      picker.gate!.complete(
        const PickedDevFile(name: 'a.mkv', path: '/d/a.mkv'),
      );
      await tester.pump();
      expect(nav.launches, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('open one picker at a time, and the row keeps the focus', (
      tester,
    ) async {
      final picker = FakePicker()..gate = Completer<PickedDevFile?>();
      await pump(tester, preset: FormFactorPreset.tv, picker: picker);
      await press(tester, 'OO');
      expect(picker.asked, [true]);
      expectFocus('settings-app-developer.play-file');
      // Another row's is refused too.
      await press(tester, 'DDO');
      expect(picker.asked, [true]);
      picker.gate!.complete(null);
      await tester.pumpAndSettle();
      picker.gate = null;
      await press(tester, 'O');
      expect(picker.asked, [true, false]);
      expectFocus('settings-app-developer.play-torrent');
    });
  });

  testWidgets('"QoE log" is kept', (tester) async {
    await pump(tester);
    await _tap(tester, 'QoE log');
    await tester.pumpAndSettle();
    expect(prefs.peek(PrefKeys.devQoeLog), isTrue);
  });
}
