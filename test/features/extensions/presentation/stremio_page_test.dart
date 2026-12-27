// Stremio's page (plan 6G-4) as a finger, a pointer, the keys and a screen reader
// use it: what stands on it for each state, what never moves by itself, that
// nothing is cut off at any text size, and that no address shows. What it does
// under a remote is `stremio_tv_test.dart`'s, and what each part comes to the
// controller's.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, threadTime;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_feed_state.dart'
    show ExploreFeedLive;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/common/widgets/row_list.dart' show SliverRowList;
import 'package:skystream/features/extensions/application/address_in_hand.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/hub_columns.dart'
    show HubColumnsDelegate;
import 'package:skystream/features/extensions/presentation/hub_layout.dart';
import 'package:skystream/features/extensions/presentation/stremio_lines.dart';
import 'package:skystream/features/extensions/presentation/stremio_row.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart';
import '../../../support/browser_probe.dart';
import '../../../support/builds.dart';
import '../../../support/fake_sign_in_probe.dart';
import '../../../support/page_names.dart' show expectLive;
import '../../../support/settings_frame.dart';
import '../domain/support/hub_shelf.dart' show faultOf;
import '../support/detail_world.dart' show settle;
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';
import '../support/stremio_stage.dart';

const _search = '$stremioGroup.search';
const _check = '$stremioGroup.check';
const _add = '$stremioGroup.add';
const _retry = '$stremioGroup.${StremioLine.retry}';

/// The toast as it is drawn, whose widget the kit keeps to itself.
final Finder _toastCard = find.byWidgetPredicate(
  (widget) => '${widget.runtimeType}' == 'NfToastCard',
);

/// Two hours ago, and a bit: a test's clock may start before this is read.
final DateTime _today = DateTime.now().subtract(
  const Duration(hours: 2, minutes: 5),
);

final _nimbus = StagedAddon(
  'Nimbus',
  checkedAt: _today,
  description: 'Films and series in English, with subtitles.',
);
final _orbit = StagedAddon('Orbit', on: false, checkedAt: _today);
final _quill = StagedAddon(
  'Quill',
  checkedAt: _today,
  fault: faultOf(CatalogFaultCode.timeout, host: 'quill.test'),
);
final _tidal = StagedAddon(
  'Tidal',
  checkedAt: _today,
  fault: faultOf(CatalogFaultCode.needsPerson, host: 'tidal.test'),
);
const _umbra = StagedAddon('Umbra', needsSetup: true);
const _reef = StagedAddon('Reef', description: 'Films of the sea.');
const _slate = StagedAddon('Slate', needsSetup: true);
const _cinemeta = StagedAddon.cinemeta();
const _subtitles = StagedAddon.openSubtitles();

/// Every state a row can have, and a directory.
StremioStage _whole() {
  final stage = StremioStage(
    addons: [
      _nimbus,
      _orbit,
      _quill,
      _tidal,
      _umbra,
      const StagedAddon.cinemeta(on: false),
    ],
  )..lists([_reef, _slate]);
  stage.hub.siteCheck('tidal.test', HostCheckState.needsPerson);
  return stage;
}

Future<HubNavigator> _pump(
  WidgetTester tester,
  StremioStage stage, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
  SafeStartDecision decision = SafeStartDecision.normal,
  FakeSignInProbe? wifi,
}) async {
  final navigator = await pumpHub(
    tester,
    stage.hub,
    page: settingsPageAt('stremio'),
    more: [
      ...stage.more,
      if (wifi != null) signInProbeProvider.overrideWithValue(wifi),
    ],
    preset: preset,
    size: size,
    textScale: textScale,
    locale: locale,
    decision: decision,
  );
  await settle(tester);
  return navigator;
}

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(StremioPage),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// Opens [tab], as a finger does.
Future<void> _toTab(WidgetTester tester, StremioTab tab) async {
  _scroll(tester).jumpTo(0);
  await tester.pump();
  // In large text the tabs are wider than a phone, and scroll.
  final name = hubStop('$stremioTabs.${tab.name}');
  await tester.ensureVisible(name);
  await tester.pump();
  await tester.tap(name);
  await settle(tester);
  expect(stremioStateOf(tester).tab, tab);
}

/// Scrolls until [what] is built, in the open tab and then in the other, and
/// brings it into sight.
Future<void> _show(WidgetTester tester, Finder what) async {
  for (final other in [false, true]) {
    if (what.evaluate().isNotEmpty) break;
    if (other) {
      await _toTab(
        tester,
        StremioTab.values.singleWhere(
          (tab) => tab != stremioStateOf(tester).tab,
        ),
      );
    }
    final scroll = _scroll(tester)..jumpTo(0);
    await tester.pump();
    while (what.evaluate().isEmpty && scroll.pixels < scroll.maxScrollExtent) {
      scroll.jumpTo((scroll.pixels + 300).clamp(0, scroll.maxScrollExtent));
      await tester.pump();
    }
  }
  await tester.ensureVisible(what);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await _show(tester, what);
  await tester.tap(what);
  await settle(tester);
}

/// What the row of [stop] says, each part it has.
String _says(WidgetTester tester, String stop) => [
  for (final part in ['name', 'line', 'note'])
    if (find.byKey(ValueKey<String>('$stop.$part')) case final found
        when found.evaluate().isNotEmpty)
      // An icon is a character for private use.
      textOf(
        tester,
        found,
      ).replaceAll(RegExp(r'[\s\p{Co}]+', unicode: true), ' ').trim(),
].where((text) => text.isNotEmpty).join(' | ');

/// What a tab counts, as it shows it; null for nothing.
int? _count(WidgetTester tester, StremioTab tab) => tester
    .widget<NfTabs>(find.byType(NfTabs))
    .tabs
    .singleWhere((one) => one.id == tab.name)
    .count;

/// What can be pressed in the open tab from the top down, by its id: on all of the
/// page's lines, whether they are in sight or not, and without the arrow back.
Future<List<String>> _order(WidgetTester tester) async {
  final seen = <String>[];
  final scroll = _scroll(tester)..jumpTo(0);
  await tester.pump();
  while (true) {
    for (final element in find.byType(FocusStop).evaluate()) {
      final id = (element.widget as FocusStop).id;
      if (id.startsWith('$stremioGroup.') &&
          !id.endsWith('.control') &&
          !id.endsWith('.toggle') &&
          id != '$stremioGroup.back' &&
          !seen.contains(id)) {
        seen.add(id);
      }
    }
    if (scroll.pixels >= scroll.maxScrollExtent) return seen;
    scroll.jumpTo((scroll.pixels + 300).clamp(0, scroll.maxScrollExtent));
    await tester.pump();
  }
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText).first, text);
  await settle(tester);
}

