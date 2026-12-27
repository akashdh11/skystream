// The detail of an add-on on Stremio's page (plan 6G-4): what it shows, what each
// button does, that it stays open and keeps the focus while the add-on changes or
// moves, what a screen reader hears of a move, and that a TV names the host of a
// website and shows neither its address nor a code (6G-R10).
import 'dart:async';

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, MethodChannel, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/extension_waits.dart' show HubCheck;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/hub_facts.dart'
    show HubSites;
import 'package:skystream/features/extensions/domain/stremio_detail.dart';
import 'package:skystream/features/extensions/domain/stremio_rows.dart';
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/features/extensions/presentation/detail_parts.dart'
    show DetailHeader;
import 'package:skystream/features/extensions/presentation/stremio_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import '../../../support/browser_probe.dart';
import '../../../support/settings_frame.dart';
import '../domain/support/hub_shelf.dart' show faultOf;
import '../support/detail_world.dart' show settle;
import '../support/hub_pump.dart';
import '../support/hub_remote.dart';
import '../support/stremio_stage.dart';

const _group = 'settings-stremio-detail';

String _in(String id) => '$_group.$id';

/// Two hours ago, and a bit: a test's clock may start before this is read.
final DateTime _today = DateTime.now().subtract(
  const Duration(hours: 2, minutes: 5),
);

final _nimbus = StagedAddon(
  'Nimbus',
  checkedAt: _today,
  description: 'Films and series in English, with subtitles.',
);
final _orbit = StagedAddon('Orbit', checkedAt: _today);
final _quill = StagedAddon('Quill', checkedAt: _today);
const _umbra = StagedAddon('Umbra', needsSetup: true);
const _reef = StagedAddon('Reef', description: 'Films of the sea.');
const _slate = StagedAddon('Slate', needsSetup: true);

Future<void> _pump(
  WidgetTester tester,
  StremioStage stage, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
}) async {
  await pumpHub(
    tester,
    stage.hub,
    page: settingsPageAt('stremio'),
    more: stage.more,
    preset: preset,
    size: size,
    textScale: textScale,
    locale: locale,
  );
  await settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pump();
  await tester.tap(what);
  await settle(tester);
}

/// Opens the detail of the row [stop] with the keys, so that the focus shows.
Future<void> _openByKey(WidgetTester tester, String stop) async {
  final page = tester.element(find.byType(StremioPage));
  InputModalityScope.revealFocus(page);
  expect(
    FocusEngine.of(page).focusStop(FocusMemory.routeKeyOf(page), stop),
    isTrue,
  );
  await tester.pump();
  await _key(tester, LogicalKeyboardKey.enter);
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await settle(tester);
}

