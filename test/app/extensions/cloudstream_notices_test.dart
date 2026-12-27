// The CloudStream engine's notices in the app (plan 2F-8, Rulings 2F-54 and
// 2F-55): what the engines' plugins ask the system for, shown through the
// app's toasts on the root navigator. v2's showExtensionNotice was the oracle
// (lib/core/cloudstream/extension_notices.dart, whose cases were in
// test/core/cloudstream/extension_notices_test.dart): a toast as its plugin's,
// a copy put on the clipboard with a toast saying so, a link opened at once
// only from the plugin's own screen and offered otherwise. And while the
// player is on top, only a link from a plugin's own window over it. Over a full-screen page, a toast shows in
// that page instead (plan 2F-11, Ruling 2F-76; v2's `inPage`).
//
// The app's toast host stands above the navigator, as the app puts it. Every
// line logged, in any test, is checked after the test for a notice's text or
// address.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfButton, NfIcons, NfTheme, NfToastHost;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamNotice, CloudStreamNoticeKind;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press, pumpNf;
import 'package:skystream/app/extensions/cloudstream_notices.dart';
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/common/links/open_link.dart' show openLink;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/browser_probe.dart';

/// What no log line may carry: the words, texts and addresses of the notices.
const _private = ['Saved', 'abc', 'example.com', 'ftp-less'];

/// Every line logged, in order.
final _logs = <String>[];

const _toast = CloudStreamNotice(
  kind: CloudStreamNoticeKind.toast,
  plugin: 'Test',
  text: 'Saved',
  inScreen: false,
);

const _copy = CloudStreamNotice(
  kind: CloudStreamNoticeKind.copy,
  plugin: 'Test',
  text: 'abc',
  inScreen: false,
);

/// The notices of a plugin's own window.
const _toastInScreen = CloudStreamNotice(
  kind: CloudStreamNoticeKind.toast,
  plugin: 'Test',
  text: 'Saved',
  inScreen: true,
);

const _copyInScreen = CloudStreamNotice(
  kind: CloudStreamNoticeKind.copy,
  plugin: 'Test',
  text: 'abc',
  inScreen: true,
);

const _id = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Test');

CloudStreamNotice _link(
  String url, {
  bool inScreen = false,
  bool named = true,
}) => CloudStreamNotice(
  kind: CloudStreamNoticeKind.link,
  plugin: 'Test',
  id: named ? _id : null,
  text: url,
  inScreen: inScreen,
);

/// The app's side of one test: what was copied and opened, and the notices
/// over a toast host above the navigator.
final class _Rig {
  final copies = <String>[];
  final opened = <Uri>[];
  final offered = <(ExtensionId, Uri)>[];
  final playerOnTop = ValueNotifier<bool>(false);

  /// Whether a copy fails, and an open.
  bool copyFails = false;
  bool openFails = false;

  /// Whether the root navigator is there to show on.
  bool screen = true;

  late final CloudStreamNotices notices;
  late final BuildContext navigator;
}

/// Mounts an app laid out like [preset], a phone's unless said, in [locale]
/// with the toast host above its navigator, as the app does, and the notices
/// over it, with [inPage] as their hook into a full-screen page when given.
/// [opens] opens their links: the rig, unless given.
Future<_Rig> _mount(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale locale = const Locale('en'),
  TextDirection textDirection = TextDirection.ltr,
  Future<bool> Function(String text)? inPage,
  Future<void> Function(BuildContext context, Uri url)? opens,
}) async {
  final rig = _Rig();
  addTearDown(rig.playerOnTop.dispose);
  await pumpNf(
    tester,
    const SizedBox.expand(),
    preset: preset,
    textDirection: textDirection,
    theme: NfTheme.build(device: preset.device),
    locale: locale,
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    around: (navigator) =>
        NfToastHost(suppressed: rig.playerOnTop, child: navigator),
  );
  rig.navigator = tester.state<NavigatorState>(find.byType(Navigator)).context;
  rig.notices = CloudStreamNotices(
    context: () => rig.screen ? rig.navigator : null,
    playerOnTop: rig.playerOnTop,
    copy: (text) async {
      if (rig.copyFails) throw StateError('no clipboard for abc');
      rig.copies.add(text);
    },
    open:
        opens ??
        (context, url) async {
          if (rig.openFails) throw StateError('no browser for $url');
          expect(context, same(rig.navigator));
          rig.opened.add(url);
        },
    inPage: inPage,
    offered: (id, url) => rig.offered.add((id, url)),
    log: (line, {bool warning = false}) => _logs.add(line),
  );
  return rig;
}