void main() {
  setUpAll(loadAppTestFonts);

  group('what stands there', () {
    testWidgets('in one tab the add-ons as they are asked, in the other '
        'Discover, with its search', (tester) async {
      await _pump(tester, _whole());
      expect(await _order(tester), [
        _check,
        _add,
        for (final one in [_nimbus, _orbit, _quill, _tidal, _umbra, _cinemeta])
          one.stop,
      ]);
      await _toTab(tester, StremioTab.discover);
      expect(await _order(tester), [
        _check,
        _add,
        _search,
        _subtitles.entryStop,
        _reef.entryStop,
        _slate.entryStop,
      ]);
      await _show(tester, addonRow(_nimbus));
      expect(find.textContaining('Asked in this order.'), findsOneWidget);
    });

    testWidgets('each row says how it stands with its add-on', (tester) async {
      await _pump(tester, _whole(), preset: FormFactorPreset.desktop);
      // None says that it has catalogs.
      const gives = 'v1.0.0 | Details · Movies, Series';
      expect(_says(tester, _nimbus.stop), 'Nimbus $gives | Answered 2 h ago');
      expect(_says(tester, _orbit.stop), 'Orbit $gives | Off');
      expect(
        _says(tester, _quill.stop),
        startsWith("Quill $gives | Didn't answer 2 h ago: "),
      );
      expect(_says(tester, _umbra.stop), 'Umbra $gives | Not set up');
      expect(
        _says(tester, _cinemeta.stop),
        'Cinemeta $gives | '
        'Off. Still gives details and search to other add-ons.',
      );
      expect(_count(tester, StremioTab.addons), 6);
      await _show(tester, entryRow(_reef));
      expect(_says(tester, _reef.entryStop), 'Reef $gives | Films of the sea.');
    });

    testWidgets(
      'before the add-ons are read, rows that stand still and nothing '
      'of the rest',
      (tester) async {
        final stage = StremioStage(addons: null)..lists([_reef]);
        await _pump(tester, stage);
        for (final tab in StremioTab.values.reversed) {
          await _toTab(tester, tab);
          expect(_count(tester, tab), isNull);
          expect(find.byType(NfSkeleton), findsWidgets);
          expect(find.byType(StremioEntryView), findsNothing);
        }
        stage.put([_nimbus]);
        await settle(tester);
        expect(addonRow(_nimbus), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );

    testWidgets('a kind the app has no word for stands with a capital', (
      tester,
    ) async {
      const mist = StagedAddon('Mist', types: ['movie', 'tv', ' weather ']);
      await _pump(tester, StremioStage(addons: [mist]));
      expect(
        _says(tester, mist.stop),
        startsWith('Mist v1.0.0 | Details · Movies, Live TV, Weather'),
      );
    });

    testWidgets('without an add-on it says so, with Add and Discover under it, '
        'and the two starters are there', (tester) async {
      await _pump(
        tester,
        StremioStage(directory: const StremioDirectoryEmpty()),
      );
      expect(find.textContaining('No add-ons yet.'), findsOneWidget);
      // Nothing is there that could be checked.
      expect(await _order(tester), [
        _add,
        '$stremioGroup.${StremioLine.addFirst}',
        '$stremioGroup.${StremioLine.toDiscover}',
      ]);
      expect(_count(tester, StremioTab.addons), 0);
      expect(_count(tester, StremioTab.discover), 2);
      await _tap(tester, hubStop('$stremioGroup.${StremioLine.toDiscover}'));
      expect(entryRow(_cinemeta), findsOneWidget);
      expect(find.text("Stremio's list is empty right now."), findsOneWidget);
      expect(hubStop(_retry), findsNothing);
    });

    testWidgets('a shelf that could not be read says so, and Retry reads it '
        'again', (tester) async {
      final stage = StremioStage(addons: null);
      stage.hub.breakShelf(StateError('made up'));
      await _pump(tester, stage);
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      expect(find.textContaining('No add-ons yet.'), findsNothing);
      expect(hubStop('$stremioGroup.retry'), findsOneWidget);
      final reads = stage.hub.shelfReads;
      stage.put([_nimbus]);
      await tester.tap(hubStop('$stremioGroup.retry'));
      await settle(tester);
      expect(stage.hub.shelfReads, greaterThan(reads));
      expect(addonRow(_nimbus), findsOneWidget);
    });

    testWidgets('a start without extensions keeps the list, and offers nothing '
        'that would load', (tester) async {
      final stage = StremioStage(addons: [_nimbus, _quill])..lists([_reef]);
      await _pump(tester, stage, decision: hubSafeStart);
      expect(await _order(tester), [_nimbus.stop, _quill.stop]);
      expect(find.byType(NfTabs), findsNothing);
      expect(stage.asks, isEmpty);
      expect(stage.hub.passes, isEmpty);
    });

    testWidgets('and an add-on can still be turned off there, and removed', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus, _quill]);
      await _pump(tester, stage, decision: hubSafeStart);
      await _tap(tester, addonSwitch(_nimbus));
      expect(stage.hub.catalog.switched.single.enabled, isFalse);
      expect(_says(tester, _nimbus.stop), endsWith('| Off'));
      await tester.longPress(addonRow(_nimbus));
      await settle(tester);
      await tester.tap(find.text('Remove'));
      await settle(tester);
      await tester.tap(hubStop('confirm.ok'));
      await settle(tester);
      expect(stage.forgotten.single == _nimbus.url, isTrue);
    });

    testWidgets(
      'and without an add-on it says no more than that there is none',
      (tester) async {
        await _pump(tester, StremioStage(), decision: hubSafeStart);
        expect(find.text('No add-ons yet'), findsOneWidget);
        expect(find.textContaining('below'), findsNothing);
        expect(await _order(tester), isEmpty);
      },
    );
  });

  group('Discover that did not load', () {
    for (final (name, end, words) in [
      (
        'offline',
        const StremioDirectoryOffline(),
        "You're offline. Try again when you're connected.",
      ),
      // What is said of an address that somebody typed doesn't fit Stremio's.
      (
        'something else than a list',
        StremioDirectoryFailed(
          faultOf(CatalogFaultCode.webPage, host: 'directory.test'),
        ),
        "Stremio's list couldn't be read.",
      ),
      (
        'failed',
        StremioDirectoryFailed(
          faultOf(CatalogFaultCode.timeout, host: 'directory.test'),
        ),
        "Discover didn't load: ",
      ),
    ]) {
      testWidgets('$name: says why in its tab, with Retry, and the rest '
          'works', (tester) async {
        final stage = StremioStage(addons: [_nimbus], directory: end);
        await _pump(tester, stage);
        await _show(tester, hubStop(_retry));
        final handle = tester.ensureSemantics();
        await tester.pump();
        expectLive(tester, find.textContaining(words));
        handle.dispose();
        stage.lists([_reef]);
        await _tap(tester, hubStop(_retry));
        expect(find.textContaining(words), findsNothing);
        await _show(tester, entryRow(_reef));
        expect(entryRow(_reef), findsOneWidget);
        await _tap(tester, addonSwitch(_nimbus));
        expect(stage.addons.single.on, isFalse);
      });
    }
  });

  testWidgets(
    'a Wi-Fi that wants a sign-in is said where Discover did not load '
    'and on the add-on that did not answer, and both are asked again after '
    'it',
    (tester) async {
      final l10n = AppLocalizationsEn();
      final wifi = FakeSignInProbe(wanted: true);
      final stage = StremioStage(
        addons: [_nimbus, _quill],
        directory: StremioDirectoryFailed(
          faultOf(CatalogFaultCode.webPage, host: 'directory.test'),
        ),
      );
      await _pump(tester, stage, wifi: wifi);
      expect(_says(tester, _quill.stop), contains(l10n.wifiSignInTitle));
      expect(
        _says(tester, _nimbus.stop),
        isNot(contains(l10n.wifiSignInTitle)),
      );
      await _show(tester, hubStop(_retry));
      expect(find.textContaining("couldn't be read"), findsNothing);
      expect(find.text(l10n.wifiSignInOpen), findsOneWidget);
      await _tap(tester, hubStop(_retry));
      expect(wifi.opened, 1);

      final (asks, passes) = (stage.asks.length, stage.hub.passes.length);
      stage.lists([_reef]);
      comeBackSignedIn(tester, wifi);
      await settle(tester);
      expect(stage.asks, hasLength(asks + 1));
      expect(stage.hub.passes, hasLength(passes + 1));
      expect(find.text(l10n.wifiSignInOpen), findsNothing);
    },
  );

  group('a person', () {
    testWidgets('switches an add-on, and its row dims', (tester) async {
      final stage = StremioStage(addons: [_nimbus]);
      await _pump(tester, stage);
      await _tap(tester, addonSwitch(_nimbus));
      expect(stage.hub.catalog.switched.single.enabled, isFalse);
      expect(_says(tester, _nimbus.stop), endsWith('| Off'));
      await _tap(tester, addonSwitch(_nimbus));
      expect(_says(tester, _nimbus.stop), endsWith('Answered 2 h ago'));
    });

    testWidgets('sets one up by the button before its switch, where it has a '
        'website for that', (tester) async {
      const fjord = StagedAddon('Fjord', isConfigurable: true);
      final browser = BrowserProbe(tester);
      final stage = StremioStage(addons: [_nimbus, fjord, _umbra]);
      await _pump(tester, stage, preset: FormFactorPreset.desktop);
      expect(addonControl(_nimbus), findsNothing);
      for (final (one, label, name) in [
        (fjord, 'Settings', 'Settings, Fjord'),
        (_umbra, 'Set up', 'Set up Umbra'),
      ]) {
        expect(
          find.descendant(of: addonControl(one), matching: find.text(label)),
          findsOneWidget,
        );
        expect(
          tester.getSemantics(addonControl(one)).label,
          contains(name),
          reason: name,
        );
        expect(
          tester.getRect(addonControl(one)).right,
          lessThanOrEqualTo(tester.getRect(addonSwitch(one)).left),
        );
        await _tap(tester, addonControl(one));
        expect(browser.opened.last.host, one.host);
        expect(browser.opened.last.path.contains(StagedAddon.key), isTrue);
      }
      expect(browser.opened, hasLength(2));
      expect(stage.hub.catalog.switched, isEmpty);
      await _tap(tester, addonSwitch(fjord));
      expect(stage.hub.catalog.switched.single.enabled, isFalse);
      expect(addonControl(fjord), findsOneWidget);
    });

    testWidgets(
      'sees that button as a disc on a phone, with the switch still in '
      'the row',
      (tester) async {
        const fjord = StagedAddon('Fjord', isConfigurable: true);
        await _pump(tester, StremioStage(addons: [_nimbus, fjord]));
        expect(find.text('Settings'), findsNothing);
        final (row, gear, toggle) = (
          tester.getRect(addonRow(fjord)),
          tester.getRect(addonControl(fjord)),
          tester.getRect(addonSwitch(fjord)),
        );
        expect(gear.width, lessThanOrEqualTo(48));
        expect(gear.right, lessThanOrEqualTo(toggle.left));
        expect(row.right, greaterThanOrEqualTo(toggle.right));
        // Both rows are as high: the button takes no line of its own.
        expect(row.height, tester.getRect(addonRow(_nimbus)).height);
      },
    );

    // Two lines leave no room beside them there: both go under the text.
    testWidgets(
      'reads why one with that button didn\'t answer on a phone, with '
      'both under it and all of it in the row',
      (tester) async {
        StagedAddon failed(String name, {bool isConfigurable = false}) =>
            StagedAddon(
              name,
              checkedAt: _today,
              isConfigurable: isConfigurable,
              fault: faultOf(CatalogFaultCode.timeout, host: 'made-up.test'),
            );
        final mist = failed('Mist'),
            fjord = failed('Fjord', isConfigurable: true);
        await _pump(tester, StremioStage(addons: [mist, fjord, _nimbus]));
        final row = tester.getRect(addonRow(fjord));
        expect(row.height, greaterThan(tester.getRect(addonRow(mist)).height));
        final said = tester.getRect(
          find.descendant(
            of: addonRow(fjord),
            matching: find.textContaining('answer'),
          ),
        );
        for (final part in [addonControl(fjord), addonSwitch(fjord)]) {
          final box = tester.getRect(part);
          expect(box.center.dy, greaterThan(said.bottom));
          expect(box.bottom, lessThanOrEqualTo(row.bottom));
        }
      },
    );

    testWidgets('is told where a switch could not be kept', (tester) async {
      final stage = StremioStage(addons: [_nimbus])
        ..error = CatalogUnexpected(
          system: ExtensionSystem.stremio,
          subject: 'made up',
          cause: StateError(_nimbus.url),
        );
      await _pump(tester, stage);
      await _tap(tester, addonSwitch(_nimbus));
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      expect(_says(tester, _nimbus.stop), endsWith('Answered 2 h ago'));
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('is told where a move could not be kept', (tester) async {
      final stage = StremioStage(addons: [_nimbus, _quill]);
      await _pump(tester, stage);
      stage.error = CatalogUnexpected(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        cause: StateError(_nimbus.url),
      );
      await tester.longPress(addonRow(_nimbus));
      await settle(tester);
      await tester.tap(find.text('Move down'));
      await settle(tester);
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      expect(stage.addons.first.name, 'Nimbus');
      await tester.pump(const Duration(seconds: 10));
    });

    // One press on Install would put the plain setup in the place of theirs, and
    // forget their address (6G-R9).
    testWidgets('comes from an entry that is there to their own setup of it', (
      tester,
    ) async {
      const own = StagedAddon('Reef', at: 'https://reef.test/other/x.json');
      // The starters are there, so no other row offers an install.
      final stage = StremioStage(addons: [_nimbus, _cinemeta, _subtitles])
        ..lists([_reef])
        ..known.add(own);
      await _pump(tester, stage);
      await stremioPageOf(tester).add(own.url, scope: CallScope());
      await settle(tester);
      await _show(tester, entryRow(_reef));
      expect(_says(tester, _reef.entryStop), endsWith('| Installed'));
      await _tap(tester, entryRow(_reef));
      expect(hubStop('settings-stremio-detail.install'), findsNothing);
      expect(hubStop('settings-stremio-detail.enabled'), findsOneWidget);
      await _tap(tester, hubStop('settings-stremio-detail.close'));
      await tester.longPress(entryRow(_reef));
      await settle(tester);
      expect(find.text('Install'), findsNothing);
      expect(find.text('Remove'), findsOneWidget);
    });

    // Nobody has read theirs yet, so the entry can't know of it.
    testWidgets('keeps their own setup when they install the listed one', (
      tester,
    ) async {
      const own = StagedAddon(
        'Reef',
        at: 'https://reef.test/other/x.json',
        isRead: false,
      );
      final stage = StremioStage(addons: [_nimbus, own])..lists([_reef]);
      await _pump(tester, stage);
      await _show(tester, entryRow(_reef));
      await _tap(tester, entryControl(_reef));
      expect(find.textContaining('Already added'), findsOneWidget);
      expect(_says(tester, _reef.entryStop), endsWith('| Installed'));
      expect(stage.addons, hasLength(2));
      expect(stage.addons.last.url == own.url, isTrue);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('is told that "Add again" took another setup\'s place', (
      tester,
    ) async {
      const one = StagedAddon('Marsh', catalogs: ['movie']);
      const other = StagedAddon(
        'Marsh',
        catalogs: ['movie'],
        at: 'https://marsh.test/two/x.json',
      );
      final stage = StremioStage(addons: [one, _orbit])..known.add(other);
      await _pump(tester, stage);
      await stremioPageOf(tester).remove(one.token);
      await stremioPageOf(tester).add(other.url, scope: CallScope());
      await settle(tester);
      expect(stage.addons.map((one) => one.name), ['Orbit', 'Marsh']);
      await tester.pump(const Duration(seconds: 10));
      await _tap(tester, addonControl(one));
      // Its catalogs are where they were.
      expect(find.textContaining('Explore'), findsNothing);
      expect(
        find.textContaining('The new setup replaced the old one.'),
        findsOneWidget,
      );
      expect(stage.addons, hasLength(2));
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('installs from Discover: the row says so where it stands, and '
        'nothing jumps', (tester) async {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef, _slate]);
      await _pump(tester, stage);
      await _show(tester, entryRow(_reef));
      final at = tester.getRect(entryRow(_reef));
      final hold = stage.hold = Completer<void>();
      await tester.tap(entryControl(_reef));
      await settle(tester);
      expect(_says(tester, _reef.entryStop), endsWith('| Installing…'));
      expect(tester.getRect(entryRow(_reef)), at);
      hold.complete();
      await settle(tester);
      expect(_says(tester, _reef.entryStop), endsWith('| Installed'));
      expect(entryControl(_reef), findsNothing);
      expect(tester.getRect(entryRow(_reef)), at);
      expect(stage.addons.last.name, 'Reef');
      expect(find.textContaining('Added'), findsNothing, reason: 'no toast');
    });

    // What such an add-on brings shows on another tab, and its row can't say so.
    for (final (name, add) in <(String, bool)>[
      ('installs from Discover', false),
      ('adds by its address', true),
    ]) {
      testWidgets('who $name an add-on that has catalogs alone is told where '
          'they are, and brought there', (tester) async {
        const only = StagedAddon('Lagoon', catalogs: ['movie']);
        final stage = StremioStage(addons: [_nimbus])..lists([only]);
        final navigator = await _pump(tester, stage);
        if (add) {
          await _tap(tester, hubStop(_add));
          await tester.enterText(find.byType(EditableText).last, only.url);
          await settle(tester);
          await tester.tap(hubStop('form.add'));
          await settle(tester);
        } else {
          await _tap(tester, entryControl(only));
        }
        expect(find.textContaining('Lagoon'), findsAtLeast(2));
        expect(find.text('Its catalogs are in Explore'), findsOneWidget);
        await tester.tap(find.text('Explore'));
        await settle(tester);
        expect(navigator.tabs, [AppDestination.explore]);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(StremioPage)),
        );
        expect(
          container.read(preferencesProvider).peek(PrefKeys.exploreMode),
          ExploreMode.stremio.name,
        );
        expect(
          (container.read(exploreFeedProvider) as ExploreFeedLive).mode,
          ExploreMode.stremio,
        );
      });
    }

    testWidgets('is told nothing of Explore for one that has more, or that has '
        'to be set up first', (tester) async {
      const more = [
        StagedAddon(
          'Marsh',
          catalogs: ['movie'],
          resources: ['catalog', 'stream'],
        ),
        StagedAddon(
          'Fjord',
          catalogs: ['movie'],
          resources: ['catalog', 'subtitles'],
        ),
        StagedAddon('Brook', catalogs: ['movie'], needsSetup: true),
      ];
      final stage = StremioStage(addons: [_nimbus])..known.addAll(more);
      await _pump(tester, stage);
      for (final one in more) {
        await _tap(tester, hubStop(_add));
        await tester.enterText(find.byType(EditableText).last, one.url);
        await settle(tester);
        await tester.tap(hubStop('form.add'));
        await settle(tester);
        expect(find.textContaining('Added'), findsOneWidget, reason: one.name);
        expect(find.textContaining('Explore'), findsNothing, reason: one.name);
        await tester.pump(const Duration(seconds: 10));
        await settle(tester);
      }
    });

    testWidgets(
      'sees on the row that an install failed, and why in its detail',
      (tester) async {
        final stage = StremioStage()..lists([_reef]);
        await _pump(tester, stage);
        stage.error = CatalogUnreachable(
          system: ExtensionSystem.stremio,
          subject: 'made up',
          code: CatalogFaultCode.timeout,
          host: _reef.host,
        );
        await _tap(tester, entryControl(_reef));
        expect(_says(tester, _reef.entryStop), endsWith("| Couldn't install"));
        await _tap(tester, entryRow(_reef));
        expect(find.text("Couldn't install"), findsAtLeast(2));
        stage.error = null;
        await _tap(tester, hubStop('settings-stremio-detail.install'));
        expect(hubStop('settings-stremio-detail.enabled'), findsOneWidget);
      },
    );

    testWidgets('sets one up on its website, with nothing installed', (
      tester,
    ) async {
      final browser = BrowserProbe(tester);
      final stage = StremioStage()..lists([_slate]);
      await _pump(tester, stage);
      await _tap(tester, entryControl(_slate));
      expect(browser.opened.single.host, _slate.host);
      expect(browser.opened.single.path.endsWith('/configure'), isTrue);
      expect(stage.hub.catalog.added.length, 0);
    });

    testWidgets(
      'removes an add-on after a question, and adds it again from its '
      'row',
      (tester) async {
        final stage = StremioStage(addons: [_nimbus, _orbit, _quill]);
        await _pump(tester, stage);
        await tester.longPress(addonRow(_nimbus));
        await settle(tester);
        await tester.tap(find.text('Remove'));
        await settle(tester);
        expect(find.text('Remove Nimbus?'), findsOne);
        expect(find.textContaining('Its catalogs and sources go.'), findsOne);
        await tester.tap(hubStop('confirm.ok'));
        await settle(tester);
        expect(stage.forgotten.single == _nimbus.url, isTrue);
        expect(_says(tester, _nimbus.stop), endsWith('| Removed'));
        expect(find.text('Add again'), findsOneWidget);
        await _tap(tester, addonControl(_nimbus));
        expect(stage.givenBack.single == _nimbus.url, isTrue);
        expect(_says(tester, _nimbus.stop), endsWith('Answered 2 h ago'));
        expect(stage.addons.first.name, 'Nimbus');
      },
    );

    testWidgets('is told that Cinemeta goes on helping, unless it is switched '
        'off', (tester) async {
      for (final helps in [true, false]) {
        final stage = StremioStage(addons: [_cinemeta]);
        await tester.pumpWidget(const SizedBox());
        await pumpHub(
          tester,
          stage.hub,
          page: settingsPageAt('stremio'),
          more: stage.more,
          prefs: {'stremio_cinemeta_helps': helps},
        );
        await settle(tester);
        await tester.longPress(addonRow(_cinemeta));
        await settle(tester);
        await tester.tap(find.text('Remove'));
        await settle(tester);
        expect(
          find.textContaining('It still gives details and search'),
          helps ? findsOneWidget : findsNothing,
        );
        await tester.tap(hubStop('confirm.cancel'));
        await settle(tester);
        expect(stage.forgotten.length, 0);
      }
    });

    for (final (preset, textScale) in [
      (FormFactorPreset.phonePortrait, 1.0),
      (FormFactorPreset.phonePortrait, 1.5),
      (FormFactorPreset.phonePortrait, 2.0),
      (FormFactorPreset.tabletPortrait, 1.0),
      (FormFactorPreset.tabletPortrait, 2.0),
      (FormFactorPreset.desktop, 1.0),
    ]) {
      testWidgets(
        'adds one by its address, and is brought to its row, which the '
        'toast leaves free: ${preset.name}, text at $textScale',
        (tester) async {
          // The longest toast there is: a title, what it says, and a button.
          const shoal = StagedAddon(
            'Shoals of the Quiet Sea',
            catalogs: ['movie'],
          );
          final stage = StremioStage(addons: manyAddons(30, prefix: 'Mine'))
            ..known.add(shoal);
          await _pump(tester, stage, preset: preset, textScale: textScale);
          await _tap(tester, hubStop(_add));
          expect(
            find.textContaining("Paste an add-on's address"),
            findsOneWidget,
          );
          await tester.enterText(find.byType(EditableText).last, shoal.url);
          await settle(tester);
          await tester.tap(hubStop('form.add'));
          await settle(tester);
          // The toast stands over a phone's sheet until that has gone.
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('Its catalogs are in Explore'), findsOneWidget);
          expect(addonRow(shoal).hitTestable(), findsOneWidget);
          expect(
            tester.getRect(addonRow(shoal)).bottom,
            lessThanOrEqualTo(tester.getRect(_toastCard).top),
          );
          await tester.pump(const Duration(seconds: 10));
        },
      );
    }

    testWidgets('who adds one that is there is brought to it, and told', (
      tester,
    ) async {
      final mine = manyAddons(30, prefix: 'Mine');
      final stage = StremioStage(addons: mine)..known.addAll(mine);
      await _pump(tester, stage);
      await _tap(tester, hubStop(_add));
      await tester.enterText(find.byType(EditableText).last, mine[2].url);
      await settle(tester);
      await tester.tap(hubStop('form.add'));
      await settle(tester);
      expect(find.textContaining('Already added'), findsOneWidget);
      expect(addonRow(mine[2]).hitTestable(), findsOneWidget);
      expect(stage.addons, hasLength(30));
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('an address in hand opens the form with it', (tester) async {
      final stage = StremioStage(addons: [_nimbus])..known.add(_reef);
      final hand = AddressInHand()..leave(ExtensionSystem.stremio, _reef.url);
      await pumpHub(
        tester,
        stage.hub,
        page: settingsPageAt('stremio'),
        more: [...stage.more, addressInHandProvider.overrideWithValue(hand)],
      );
      await settle(tester);
      final field = tester.widget<EditableText>(find.byType(EditableText).last);
      expect(field.controller.text == _reef.url, isTrue);
    });

    testWidgets('checks them all, and Discover is asked anew', (tester) async {
      final stage = StremioStage(addons: [_nimbus, _orbit])..lists([_reef]);
      await _pump(tester, stage);
      final asked = stage.asks.length;
      await _tap(tester, hubStop(_check));
      expect(stage.hub.passes, isNotEmpty);
      expect(stage.asks, hasLength(asked + 1));
      expect(stage.asks.last.refresh, isTrue);
      stage.hub.pass.end();
      await settle(tester);
    });

    // One may be off because it didn't answer, and Discover is asked anew too.
    testWidgets('can check for updates with every add-on off', (tester) async {
      final stage = StremioStage(addons: [_orbit]);
      await _pump(tester, stage);
      final passes = stage.hub.passes.length;
      await _tap(tester, hubStop(_check));
      expect(stage.hub.passes, hasLength(passes + 1));
      stage.hub.pass.end();
      await settle(tester);
    });
  });

  group('the search', () {
    testWidgets(
      'leaves what matches in Discover, and none of a few add-ons out; '
      'Clear brings the tab back',
      (tester) async {
        final stage = StremioStage(
          addons: [_nimbus, const StagedAddon('Sea Films')],
        )..lists([_reef, _slate]);
        await _pump(tester, stage);
        await _toTab(tester, StremioTab.discover);
        final whole = await _order(tester);
        await _type(tester, 'sea');
        expect(_count(tester, StremioTab.discover), 1);
        expect(await _order(tester), [
          _check,
          _add,
          _search,
          '$_search.clear',
          _reef.entryStop,
        ]);
        expect(_count(tester, StremioTab.addons), 2);
        await _toTab(tester, StremioTab.addons);
        expect(await _order(tester), [
          _check,
          _add,
          _nimbus.stop,
          const StagedAddon('Sea Films').stop,
        ]);
        await _toTab(tester, StremioTab.discover);
        await _type(tester, 'zeta');
        expect(find.text('No add-on matches “zeta”'), findsOneWidget);
        await _tap(tester, hubStop('$_search.clear'));
        expect(await _order(tester), whole);
      },
    );

    testWidgets(
      'looks through the add-ons too where they are many, and each tab '
      'counts what it found',
      (tester) async {
        final stage = StremioStage(
          addons: [...manyAddons(10), const StagedAddon('Sea Films')],
        )..lists([_reef, _slate]);
        await _pump(tester, stage);
        await _type(tester, 'sea');
        expect(_count(tester, StremioTab.addons), 1);
        expect(_count(tester, StremioTab.discover), 1);
        expect(await _order(tester), [
          _check,
          _add,
          _search,
          '$_search.clear',
          const StagedAddon('Sea Films').stop,
        ]);
        await _toTab(tester, StremioTab.discover);
        expect(entryRow(_reef), findsOneWidget);
        expect(entryRow(_slate), findsNothing);
      },
    );

    testWidgets('is reached with /, and Esc leaves it for the first row', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus, _cinemeta, _subtitles])
        ..lists([_reef]);
      await _pump(tester, stage, preset: FormFactorPreset.desktop);
      await _toTab(tester, StremioTab.discover);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await settle(tester);
      expectFocus(_search);
      await _type(tester, 'reef');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(stremioStateOf(tester).query, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expectFocus(_reef.entryStop);
    });
  });

  group('nothing moves by itself', () {
    testWidgets('an add-on that comes above what a person looks at leaves it '
        'where it is', (tester) async {
      final stage = StremioStage(addons: manyAddons(60));
      await _pump(tester, stage);
      final looked = manyAddons(60)[30];
      await _show(tester, addonRow(looked));
      final at = tester.getRect(addonRow(looked));
      stage.put([_orbit, _quill, ...manyAddons(60)]);
      await settle(tester);
      expect(tester.getRect(addonRow(looked)), at);
    });

    testWidgets('an install from results that all fit leaves the page in its '
        'range', (tester) async {
      final stage = StremioStage(addons: [_nimbus])..lists([_reef, _slate]);
      await _pump(tester, stage);
      await _toTab(tester, StremioTab.discover);
      await _type(tester, 'reef');
      final scroll = _scroll(tester);
      expect(scroll.maxScrollExtent, 0, reason: 'all of it fits');
      final hold = stage.hold = Completer<void>();
      await tester.tap(entryControl(_reef));
      await settle(tester);
      hold.complete();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          scroll.pixels,
          lessThanOrEqualTo(scroll.maxScrollExtent),
          reason: 'frame $i',
        );
      }
      expect(_says(tester, _reef.entryStop), endsWith('| Installed'));
    });

    for (final (name, wait, touches, stays) in [
      ('right after they close it', Duration.zero, false, true),
      ('long after they close it', const Duration(seconds: 31), false, false),
      ('once they touch the page again', Duration.zero, true, false),
    ]) {
      testWidgets('an add-on above the one a person has opened says more '
          '$name: ${stays ? 'theirs stays' : 'the page stays'} where it is', (
        tester,
      ) async {
        final looked = manyAddons(30)[2];
        final stage = StremioStage(addons: [_nimbus, ...manyAddons(30)])
          ..lists([_reef]);
        await _pump(tester, stage);
        // In view as the page opens: nothing is scrolled for it.
        await tester.tap(addonRow(looked));
        await settle(tester);
        await tester.tap(hubStop('settings-stremio-detail.close'));
        await settle(tester);
        await tester.pump(wait);
        // A touch that presses nothing.
        if (touches) {
          await tester.tap(
            find.textContaining('Asked in this order.'),
            warnIfMissed: false,
          );
          await settle(tester);
        }
        final at = tester.getRect(addonRow(looked));
        expect(_scroll(tester).pixels, 0);
        stage.put([
          StagedAddon(
            'Nimbus',
            checkedAt: _today,
            description: _nimbus.description,
            fault: faultOf(CatalogFaultCode.timeout, host: 'nimbus.test'),
          ),
          ...manyAddons(30),
        ]);
        await settle(tester);
        final moved = tester.getRect(addonRow(looked)).top - at.top;
        final scrolled = _scroll(tester).pixels;
        expect(moved + scrolled, greaterThan(0), reason: 'it says more');
        expect(stays ? moved : scrolled, 0);
      });
    }

    for (final (columns, width) in const [
      ('one column', 800.0),
      ('two', 1440.0),
    ]) {
      testWidgets('Retry that fails again leaves alone who has scrolled on, in '
          '$columns', (tester) async {
        final stage = StremioStage(directory: const StremioDirectoryOffline());
        // So low that the starters fill it.
        final size = Size(width, 260);
        await _pump(
          tester,
          stage,
          preset: FormFactorPreset.desktop,
          size: size,
        );
        await _show(tester, hubStop(_retry));
        await focusOn(tester, _retry, page: StremioPage);
        stage.directory = null; // The next question waits.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(tester);
        expect(_scroll(tester).pixels, isPositive);
        final mouse = TestPointer(1, PointerDeviceKind.mouse)
          ..hover(tester.getCenter(find.byType(StremioPage)));
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, -4000)));
        await settle(tester);
        expect(_scroll(tester).pixels, 0);
        stage.asks.last.answer(const StremioDirectoryOffline());
        await settle(tester);
        expect(_scroll(tester).pixels, 0);
      });
    }

    testWidgets('a check of one add-on builds its row and no other', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus, _orbit, _umbra])
        ..lists([_reef]);
      await _pump(tester, stage, preset: FormFactorPreset.desktop);
      for (var i = 0; i < stage.hub.passes.length; i++) {
        stage.hub.passes[i].end();
        await settle(tester);
      }
      final built = await builtBy(tester, () async {
        unawaited(stremioPageOf(tester).check(_nimbus.token));
        await tester.pump();
        await tester.pump();
      });
      expect(built.whereType<StremioAddonView>().map((one) => one.token), [
        _nimbus.token,
      ]);
      expect(built.whereType<StremioEntryView>(), isEmpty);
      expect(built.whereType<StremioPage>(), isEmpty);
      stage.hub.pass.end();
      await settle(tester);
    });

    for (final (columns, most, preset) in [
      (1, 24, FormFactorPreset.phonePortrait),
      (2, 40, FormFactorPreset.desktop),
    ]) {
      testWidgets(
        'a page of 2,000 is built a screen at a time: ${preset.name}',
        (tester) async {
          final stage = StremioStage(addons: [_nimbus])
            ..lists(manyAddons(2000));
          await _pump(tester, stage, preset: preset);
          await _toTab(tester, StremioTab.discover);
          expect(find.byType(SliverGrid), findsExactly(columns - 1));
          int built() => find
              .byType(StremioEntryView, skipOffstage: false)
              .evaluate()
              .length;
          expect(built(), inInclusiveRange(4, most));
          _scroll(tester).jumpTo(_scroll(tester).maxScrollExtent);
          await tester.pump();
          expect(entryRow(manyAddons(2000).last), findsOneWidget);
          expect(built(), inInclusiveRange(4, most));
        },
      );
    }

    test('the layout of 2,000 is made in a fraction of a frame', () {
      final directory = directoryOf(manyAddons(2000));
      final rows = StremioRows(
        isReading: false,
        directory: directory,
        entries: directory.addons,
      );
      var least = const Duration(seconds: 1);
      var layout = HubLayout.none;
      for (var i = 0; i < 40; i++) {
        final took = threadTime(
          () => layout = stremioLayoutOf(
            rows,
            tab: StremioTab.discover,
            before: layout,
            isSearched: true,
            isSafeStart: false,
            opensSites: true,
          ),
        );
        if (took < least) least = took;
      }
      printOnFailure('$least');
      expect(layout.lines.length, greaterThanOrEqualTo(2000));
      expect(least, lessThan(const Duration(milliseconds: 4)));
    });

    // Each frame of a keyboard that comes up, or of a window that is dragged,
    // builds the page.
    for (final (columns, size) in const [
      (1, Size(880, 800)),
      (2, Size(1200, 800)),
    ]) {
      testWidgets(
        'a page that only gets lower or higher measures no row again: '
        '$columns',
        (tester) async {
          final stage = StremioStage(addons: [_nimbus])
            ..lists(manyAddons(2000));
          await _pump(
            tester,
            stage,
            preset: FormFactorPreset.desktop,
            size: size,
          );
          await _toTab(tester, StremioTab.discover);
          expect(find.byType(SliverGrid), findsExactly(columns - 1));
          // What was measured last, in one column or in two.
          Object measured() => find.byType(SliverGrid).evaluate().isEmpty
              ? tester.widget<SliverRowList>(find.byType(SliverRowList)).heights
              : (tester.widget<SliverGrid>(find.byType(SliverGrid)).gridDelegate
                        as HubColumnsDelegate)
                    .places;
          final before = measured();
          for (final height in [780.0, 640.0, 800.0]) {
            tester.view.physicalSize =
                Size(size.width, height) * tester.view.devicePixelRatio;
            await tester.pump();
            expect(measured(), same(before));
          }
          List<double> heights() =>
              tester.widget<SliverRowList>(find.byType(SliverRowList)).heights;
          // A narrower one has other lines, and a search fewer of them.
          tester.view.physicalSize =
              const Size(700, 800) * tester.view.devicePixelRatio;
          await settle(tester);
          expect(measured(), isNot(same(before)));
          final narrow = heights();
          expect(narrow.length, greaterThan(2000));
          await _type(tester, 'kind 3');
          expect(heights().length, lessThan(narrow.length));
          // Bold text takes more room, whatever the size.
          final plain = heights();
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(boldText: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          await tester.pump();
          await tester.pump();
          expect(heights(), isNot(same(plain)));
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('for everybody', () {
    testWidgets("on a page from right to left an author's sentence ends where "
        'it does by itself', (tester) async {
      // One that nobody has asked yet, and one of the directory.
      const coral = StagedAddon('Coral', description: 'Series of the sea.');
      final stage = StremioStage(addons: [coral])..lists([_reef]);
      await _pump(tester, stage, locale: const Locale('ar'));
      expect(find.text('\u2068Series of the sea.\u2069'), findsOneWidget);
      await _show(tester, entryRow(_reef));
      expect(find.text('\u2068Films of the sea.\u2069'), findsOneWidget);
    });

    for (final (name, scale, locale, size) in [
      ('at 100 % text', 1.0, null, const Size(360, 800)),
      ('at 200 % text', 2.0, null, const Size(360, 800)),
      ('at 200 % text on a narrow phone', 2.0, null, const Size(320, 640)),
      ('right to left', 1.0, const Locale('ar'), const Size(360, 800)),
      ('in Hindi', 1.0, const Locale('hi'), const Size(360, 800)),
      ('in Kannada at 200 %', 2.0, const Locale('kn'), const Size(360, 800)),
    ]) {
      testWidgets('$name nothing is cut off, and every target is 48 dp', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final stage = _whole();
        await _pump(
          tester,
          stage,
          size: size,
          textScale: scale,
          locale: locale,
        );
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        final measured = <String>{};
        var scroll = _scroll(tester);
        while (true) {
          for (final element in find.byType(FocusStop).evaluate()) {
            final id = (element.widget as FocusStop).id;
            if (!id.startsWith('$stremioGroup.')) continue;
            measured.add(id);
            final box = (element.renderObject! as RenderBox).size;
            expect(box.width, greaterThanOrEqualTo(48), reason: id);
            expect(box.height, greaterThanOrEqualTo(48), reason: id);
          }
          // A line whose place is too low for its words.
          for (final text in tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byType(StremioPage),
              matching: find.byType(RichText),
            ),
          )) {
            expect(
              text.textSize.height,
              lessThanOrEqualTo(text.size.height + 0.5),
              reason: text.text.toPlainText(),
            );
          }
          if (scroll.pixels >= scroll.maxScrollExtent) {
            if (stremioStateOf(tester).tab == StremioTab.discover) break;
            await _toTab(tester, StremioTab.discover);
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            scroll = _scroll(tester);
            continue;
          }
          scroll.jumpTo((scroll.pixels + 300).clamp(0, scroll.maxScrollExtent));
          await tester.pump();
        }
        expect(measured, containsAll([_check, _search, _add, _reef.entryStop]));
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }

    testWidgets('a row is one button that says all of it, and its switch '
        'another that names it', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, StremioStage(addons: [_nimbus]));
      final row = tester.getSemantics(
        find
            .ancestor(
              of: addonRow(_nimbus),
              matching: find.byType(NfInteractive),
            )
            .first,
      );
      expect(row.label, contains('Nimbus'));
      expect(row.label, contains('Answered'));
      final toggle = tester.getSemantics(addonSwitch(_nimbus));
      expect(toggle.label, contains('Nimbus'));
      expect(toggle.flagsCollection.isToggled, isNot(Tristate.none));
      handle.dispose();
    });
  });

  // Its address can hold a key: nothing of it stands for the name.
  testWidgets('an add-on without a name, at an address that reads no host, is '
      'called an add-on on its row, in its detail and in the question', (
    tester,
  ) async {
    const nameless = StagedAddon(
      '',
      isRead: false,
      at: '/${StagedAddon.key}/manifest.json',
    );
    await _pump(tester, StremioStage(addons: [nameless]));
    void look(String when) {
      expect(find.textContaining('Add-on'), findsWidgets, reason: when);
      expect(
        find.textContaining(StagedAddon.key).evaluate().isEmpty,
        isTrue,
        reason: when,
      );
    }

    expect(_says(tester, nameless.stop).split(' | ').first, 'Add-on');
    look('the row');
    await _tap(tester, addonRow(nameless));
    expect(hubStop('settings-stremio-detail.enabled'), findsOneWidget);
    expect(find.text('Add-on').hitTestable(), findsOneWidget);
    look('the detail');
    await tester.tap(hubStop('settings-stremio-detail.close'));
    await settle(tester);
    await tester.longPress(addonRow(nameless));
    await settle(tester);
    await tester.tap(find.text('Remove'));
    await settle(tester);
    expect(find.text('Remove Add-on?'), findsOneWidget);
    look('the question');
  });

  // An add-on's address can hold a person's key (6G-R8).
  testWidgets(
    "nobody's address is in a widget, a label, a log line or a stop",
    (tester) async {
      final handle = tester.ensureSemantics();
      final stage = _whole();
      await _pump(tester, stage, preset: FormFactorPreset.desktop);
      await _tap(tester, addonRow(_nimbus));
      bool holds(String? text) => text?.contains(StagedAddon.key) ?? false;
      void look(String when) {
        for (final element in find.byType(RichText).evaluate()) {
          final text = (element.widget as RichText).text.toPlainText();
          expect(holds(text), isFalse, reason: '$when: a text');
        }
        for (final element in find.byType(FocusStop).evaluate()) {
          final id = (element.widget as FocusStop).id;
          expect(holds(id), isFalse, reason: '$when: a stop');
        }
        final nodes = find.semantics.byPredicate((_) => true).evaluate();
        expect(nodes.length, greaterThan(5), reason: '$when: labels are there');
        for (final node in nodes) {
          final said = [
            node.label,
            node.value,
            node.hint,
            node.tooltip,
            node.identifier,
          ];
          expect(said.any(holds), isFalse, reason: '$when: a label');
        }
      }

      Future<void> leave() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester);
      }

      look('the detail');
      await leave();
      await tester.tap(
        addonRow(_nimbus),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await settle(tester);
      expect(find.text('Remove'), findsOneWidget);
      look('the menu');
      await leave();
      await _tap(tester, entryRow(_reef));
      expect(hubStop('settings-stremio-detail.install'), findsOneWidget);
      look("an entry's detail");
      await leave();
      // A refusal that names the host of what was typed.
      stage.error = const CatalogUnreachable(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        code: CatalogFaultCode.timeout,
        host: 'nothing.test',
      );
      await _tap(tester, hubStop(_add));
      await tester.enterText(
        find.byType(EditableText).last,
        'https://nothing.test/${StagedAddon.key}/manifest.json',
      );
      await settle(tester);
      await tester.tap(hubStop('form.add'));
      await settle(tester);
      // What was typed stands in its field, and nowhere else. The field is emptied
      // without the form hearing of it: typing would take the reason away.
      final field = find.byType(EditableText).last;
      tester.widget<EditableText>(field).controller.text = 'x';
      await settle(tester);
      expect(
        find.textContaining('nothing.test takes too long'),
        findsOneWidget,
        reason: 'it was refused, and says why',
      );
      look('the form after a refusal');
      await leave();
      stage.error = CatalogUnexpected(
        system: ExtensionSystem.stremio,
        subject: 'made up',
        cause: StateError(_nimbus.url),
      );
      await _tap(tester, addonSwitch(_nimbus));
      look('a toast');
      expect(holds(stage.hub.log.join('\n')), isFalse, reason: 'the log');
      await tester.pump(const Duration(seconds: 10));
      handle.dispose();
    },
  );
}