Future<void> _tabTo(WidgetTester tester, String id) async {
  for (var i = 0; i < 14 && focusedStopId() != _in(id); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expectFocus(_in(id));
}

/// The detail's stops from the top down, without a dimmed button.
List<String> _stops(WidgetTester tester) => [
  for (final element in find.byType(FocusStop).evaluate())
    if (element.widget case FocusStop(:final id, :final focusNode)
        when id.startsWith('$_group.') && focusNode.canRequestFocus)
      id.substring(_group.length + 1),
];

String _priority(WidgetTester tester) =>
    textOf(tester, find.byKey(ValueKey<String>(_in('priority'))));

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('says how it stands, what it is and what can be done, on each '
      'device', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
    ]) {
      await tester.pumpWidget(const SizedBox());
      final stage = StremioStage(addons: [_nimbus, _orbit]);
      await _pump(tester, stage, preset: preset);
      await _tap(tester, addonRow(_nimbus));
      expect(_stops(tester), [
        'close',
        'enabled',
        'moveDown',
        'check',
        'remove',
      ], reason: preset.name);
      expect(find.text('Answered 2 h ago'), findsAtLeast(2));
      final head = find.byType(DetailHeader);
      Finder inHead(Finder what) => find.descendant(of: head, matching: what);
      expect(
        tester.getCenter(inHead(find.text('Nimbus'))).dy,
        closeTo(tester.getCenter(inHead(find.byType(NfExtensionTile))).dy, 1),
        reason: preset.name,
      );
      expect(_priority(tester), 'Priority 1 of 2');
      expect(find.textContaining('nimbus.test'), findsAtLeast(1));
      expect(find.textContaining('Films and series in English'), findsWidgets);
      await _tap(tester, hubStop(_in('close')));
      expect(hubStop(_in('close')), findsNothing);
    }
  });

  group('a move', () {
    testWidgets('keeps the focus on its button, the row goes with it, and a '
        'screen reader hears the place', (tester) async {
      final said = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
        SystemChannels.accessibility,
        (message) async {
          if (message case {
            'type': 'announce',
            'data': {'message': final String text},
          }) {
            said.add(text);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler(SystemChannels.accessibility, null),
      );
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill]);
      await _pump(tester, stage, preset: FormFactorPreset.desktop);
      await _openByKey(tester, _quill.stop);
      await _tabTo(tester, 'moveUp');
      await _key(tester, LogicalKeyboardKey.enter);
      expect(
        [for (final one in stage.addons) one.name],
        ['Nimbus', 'Quill', 'Orbit'],
      );
      expectFocus(_in('moveUp'));
      expect(_priority(tester), 'Priority 2 of 3');
      // At the end of the order the other way takes it.
      await _key(tester, LogicalKeyboardKey.enter);
      expectFocus(_in('moveDown'));
      expect(_priority(tester), 'Priority 1 of 3');
      expect(said, ['Priority 2 of 3', 'Priority 1 of 3']);
      await _key(tester, LogicalKeyboardKey.escape);
      expectFocus(_quill.stop);
    });

    testWidgets('is there for a finger too, in the row\'s menu', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus, _orbit]);
      await _pump(tester, stage);
      await tester.longPress(addonRow(_nimbus));
      await settle(tester);
      await tester.tap(find.text('Move down'));
      await settle(tester);
      expect([for (final one in stage.addons) one.name], ['Orbit', 'Nimbus']);
      expect(
        tester.getTopLeft(addonRow(_nimbus)).dy,
        greaterThan(tester.getTopLeft(addonRow(_orbit)).dy),
      );
    });
  });

  testWidgets(
    'a removal leaves it open with "Add again", which gives all of it '
    'back',
    (tester) async {
      final stage = StremioStage(addons: [_nimbus, _orbit]);
      await _pump(tester, stage, preset: FormFactorPreset.desktop);
      await _openByKey(tester, _nimbus.stop);
      await _tabTo(tester, 'remove');
      await _key(tester, LogicalKeyboardKey.enter);
      // The safe answer has the focus.
      expectFocus('confirm.cancel');
      await tester.tap(hubStop('confirm.ok'));
      await settle(tester);
      expect(_stops(tester), ['close', 'addAgain']);
      expect(stage.forgotten.single == _nimbus.url, isTrue);
      await _tap(tester, hubStop(_in('addAgain')));
      expect(_stops(tester), contains('enabled'));
      expect(stage.addons.first.name, 'Nimbus');
    },
  );

  testWidgets(
    'one of Discover turns into one of the person\'s as it is added',
    (tester) async {
      final stage = StremioStage()..lists([_reef]);
      await _pump(tester, stage, preset: FormFactorPreset.desktop);
      await _tap(tester, hubStop('$stremioTabs.discover'));
      await _openByKey(tester, _reef.entryStop);
      expectFocus(_in('install'));
      final hold = stage.hold = Completer<void>();
      await _key(tester, LogicalKeyboardKey.enter);
      // A second press does nothing.
      await _key(tester, LogicalKeyboardKey.enter);
      expect(stage.hub.catalog.added.length, 1);
      hold.complete();
      await settle(tester);
      expect(_stops(tester), ['close', 'enabled', 'check', 'remove']);
      expectFocus(_in('enabled'));
      // It is that add-on's detail from now on, also when it goes again.
      await _tap(tester, hubStop(_in('remove')));
      await tester.tap(hubStop('confirm.ok'));
      await settle(tester);
      expect(_stops(tester), ['close', 'addAgain']);
    },
  );

  testWidgets('one that is off says how it answered last, and can be asked '
      'again', (tester) async {
    final off = StagedAddon(
      'Slow',
      on: false,
      checkedAt: _today,
      fault: faultOf(CatalogFaultCode.timeout, host: 'slow.test'),
    );
    final stage = StremioStage(addons: [off]);
    await _pump(tester, stage);
    expect(find.textContaining("Didn't answer"), findsNothing);
    await _tap(tester, addonRow(off));
    expect(find.textContaining("Didn't answer 2 h ago: "), findsOneWidget);
    final passes = stage.hub.passes.length;
    await _tap(tester, hubStop(_in('check')));
    expect(stage.hub.passes, hasLength(passes + 1));
    expect(find.text('Checking…'), findsWidgets);
    stage.hub.pass.end();
    await settle(tester);
    expect(stage.addons.single.on, isFalse);
  });

  test("the app's two starters are told of in its own words, the others in "
      'their own', () {
    for (final language in ['en', 'hi', 'kn']) {
      final texts = StremioTexts(lookupAppLocalizations(Locale(language)));
      final said = [
        for (final one in const [
          StagedAddon.cinemeta(),
          StagedAddon.openSubtitles(),
        ])
          texts.about(one.item),
      ];
      expect(said, [
        texts.l10n.extAboutCinemeta,
        texts.l10n.extAboutOpenSubtitles,
      ]);
      const own = StagedAddon(
        'Nimbus',
        description: ' Clouds, all day. ',
        types: ['movie', 'series', 'Weather'],
      );
      expect(texts.about(own.item), 'Clouds, all day.');
      expect(
        texts.line(own.item),
        endsWith(' · ${texts.l10n.movies}, ${texts.l10n.series}, Weather'),
      );
    }
    final texts = StremioTexts(lookupAppLocalizations(const Locale('en')));
    expect(texts.about(const StagedAddon('Reef').item), isEmpty);
    expect(texts.about(null), isEmpty);
  });

  test('a browser that is too old for the check is to be updated only where '
      'a store can', () {
    final texts = StremioTexts(lookupAppLocalizations(const Locale('en')));
    for (final canUpdate in [true, false]) {
      final addon = StagedAddon(
        'Nimbus',
        fault: faultOf(CatalogFaultCode.needsPerson, host: 'nimbus.test'),
      );
      final row = StremioAddonRow.of(
        addon.shelved(0),
        sites: HubSites({
          'nimbus.test': HubCheck(
            host: 'nimbus.test',
            state: HostCheckState.outdated,
            canUpdate: canUpdate,
          ),
        }),
        cinemetaHelps: true,
      );
      expect(
        texts.state(StremioDetail(token: addon.token, row: row), _today)?.more,
        canUpdate ? texts.l10n.checkStateOutdated : texts.l10n.checkStateTooOld,
      );
    }
  });

  test('no reason is said twice, and none of it is lost', () {
    final texts = StremioTexts(lookupAppLocalizations(const Locale('en')));
    final now = _today.add(const Duration(hours: 2));
    var short = 0;
    for (final code in CatalogFaultCode.values) {
      // Its site's check has words of its own.
      if (code == CatalogFaultCode.needsPerson) continue;
      final slow = StagedAddon(
        'Slow',
        checkedAt: _today,
        fault: faultOf(code, host: 'slow.test'),
      );
      final detail = StremioDetail(
        token: slow.token,
        row: StremioAddonRow.of(
          slow.shelved(0),
          sites: HubSites(const {}),
          cinemetaHelps: true,
        ),
      );
      final (:title, :more) = texts.state(detail, now)!;
      final whole = texts.reason(slow.fault!);
      if (more == null) {
        short++;
        expect(title, endsWith(whole), reason: code.name);
      } else {
        expect(more, whole, reason: code.name);
        expect(title.contains(more), isFalse, reason: code.name);
      }
    }
    expect(short, greaterThan(0));
  });

  group('its site', () {
    testWidgets('is verified by the person, and the add-on asked again', (
      tester,
    ) async {
      final tidal = StagedAddon(
        'Tidal',
        checkedAt: _today,
        fault: faultOf(CatalogFaultCode.needsPerson, host: 'tidal.test'),
      );
      final stage = StremioStage(addons: [tidal]);
      stage.hub.siteCheck('tidal.test', HostCheckState.needsPerson);
      stage.hub.checks.verifyAnswer = (_) async => true;
      await _pump(tester, stage);
      final passes = stage.hub.passes.length;
      await _tap(tester, addonRow(tidal));
      await _tap(tester, hubStop(_in('verify')));
      expect(stage.hub.checks.verifyCalls, ['tidal.test']);
      expect(stage.hub.passes, hasLength(passes + 1));
      stage.hub.pass.end();
      await settle(tester);
    });

    testWidgets('that this browser is too old for opens the store', (
      tester,
    ) async {
      const store = MethodChannel('skystream/browser_update');
      final messenger = tester.binding.defaultBinaryMessenger;
      final asked = <String>[];
      messenger.setMockMethodCallHandler(store, (call) async {
        asked.add(call.method);
        return false;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(store, null));
      final tidal = StagedAddon(
        'Tidal',
        checkedAt: _today,
        fault: faultOf(CatalogFaultCode.needsPerson, host: 'tidal.test'),
      );
      final stage = StremioStage(addons: [tidal]);
      stage.hub.siteCheck(
        'tidal.test',
        HostCheckState.outdated,
        canUpdate: true,
      );
      await _pump(tester, stage);
      await _tap(tester, addonRow(tidal));
      expect(find.text('Update WebView'), findsOneWidget);
      await _tap(tester, hubStop(_in('browser')));
      expect(asked, ['open']);
    });

    testWidgets('that did not answer is asked again with Retry', (
      tester,
    ) async {
      final slow = StagedAddon(
        'Slow',
        checkedAt: _today,
        fault: faultOf(CatalogFaultCode.timeout, host: 'slow.test'),
      );
      final stage = StremioStage(addons: [slow]);
      await _pump(tester, stage);
      await _tap(tester, addonRow(slow));
      expect(find.text('Retry'), findsOneWidget);
      final passes = stage.hub.passes.length;
      await _tap(tester, hubStop(_in('check')));
      expect(stage.hub.passes, hasLength(passes + 1));
      expect(find.text('Checking…'), findsWidgets);
      stage.hub.pass.end();
      await settle(tester);
    });
  });

  testWidgets('one that can be set up anew opens its website too', (
    tester,
  ) async {
    const fjord = StagedAddon('Fjord', isConfigurable: true);
    final browser = BrowserProbe(tester);
    await _pump(tester, StremioStage(addons: [_nimbus, fjord]));
    await _tap(tester, addonRow(fjord));
    expect(find.text('Configure in browser'), findsOneWidget);
    await _tap(tester, hubStop(_in('configure')));
    expect(browser.opened.single.host, fjord.host);
    expect(browser.opened.single.path.contains(StagedAddon.key), isTrue);
  });

  group('one that needs setup', () {
    testWidgets('opens its website, with its whole address', (tester) async {
      final browser = BrowserProbe(tester);
      final stage = StremioStage(addons: [_umbra]);
      await _pump(tester, stage);
      await _tap(tester, addonRow(_umbra));
      await _tap(tester, hubStop(_in('setUp')));
      expect(browser.opened.single.host, _umbra.host);
      expect(browser.opened.single.path.contains(StagedAddon.key), isTrue);
    });

    for (final (name, answer) in [
      ('says no', () async => false),
      ('never answers', () => Completer<bool>().future),
    ]) {
      testWidgets('names the host alone where the system $name', (
        tester,
      ) async {
        final stage = StremioStage(addons: [_umbra]);
        BrowserProbe(tester).answer = answer;
        await _pump(tester, stage);
        await _tap(tester, addonRow(_umbra));
        await _tap(tester, hubStop(_in('setUp')));
        await tester.pump(const Duration(seconds: 11));
        await settle(tester);
        expect(find.text("Couldn't open this address"), findsOneWidget);
        expect(find.text('Copy'), findsNothing);
        for (final element in find.byType(RichText).evaluate()) {
          expect(
            (element.widget as RichText).text.toPlainText().contains(
              StagedAddon.key,
            ),
            isFalse,
            reason: 'a text of the panel',
          );
        }
        expect(stage.hub.log.join().contains(StagedAddon.key), isFalse);
      });
    }

    testWidgets('on a TV has a sentence with the host, and no address, no code '
        'and no button', (tester) async {
      final browser = BrowserProbe(tester);
      final stage = StremioStage(addons: [_umbra])..lists([_slate]);
      final remote = await HubRemote.open(
        tester,
        stage.hub,
        location: '/settings/stremio',
        more: stage.more,
      );
      await remote.place(_umbra.stop);
      await remote.press('O');
      expect(
        find.textContaining('Set it up on a phone or computer at umbra.test'),
        findsOneWidget,
      );
      expect(find.byType(NfQrCode), findsNothing);
      expect(hubStop(_in('setUp')), findsNothing);
      await remote.press('B');
      expect(remote.at, _umbra.stop);
      // "Set up" in Discover leads there too.
      await remote.place('$stremioTabs.discover');
      await remote.place('${_slate.entryStop}.control');
      await remote.press('O');
      expect(find.textContaining('at slate.test'), findsOneWidget);
      expect(find.byType(NfQrCode), findsNothing);
      expect(browser.opened.length, 0);
    });
  });

  group('Cinemeta', () {
    const cinemeta = StagedAddon.cinemeta(on: false);

    testWidgets('has a second switch, kept in the settings, which its row '
        'follows', (tester) async {
      final stage = StremioStage(addons: [_nimbus, cinemeta]);
      await _pump(tester, stage);
      await _tap(tester, addonRow(cinemeta));
      final prefs = stremioContainerOf(tester).read(preferencesProvider);
      expect(prefs.peek(PrefKeys.stremioCinemetaHelps), isTrue);
      expect(find.text('Help other add-ons'), findsOneWidget);
      expect(
        find.textContaining("Without it, some titles won't open."),
        findsOneWidget,
      );
      await _tap(tester, hubStop(_in('helps')));
      expect(prefs.peek(PrefKeys.stremioCinemetaHelps), isFalse);
      expect(
        stremioRowsOf(tester).addon(cinemeta.token)!.note,
        const StremioOff(),
      );
      await _tap(tester, hubStop(_in('close')));
      await _tap(tester, addonRow(_nimbus));
      expect(hubStop(_in('helps')), findsNothing);
    });
  });

  group('on a TV', () {
    testWidgets('it starts on what can be done, ends in About, and Back leads '
        'out one step at a time', (tester) async {
      final stage = StremioStage(addons: [_nimbus, _orbit]);
      final remote = await HubRemote.open(
        tester,
        stage.hub,
        location: '/settings/stremio',
        more: stage.more,
      );
      await remote.place(_nimbus.stop);
      expect(await remote.to('O'), _in('enabled'));
      for (final id in ['moveDown', 'check', 'remove', 'about']) {
        expect(await remote.to('D'), _in(id));
      }
      expect(await remote.to('D'), _in('about'));
      expect(await remote.to('O'), _in('about.text'));
      expect(find.textContaining('Films and series in English'), findsWidgets);
      expect(find.textContaining('nimbus.test'), findsWidgets);
      expect(await remote.to('B'), _in('about'));
      expect(await remote.to('B'), _nimbus.stop);
    });

    testWidgets('a move with OK keeps the focus where it is', (tester) async {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill]);
      final remote = await HubRemote.open(
        tester,
        stage.hub,
        location: '/settings/stremio',
        more: stage.more,
      );
      await remote.place(_nimbus.stop);
      await remote.press('O');
      await remote.place(_in('moveDown'));
      expect(await remote.to('O'), _in('moveDown'));
      expect(await remote.to('O'), _in('moveUp'));
      expect(stage.addons.last.name, 'Nimbus');
      expect(await remote.to('B'), _nimbus.stop);
    });
  });

  for (final (name, scale, locale) in [
    ('at 200 % text', 2.0, null),
    ('right to left', 1.0, const Locale('ar')),
    ('in Kannada at 200 % text', 2.0, const Locale('kn')),
  ]) {
    testWidgets('$name every button can be reached and is 48 dp high', (
      tester,
    ) async {
      final stage = StremioStage(addons: [_nimbus, _orbit, _quill]);
      await _pump(
        tester,
        stage,
        size: const Size(320, 640),
        textScale: scale,
        locale: locale,
      );
      final page = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      while (addonRow(_orbit).evaluate().isEmpty) {
        page.jumpTo(page.pixels + 200);
        await tester.pump();
      }
      await _tap(tester, addonRow(_orbit));
      for (final id in _stops(tester)) {
        final stop = hubStop(_in(id));
        await tester.ensureVisible(stop);
        await tester.pump();
        expect(
          tester.getSize(stop).height,
          greaterThanOrEqualTo(48),
          reason: id,
        );
        expect(stop.hitTestable(), findsOneWidget, reason: id);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