/// A toast of the notices: its title, the plugin's name, which nothing else
/// on the screen shows.
final _aToast = find.text('Test');

/// Lets a toast come in.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  tearDown(() {
    for (final line in _logs) {
      for (final private in _private) {
        expect(line, isNot(contains(private)), reason: line);
      }
    }
    _logs.clear();
  });

  testWidgets("a toast shows its words under its plugin's name, with the "
      "extensions' glyph", (tester) async {
    final rig = await _mount(tester);
    await rig.notices.show(_toast);
    await _settle(tester);
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.byIcon(NfIcons.puzzle), findsOneWidget);
    expect([rig.copies, rig.opened], [isEmpty, isEmpty]);
  });

  testWidgets('from right to left a name and the words of a plugin keep the '
      'sign at their end there', (tester) async {
    final rig = await _mount(
      tester,
      locale: const Locale('ar'),
      textDirection: TextDirection.rtl,
    );
    await rig.notices.show(
      const CloudStreamNotice(
        kind: CloudStreamNoticeKind.toast,
        plugin: 'Test+',
        text: 'Saved.',
        inScreen: false,
      ),
    );
    await _settle(tester);
    expect(find.text('\u2068Test+\u2069'), findsOneWidget);
    expect(find.text('\u2068Saved.\u2069'), findsOneWidget);
  });

  testWidgets("a copy goes on the clipboard, and a toast says so under its "
      "plugin's name", (tester) async {
    final rig = await _mount(tester);
    await rig.notices.show(_copy);
    await _settle(tester);
    expect(rig.copies, ['abc']);
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('Copied'), findsOneWidget);
    expect(find.text('abc'), findsNothing);
  });

  testWidgets("a link opens at once from its plugin's own screen, where the "
      'person is, with no toast', (tester) async {
    final rig = await _mount(tester);
    await rig.notices.show(_link('https://example.com', inScreen: true));
    await _settle(tester);
    expect(rig.opened, [Uri.parse('https://example.com')]);
    expect(_aToast, findsNothing);
  });

  testWidgets("a link from a plugin whose screen isn't open opens nothing by "
      'itself: a toast offers it, with the address and Open link, which opens '
      'it', (tester) async {
    final rig = await _mount(tester);
    await rig.notices.show(_link('https://example.com/b'));
    await _settle(tester);
    expect(rig.opened, isEmpty);
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('https://example.com/b'), findsOneWidget);
    await tester.tap(find.widgetWithText(NfButton, 'Open link'));
    await _settle(tester);
    expect(rig.opened, [Uri.parse('https://example.com/b')]);
  });

  testWidgets("on a TV, a link from a plugin whose screen isn't open shows its "
      "address with no Open link, since the kit drops a toast's action there; "
      'nothing opens', (tester) async {
    final rig = await _mount(tester, preset: FormFactorPreset.tv);
    await rig.notices.show(_link('https://example.com/tv'));
    await _settle(tester);
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('https://example.com/tv'), findsOneWidget);
    expect(find.text('Open link'), findsNothing);
    expect(rig.opened, isEmpty);
  });

  testWidgets('each link that is offered is told with its plugin, on a TV too; '
      'none that opens at once, that is dropped, or of a plugin nobody knows', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      final rig = await _mount(tester, preset: preset);
      await rig.notices.show(_link('https://example.com/b'));
      await rig.notices.show(_link('https://example.com/c', inScreen: true));
      await rig.notices.show(_link('https://example.com/d', named: false));
      await rig.notices.show(_link('example.com/e'));
      rig.playerOnTop.value = true;
      await rig.notices.show(_link('https://example.com/f'));
      await _settle(tester);
      expect(rig.offered, [(_id, Uri.parse('https://example.com/b'))]);
    }
  });

  testWidgets('a link whose address has no scheme is dropped, with a line of '
      'its kind and plugin alone', (tester) async {
    final rig = await _mount(tester);
    await rig.notices.show(_link('ftp-less.example.com/x'));
    await rig.notices.show(_link('https://example.com/c', inScreen: true));
    await _settle(tester);
    expect(rig.opened, [Uri.parse('https://example.com/c')]);
    expect(_aToast, findsNothing);
    expect(_logs, [
      'CloudStream: a link of Test was dropped: it has no scheme',
    ]);
  });

  testWidgets('while the player is on top every notice is dropped but a link '
      "from a plugin's own window: nothing is copied, opened or shown, then or "
      'after, and each leaves one line of its kind and plugin', (tester) async {
    final rig = await _mount(tester);
    rig.playerOnTop.value = true;
    for (final notice in [
      _toast,
      _toastInScreen,
      _copy,
      _copyInScreen,
      _link('https://example.com/b'),
    ]) {
      await rig.notices.show(notice);
    }
    await _settle(tester);
    rig.playerOnTop.value = false;
    await _settle(tester);
    expect([rig.copies, rig.opened], [isEmpty, isEmpty]);
    expect(_aToast, findsNothing);
    expect(_logs, [
      'CloudStream: a toast of Test was dropped: the player is on top',
      'CloudStream: a toast of Test was dropped: the player is on top',
      'CloudStream: a copy of Test was dropped: the player is on top',
      'CloudStream: a copy of Test was dropped: the player is on top',
      'CloudStream: a link of Test was dropped: the player is on top',
    ]);
  });

  testWidgets(
    "a link from a plugin's own window over the player opens, with no "
    'toast, then or after',
    (tester) async {
      final rig = await _mount(tester);
      rig.playerOnTop.value = true;
      await rig.notices.show(_link('https://example.com', inScreen: true));
      await _settle(tester);
      rig.playerOnTop.value = false;
      await _settle(tester);
      expect(rig.opened, [Uri.parse('https://example.com')]);
      expect(_aToast, findsNothing);
      expect(_logs, isEmpty);
    },
  );

  testWidgets('with no screen to show on, the clipboard still takes its text, '
      'and what cannot show or open is a line of its kind and plugin; nothing '
      'throws', (tester) async {
    final rig = await _mount(tester)
      ..screen = false;
    await rig.notices.show(_toast);
    await rig.notices.show(_copy);
    await rig.notices.show(_link('https://example.com', inScreen: true));
    await rig.notices.show(_link('https://example.com/b'));
    await _settle(tester);
    expect(rig.copies, ['abc']);
    expect(rig.opened, isEmpty);
    expect(_aToast, findsNothing);
    expect(_logs, [
      'CloudStream: a toast of Test was not shown: no screen to show it on',
      'CloudStream: a copy of Test was not shown: no screen to show it on',
      'CloudStream: a link of Test was not opened: no screen to open it from',
      'CloudStream: a link of Test was not shown: no screen to show it on',
    ]);
  });

  testWidgets(
    "on a TV, a link from a plugin's own screen shows its address, to "
    'be opened elsewhere, over the player too',
    (tester) async {
      final browser = BrowserProbe(tester);
      final rig = await _mount(
        tester,
        preset: FormFactorPreset.tv,
        opens: openLink,
      );
      for (final player in [false, true]) {
        rig.playerOnTop.value = player;
        final shown = rig.notices.show(
          _link('https://example.com/tv', inScreen: true),
        );
        await tester.pumpAndSettle();
        expect(find.text('example.com/tv'), findsOneWidget);
        expect(find.widgetWithText(NfButton, 'Close'), findsOneWidget);
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(find.text('example.com/tv'), findsNothing);
        await shown;
      }
      expect(browser.opened, isEmpty, reason: 'a TV has none');
      expect(_aToast, findsNothing);
    },
  );

  testWidgets('one that a person opens from its toast, and nothing here can, '
      'shows its address', (tester) async {
    final browser = BrowserProbe(tester)..answer = () async => false;
    final rig = await _mount(tester, opens: openLink);
    await rig.notices.show(_link('https://example.com/b'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(NfButton, 'Open link'));
    await tester.pumpAndSettle();
    expect(browser.opened, [Uri.parse('https://example.com/b')]);
    expect(find.text('example.com/b'), findsOneWidget);
  });

  testWidgets('a copy or an open that fails is logged by its error type alone, '
      'and nothing throws', (tester) async {
    final rig = await _mount(tester);
    rig
      ..copyFails = true
      ..openFails = true;
    await rig.notices.show(_copy);
    await _settle(tester);
    expect(_aToast, findsNothing);
    await rig.notices.show(_link('https://example.com', inScreen: true));
    await _settle(tester);
    expect(_logs, [
      'CloudStream: a copy of Test failed (StateError)',
      'CloudStream: a link of Test was not opened (StateError)',
    ]);
  });

  group('a toast over a full-screen page (Ruling 2F-76)', () {
    testWidgets('shows in that page, and the app shows none of its own', (
      tester,
    ) async {
      final asked = <String>[];
      final rig = await _mount(
        tester,
        inPage: (text) async {
          asked.add(text);
          return true;
        },
      );
      await rig.notices.show(_toast);
      await _settle(tester);
      expect(asked, ['Saved']);
      expect(_aToast, findsNothing);
      expect(_logs, isEmpty);
    });

    testWidgets("with no full-screen page up, the app's own toast shows; a "
        'copy and a link never go to a page', (tester) async {
      final asked = <String>[];
      final rig = await _mount(
        tester,
        inPage: (text) async {
          asked.add(text);
          return false;
        },
      );
      await rig.notices.show(_toast);
      await _settle(tester);
      expect(asked, ['Saved']);
      expect(find.text('Saved'), findsOneWidget);
      await rig.notices.show(_copy);
      await rig.notices.show(_link('https://example.com/c'));
      await _settle(tester);
      expect(asked, ['Saved'], reason: 'only a toast is asked of a page');
      expect(rig.copies, ['abc']);
    });

    testWidgets('the player on top comes first: the page is not asked, and '
        'the toast is dropped', (tester) async {
      final asked = <String>[];
      final rig = await _mount(
        tester,
        inPage: (text) async {
          asked.add(text);
          return true;
        },
      );
      rig.playerOnTop.value = true;
      await rig.notices.show(_toast);
      await _settle(tester);
      expect(asked, isEmpty);
      expect(_logs, [
        'CloudStream: a toast of Test was dropped: the player is on top',
      ]);
    });

    testWidgets("a page that fails to take it leaves a line of the error's "
        "type alone, and the app's toast shows instead", (tester) async {
      final rig = await _mount(
        tester,
        inPage: (text) async => throw StateError('no page for $text'),
      );
      await rig.notices.show(_toast);
      await _settle(tester);
      expect(_aToast, findsOneWidget);
      expect(_logs, [
        'CloudStream: a toast of Test was not shown in its page (StateError)',
      ]);
    });
  });

  testWidgets('in Arabic the offer reads right to left, and a screen reader '
      'finds its name, its address and its action, which opens the link', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final rig = await _mount(
      tester,
      locale: const Locale('ar'),
      textDirection: TextDirection.rtl,
    );
    await rig.notices.show(_link('https://example.com/rtl'));
    await _settle(tester);
    expect(
      Directionality.of(tester.element(find.text('\u2068Test\u2069'))),
      TextDirection.rtl,
    );
    expect(find.bySemanticsLabel(RegExp('Test')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'https://example\.com/rtl')),
      findsOneWidget,
    );
    final open = lookupAppLocalizations(const Locale('ar')).extensionOpenLink;
    expect(find.bySemanticsLabel(open), findsOneWidget);
    await tester.tap(find.widgetWithText(NfButton, open));
    await _settle(tester);
    expect(rig.opened, [Uri.parse('https://example.com/rtl')]);
    semantics.dispose();
  });
}
