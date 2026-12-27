// The form that adds a repository (plan 6C, §4; 6C-10): each reason with its way
// on, leaving at each moment, the keys, the clipboard, the way to another page
// and back, and that an address stands in the field alone. What an address comes
// to is the catalog's tests', against their stand-in server; where the hub goes
// on is hub_page_test's.
//
// Every address is made up (`*.test`), and holds a made-up key (`k3y`).
import 'dart:async';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsData, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SettingsPage;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, expectFocus;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/features/extensions/application/address_in_hand.dart';
import 'package:skystream/features/extensions/domain/add_outcome.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show githubFileServer;
import 'package:skystream/features/extensions/presentation/add_repository_form.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart'
    show faultTextOf;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart';
import '../../../support/fake_sign_in_probe.dart';
import '../../../support/settings_frame.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';

final _l10n = AppLocalizationsEn();

const _address = 'https://files.test/k3y-of-mine/repo.json';
const _done = AddDone(token: 'orbit', name: 'Orbit', lists: 3);

/// Adds nothing: the test answers each try.
final class _Desk {
  final List<_Try> tries = [];

  /// What the form was closed with, once it is; null in it for a cancel.
  ({AddOutcome? outcome})? closed;

  _Try get last => tries.last;

  Future<AddOutcome> add(
    String address, {
    required CallScope scope,
    void Function(int read, int of)? onRead,
  }) {
    final next = _Try(address, scope, onRead!);
    tries.add(next);
    return next.answer.future;
  }
}

final class _Try {
  _Try(this.address, this.scope, this.read);

  final String address;
  final CallScope scope;
  final void Function(int read, int of) read;
  final Completer<AddOutcome> answer = Completer();
}

/// A page with one button, which opens the form.
class _Page extends StatelessWidget {
  const _Page(this.desk);

  final _Desk desk;

  @override
  Widget build(BuildContext context) => FocusGroup(
    id: 'page',
    kind: FocusGroupKind.list,
    child: Center(
      child: NfButton(
        label: 'Open',
        stopId: 'page.open',
        onPressed: () async {
          final outcome = await showAddRepositoryForm(
            context,
            system: ExtensionSystem.skystream,
            words: addsByAddressOrCode,
            add: desk.add,
          );
          desk.closed = (outcome: outcome);
        },
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  // Not `pumpAndSettle`: a spinner never settles.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
}

/// The form over its page, with [address] typed.
Future<(_Desk, HubStage, HubNavigator)> _open(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
  Map<String, Object> prefs = const {},
  String address = _address,
  bool byKeys = false,
  FakeSignInProbe? wifi,
}) async {
  final desk = _Desk();
  final stage = HubStage(shelf: shelfOf());
  final navigator = await pumpHub(
    tester,
    stage,
    preset: preset,
    size: size,
    textScale: textScale,
    locale: locale,
    prefs: prefs,
    page: _Page(desk),
    more: [if (wifi != null) signInProbeProvider.overrideWithValue(wifi)],
  );
  if (byKeys) {
    await _key(tester, LogicalKeyboardKey.tab);
    await tester.pump();
  }
  if (byKeys) {
    await _key(tester, LogicalKeyboardKey.enter);
  } else {
    await tester.tap(hubStop('page.open'));
  }
  await _settle(tester);
  if (address.isNotEmpty) {
    _field(tester).controller.text = address;
    await tester.pump();
  }
  return (desk, stage, navigator);
}

EditableText _field(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText));

NfButton _button(WidgetTester tester, String stop) => tester.widget<NfButton>(
  find.ancestor(of: hubStop(stop), matching: find.byType(NfButton)),
);

String _label(WidgetTester tester, String stop) => _button(tester, stop).label;

/// What stands under the field; null for nothing.
String? _said(WidgetTester tester) {
  final note = find.byType(NfInfoNote);
  return note.evaluate().isEmpty ? null : tester.widget<NfInfoNote>(note).text;
}

Future<void> _tap(WidgetTester tester, String stop) async {
  await tester.ensureVisible(hubStop(stop));
  await tester.pump();
  await tester.tap(hubStop(stop));
  await _settle(tester);
}

Future<void> _fail(WidgetTester tester, _Desk desk, CatalogFault fault) async {
  await _tap(tester, 'form.add');
  desk.last.answer.complete(AddRefused(fault));
  await _settle(tester);
}

CatalogFault _otherSystem(ExtensionSystem system) => CatalogFault(
  kind: CatalogErrorKind.notARepository,
  code: CatalogFaultCode.otherSystem,
  otherSystem: system,
);

/// Answers the clipboard with [text], and counts how often it is asked.
List<String> _clipboard(WidgetTester tester, String? text) {
  final asked = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (!call.method.startsWith('Clipboard.')) return null;
    asked.add(call.method);
    return switch (call.method) {
      'Clipboard.getData' => text == null ? null : {'text': text},
      'Clipboard.hasStrings' => {'value': text != null},
      _ => null,
    };
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return asked;
}

void main() {
  setUpAll(loadAppTestFonts);

  group('a reason', () {
    // Each code that an add can end with, and the way on from it.
    final ways = <CatalogFault, String?>{
      for (final code in [
        CatalogFaultCode.empty,
        CatalogFaultCode.badAddress,
        CatalogFaultCode.unknownCode,
        CatalogFaultCode.codeServiceBusy,
        CatalogFaultCode.webPage,
        CatalogFaultCode.notARepository,
        CatalogFaultCode.emptyList,
        CatalogFaultCode.tooMany,
        CatalogFaultCode.notFound,
        CatalogFaultCode.refused,
        CatalogFaultCode.tooLarge,
        CatalogFaultCode.noRoom,
        CatalogFaultCode.incompatible,
      ])
        faultOf(code, host: 'files.test', number: 3000000): null,
      for (final code in [
        CatalogFaultCode.broken,
        CatalogFaultCode.noHost,
        CatalogFaultCode.noConnection,
        CatalogFaultCode.timeout,
        CatalogFaultCode.insecure,
        CatalogFaultCode.rateLimited,
        CatalogFaultCode.serverError,
        CatalogFaultCode.noSpace,
        CatalogFaultCode.unexpected,
      ])
        faultOf(code, host: 'files.test', number: 503): 'Retry',
      faultOf(CatalogFaultCode.needsPerson, host: 'files.test'): 'Verify',
      // A key stood in the host: that site can't be opened, only asked again.
      faultOf(CatalogFaultCode.needsPerson, host: '….files.test'): 'Retry',
      for (final code in [
        CatalogFaultCode.noHost,
        CatalogFaultCode.noConnection,
        CatalogFaultCode.timeout,
        CatalogFaultCode.insecure,
      ])
        faultOf(code, host: githubFileServer): 'Network',
      _otherSystem(ExtensionSystem.cloudstream):
          'Open ${_l10n.cloudStreamExtensions}',
      _otherSystem(ExtensionSystem.nuvio): 'Open ${_l10n.nuvioPlugins}',
      _otherSystem(ExtensionSystem.stremio): 'Open ${_l10n.stremioAddons}',
    };

    testWidgets('stands under the field with its way on, for each that an add '
        'can end with, and the text stays', (tester) async {
      final (desk, _, _) = await _open(tester);
      for (final MapEntry(key: fault, value: way) in ways.entries) {
        await _fail(tester, desk, fault);
        final why = '$fault';
        expect(
          _said(tester),
          faultTextOf(
            lookupAppLocalizations(const Locale('en')),
            fault,
            system: ExtensionSystem.skystream,
            offerGithubProxy: true,
          ),
          reason: why,
        );
        expect(_said(tester), isNot(contains('k3y')), reason: why);
        final note = tester.getRect(find.byType(NfInfoNote));
        final field = tester.getRect(find.byType(NfTextField));
        expect(note.top, greaterThanOrEqualTo(field.bottom), reason: why);
        expect(_field(tester).controller.text, _address, reason: why);
        if (way == null || way == 'Retry') {
          expect(hubStop('form.way'), findsNothing, reason: why);
          expect(_label(tester, 'form.add'), way ?? 'Add', reason: why);
        } else {
          expect(_label(tester, 'form.way'), way, reason: why);
        }
        expect(tester.takeException(), isNull, reason: why);
      }
      expect({for (final one in desk.tries) one.address}, {_address});
    });

    testWidgets(
      'names the GitHub proxy while it is off, and not once it is on',
      (tester) async {
        for (final isOn in [false, true]) {
          await tester.pumpWidget(const SizedBox());
          final (desk, _, _) = await _open(
            tester,
            prefs: {PrefKeys.githubProxyEnabled.name: isOn},
          );
          await _fail(
            tester,
            desk,
            faultOf(CatalogFaultCode.timeout, host: githubFileServer),
          );
          expect(_said(tester)!.contains('GitHub proxy'), !isOn);
          expect(hubStop('form.way'), isOn ? findsNothing : findsOneWidget);
        }
      },
    );

    testWidgets('goes with the first change of the text, and Retry adds the '
        'text as it stands', (tester) async {
      final (desk, _, _) = await _open(tester);
      await _fail(tester, desk, faultOf(CatalogFaultCode.timeout));
      await _tap(tester, 'form.add');
      expect(desk.tries, hasLength(2));
      desk.last.answer.complete(
        AddRefused(faultOf(CatalogFaultCode.timeout, host: 'files.test')),
      );
      await _settle(tester);
      expect(_said(tester), isNotNull);
      await tester.enterText(find.byType(EditableText), '$_address?v=2');
      await tester.pump();
      expect(_said(tester), isNull);
      expect(_label(tester, 'form.add'), 'Add');
      await _tap(tester, 'form.add');
      expect(desk.last.address, '$_address?v=2');
    });

    for (final byKeys in [false, true]) {
      testWidgets('is the Wi-Fi that wants a sign-in, where it may be: the way '
          'opens it, and the form adds again by itself after it · '
          '${byKeys ? 'keys' : 'a finger'}', (tester) async {
        final wifi = FakeSignInProbe(wanted: true);
        final (desk, _, _) = await _open(tester, wifi: wifi, byKeys: byKeys);
        await _fail(tester, desk, faultOf(CatalogFaultCode.notFound));
        expect(wifi.asks, 0);
        expect(_said(tester), isNot(_l10n.wifiSignInTitle));

        await _fail(tester, desk, faultOf(CatalogFaultCode.webPage));
        expect(_said(tester), _l10n.wifiSignInTitle);
        expect(_label(tester, 'form.way'), _l10n.wifiSignInOpen);
        await _tap(tester, 'form.way');
        expect(wifi.opened, 1);
        expect(desk.tries, hasLength(2));

        comeBackSignedIn(tester, wifi);
        await _settle(tester);
        expect(desk.tries, hasLength(3));
        expect(desk.last.address, _address);
        expect(hubStop('form.way'), findsNothing);
        desk.last.answer.complete(_done);
        await _settle(tester);
        expect(desk.closed!.outcome, _done);
      });
    }

    testWidgets('is a live region of its own, and no hint of the field says it '
        'again', (tester) async {
      final semantics = tester.ensureSemantics();
      final (desk, _, _) = await _open(tester);
      await _fail(tester, desk, faultOf(CatalogFaultCode.notFound));
      final said = _said(tester)!;
      final saying = _nodes(tester)
          .where((node) => '${node.label} ${node.hint}'.contains(said))
          .toList();
      expect(saying, hasLength(1));
      expect(saying.single.flagsCollection.isLiveRegion, isTrue);
      semantics.dispose();
    });

    // R5's sentence is the longest there is, and its offer stands at the end.
    for (final locale in ['en', 'hi', 'kn']) {
      for (final (where, preset, size, keyboard) in [
        (
          'a phone',
          FormFactorPreset.phonePortrait,
          const Size(360, 640),
          300.0,
        ),
        ('a TV', FormFactorPreset.tv, null, 0.0),
      ]) {
        testWidgets('is there whole at 200 % text over the keyboard of $where, '
            'its offer and its button too · $locale', (tester) async {
          final (desk, _, _) = await _open(
            tester,
            preset: preset,
            size: size,
            textScale: 2,
            locale: Locale(locale),
          );
          final height =
              tester.view.physicalSize.height / tester.view.devicePixelRatio;
          tester.view.viewInsets = FakeViewPadding(
            bottom: keyboard * tester.view.devicePixelRatio,
          );
          addTearDown(tester.view.resetViewInsets);
          await _settle(tester);
          await _fail(
            tester,
            desk,
            faultOf(CatalogFaultCode.noConnection, host: githubFileServer),
          );
          expect(tester.takeException(), isNull);
          final l10n = AppLocalizations.of(
            tester.element(find.byType(NfInfoNote)),
          )!;
          final text = l10n.extFaultGithubProxy(
            l10n.extFaultNoConnection('yes', githubFileServer),
          );
          expect(_said(tester), text);
          final words = find.descendant(
            of: find.byType(NfInfoNote),
            matching: find.text(text),
          );
          // Its beginning is in sight, and nothing of it is cut.
          expect(
            tester.getRect(words).top,
            inInclusiveRange(0, height - keyboard - 24),
          );
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: words, matching: find.byType(RichText)),
          );
          expect(paragraph.maxLines, isNull);
          expect(paragraph.didExceedMaxLines, isFalse);
          final end = paragraph
              .getBoxesForSelection(
                TextSelection(
                  baseOffset: text.length - 1,
                  extentOffset: text.length,
                ),
              )
              .last;
          // Its last letter comes over the keyboard, and so does the button.
          final position = Scrollable.of(tester.element(words)).position;
          final last = paragraph.localToGlobal(Offset(end.left, end.bottom)).dy;
          final foot = height - keyboard;
          if (last > foot) {
            position.jumpTo(
              (position.pixels + last - foot).clamp(
                position.minScrollExtent,
                position.maxScrollExtent,
              ),
            );
            await tester.pump();
          }
          expect(
            paragraph.localToGlobal(Offset(end.left, end.bottom)).dy,
            lessThanOrEqualTo(foot + 0.5),
          );
          await tester.ensureVisible(hubStop('form.way'));
          await tester.pump();
          expect(hubStop('form.way').hitTestable(), findsOneWidget);
          expect(
            tester.getRect(hubStop('form.way')).bottom,
            lessThanOrEqualTo(foot + 0.5),
          );
          await takePicture(tester, 'add-reason-$locale-${preset.name}');
          await tester.ensureVisible(hubStop('form.add'));
          await tester.pump();
          expect(hubStop('form.add').hitTestable(), findsOneWidget);
          expect(
            tester.getRect(hubStop('form.add')).bottom,
            lessThanOrEqualTo(foot + 0.5),
          );
        });
      }
    }
  });

  group('left', () {
    final waysOut = <String, Future<void> Function(WidgetTester tester)>{
      'by Cancel': (tester) => tester.tap(hubStop('form.cancel')),
      'by Back': (tester) => tester.binding.handlePopRoute(),
      'by Esc': (tester) => _key(tester, LogicalKeyboardKey.escape),
      'by a tap beside it': (tester) => tester.tapAt(const Offset(10, 10)),
    };
    for (final MapEntry(key: how, value: leave) in waysOut.entries) {
      testWidgets(
        '$how while it works, it stops the add at once, asks nothing, '
        'and what comes after says nothing',
        (tester) async {
          for (final late in <AddOutcome>[
            _done,
            AddRefused(faultOf(CatalogFaultCode.timeout, host: 'files.test')),
            const AddDropped(),
          ]) {
            await tester.pumpWidget(const SizedBox());
            final (desk, _, _) = await _open(
              tester,
              preset: FormFactorPreset.tabletPortrait,
            );
            await _tap(tester, 'form.add');
            desk.last.read(1, 5);
            await tester.pump();
            await leave(tester);
            await tester.pump();
            expect(desk.last.scope.isCancelled, isTrue);
            // While the form still fades out, and after it.
            desk.last.read(2, 5);
            desk.last.answer.complete(late);
            await _settle(tester);
            expect(desk.closed, (outcome: null));
            expect(find.byType(NfForm), findsNothing);
            expect(find.byType(NfToast), findsNothing);
            expect(tester.takeException(), isNull);
            expect(desk.tries, hasLength(1));
          }
        },
      );
    }

    testWidgets('while a site is being passed, it adds nothing after that', (
      tester,
    ) async {
      final (desk, stage, _) = await _open(tester);
      final passed = Completer<bool>();
      stage.checks.verifyAnswer = (_) => passed.future;
      await _fail(
        tester,
        desk,
        faultOf(CatalogFaultCode.needsPerson, host: 'files.test'),
      );
      await _tap(tester, 'form.way');
      final isWanted = stage.checks.verifyWanted['files.test']!;
      expect(isWanted(), isTrue, reason: 'the person waits for it');
      await tester.tap(hubStop('form.cancel'));
      await tester.pump();
      expect(isWanted(), isFalse, reason: 'so no check opens after Cancel');
      passed.complete(true);
      await _settle(tester);
      expect(desk.tries, hasLength(1));
      expect(desk.closed, (outcome: null));
    });
  });

  group('while it adds', () {
    testWidgets('the field is locked, the button says how far it is, and a '
        'second press adds nothing', (tester) async {
      final (desk, _, _) = await _open(tester);
      await _tap(tester, 'form.add');
      expect(_label(tester, 'form.add'), 'Adding…');
      expect(find.text('Adding…'), findsOneWidget);
      expect(
        tester.widget<NfTextField>(find.byType(NfTextField)).enabled,
        isFalse,
      );
      expect(_button(tester, 'form.paste').onPressed, isNull);
      desk.last.read(3, 5);
      await tester.pump();
      expect(find.text('3 of 5 repositories…'), findsOneWidget);
      await tester.tap(hubStop('form.add'));
      await tester.pump();
      expect(desk.tries, hasLength(1));
      desk.last.answer.complete(_done);
      await _settle(tester);
      expect(desk.closed, (outcome: _done));
      expect(find.byType(NfForm), findsNothing);
    });

    testWidgets('one that comes to nothing leaves the form as it was', (
      tester,
    ) async {
      final (desk, _, _) = await _open(tester);
      await _tap(tester, 'form.add');
      desk.last.answer.complete(const AddDropped());
      await _settle(tester);
      expect(desk.closed, isNull);
      expect(_said(tester), isNull);
      expect(_label(tester, 'form.add'), 'Add');
      expect(_field(tester).controller.text, _address);
    });
  });

  group('the way on', () {
    testWidgets('Verify opens the site, and adds again once it is passed', (
      tester,
    ) async {
      final (desk, stage, _) = await _open(tester);
      final fault = faultOf(CatalogFaultCode.needsPerson, host: 'files.test');
      await _fail(tester, desk, fault);
      // Not passed: the reason stands, and nothing is asked for again.
      await _tap(tester, 'form.way');
      expect(stage.checks.verifyCalls, ['files.test']);
      expect(desk.tries, hasLength(1));
      expect(_label(tester, 'form.way'), 'Verify');

      stage.checks.verifyAnswer = (_) async => true;
      await _tap(tester, 'form.way');
      expect(desk.tries, hasLength(2));
      expect(desk.last.address, _address);
      desk.last.answer.complete(_done);
      await _settle(tester);
      expect(desk.closed, (outcome: _done));
    });

    testWidgets('a check that this browser is too old for has the way to a '
        'newer one, and goes when that is there', (tester) async {
      const store = MethodChannel('skystream/browser_update');
      final asked = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(store, (call) async {
          asked.add(call.method);
          return false;
        });
      addTearDown(() => messenger.setMockMethodCallHandler(store, null));
      final (desk, stage, _) = await _open(tester);
      stage.siteCheck('files.test', HostCheckState.outdated, canUpdate: true);
      await _fail(
        tester,
        desk,
        faultOf(CatalogFaultCode.needsPerson, host: 'files.test'),
      );
      expect(
        _said(tester),
        "Update Android System WebView to clear this site's check",
      );
      expect(_label(tester, 'form.way'), 'Update WebView');
      await _tap(tester, 'form.way');
      expect(asked, ['open']);
      expect(stage.checks.verifyCalls, isEmpty);
      expect(desk.tries, hasLength(1));

      stage.siteCheck('files.test', HostCheckState.cleared);
      await _settle(tester);
      expect(hubStop('form.way'), findsNothing);
      expect(_label(tester, 'form.add'), 'Retry');
    });

    testWidgets(
      'a check that nobody can pass says why, and leaves Retry alone',
      (tester) async {
        final (desk, stage, _) = await _open(tester);
        stage.siteCheck('files.test', HostCheckState.outdated);
        await _fail(
          tester,
          desk,
          faultOf(CatalogFaultCode.needsPerson, host: 'files.test'),
        );
        expect(
          _said(tester),
          "This device's browser is too old for this site's check",
        );
        expect(hubStop('form.way'), findsNothing);
        expect(_label(tester, 'form.add'), 'Retry');
      },
    );

    testWidgets('the button that goes with its check leaves the keys on Retry, '
        'and not on Cancel', (tester) async {
      final fault = faultOf(CatalogFaultCode.needsPerson, host: 'files.test');
      for (final byPress in [false, true]) {
        final (desk, stage, _) = await _open(
          tester,
          preset: FormFactorPreset.tv,
          byKeys: true,
        );
        stage.siteCheck('files.test', HostCheckState.needsPerson);
        await _key(tester, LogicalKeyboardKey.arrowDown);
        await _key(tester, LogicalKeyboardKey.select);
        await _settle(tester);
        desk.last.answer.complete(AddRefused(fault));
        await _settle(tester);
        expectFocus('form.way');
        if (byPress) {
          stage.checks.verifyAnswer = (_) async {
            stage.siteCheck('files.test', HostCheckState.blocked);
            return false;
          };
          await _key(tester, LogicalKeyboardKey.select);
        } else {
          stage.siteCheck('files.test', HostCheckState.cleared);
        }
        await _settle(tester);
        expect(hubStop('form.way'), findsNothing);
        expectFocus('form.add');
        expect(desk.closed, isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    for (final (what, fault, page, taker) in [
      (
        'Network',
        faultOf(CatalogFaultCode.noHost, host: githubFileServer),
        SettingsPage.network,
        ExtensionSystem.skystream,
      ),
      (
        'another system\'s button',
        _otherSystem(ExtensionSystem.nuvio),
        SettingsPage.nuvio,
        ExtensionSystem.nuvio,
      ),
    ]) {
      testWidgets('$what closes the form for its page, and the text waits for '
          '${taker.name}\'s', (tester) async {
        final (desk, _, navigator) = await _open(tester);
        await _fail(tester, desk, fault);
        await _tap(tester, 'form.way');
        expect(navigator.opened, [page]);
        expect(find.byType(NfForm), findsNothing);
        expect(desk.closed, (outcome: null));
        final hand = ProviderScope.containerOf(
          tester.element(find.byType(_Page)),
        ).read(addressInHandProvider);
        expect('$hand', isNot(contains('k3y')));
        for (final system in ExtensionSystem.values) {
          expect(hand.take(system), system == taker ? _address : isNull);
        }
        // Taken once.
        expect(hand.take(taker), isNull);
      });
    }

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      testWidgets('the other system\'s page opens its own form with the text · '
          '${preset.name}', (tester) async {
        final stage = HubStage(system: ExtensionSystem.cloudstream);
        await pumpHub(
          tester,
          stage,
          preset: preset,
          page: Builder(
            builder: (context) {
              // Before the page is there, as it is left in the app.
              ProviderScope.containerOf(context, listen: false)
                  .read(addressInHandProvider)
                  .leave(ExtensionSystem.cloudstream, _address);
              return settingsPageAt('cloudstream');
            },
          ),
        );
        await _settle(tester);
        expect(hubStop('form.address'), findsOneWidget);
        // Not the search field of the page behind it.
        final field = tester.widget<EditableText>(
          find.descendant(
            of: hubStop('form.address'),
            matching: find.byType(EditableText),
          ),
        );
        expect(field.controller.text, _address);
        if (preset.isTv) expectFocus('form.address');
      });
    }
  });

  group('the clipboard', () {
    testWidgets('is read when Paste is pressed, and at no other time', (
      tester,
    ) async {
      final asked = _clipboard(tester, '  $_address\n');
      final (desk, _, _) = await _open(tester, address: '');
      await _tap(tester, 'form.add');
      desk.last.answer.complete(AddRefused(faultOf(CatalogFaultCode.empty)));
      await _settle(tester);
      // Whether there is a text at all is what Flutter's own field asks, for its
      // menu; no system tells the person of that, and nothing is read.
      asked.removeWhere((call) => call == 'Clipboard.hasStrings');
      expect(asked, isEmpty);
      await _tap(tester, 'form.paste');
      asked.removeWhere((call) => call == 'Clipboard.hasStrings');
      expect(asked, ['Clipboard.getData']);
      expect(_field(tester).controller.text, _address);
      expect(_said(tester), isNull);
      expect(desk.tries, hasLength(1), reason: 'the person looks at it first');
    });

    testWidgets('without a text says so, and the text there stays', (
      tester,
    ) async {
      _clipboard(tester, null);
      await _open(tester);
      await _tap(tester, 'form.paste');
      expect(_said(tester), 'There is no text to paste');
      expect(_field(tester).controller.text, _address);
      await tester.enterText(find.byType(EditableText), 'a');
      await tester.pump();
      expect(_said(tester), isNull);
    });

    testWidgets('has no button on a TV, nor a word of one', (tester) async {
      await _open(tester, preset: FormFactorPreset.tv);
      expect(hubStop('form.paste'), findsNothing);
      expect(find.textContaining('Paste'), findsNothing);
    });
  });

  // The owner, 29 December: it opened as an empty white bar, which looked like an
  // app that hangs. The languages are those with the longest words for it that the
  // tests have letters for.
  group('on a TV', () {
    for (final (language, line) in [
      ('en', 'Press OK to type'),
      ('de', 'Zum Eingeben OK drücken'),
      ('fr', 'Appuyez sur OK pour écrire'),
      ('hu', 'Íráshoz nyomja meg az OK gombot'),
    ]) {
      testWidgets(
        'it opens with the word in the field that OK begins the typing '
        '· $language',
        (tester) async {
          await _open(
            tester,
            preset: FormFactorPreset.tv,
            locale: Locale(language),
            address: '',
            byKeys: true,
          );
          expectFocus('form.address');
          final words = find.descendant(
            of: hubStop('form.address'),
            matching: find.text(line),
          );
          final drawn = tester.renderObject<RenderParagraph>(
            find.descendant(of: words, matching: find.byType(RichText)),
          );
          expect(drawn.didExceedMaxLines, isFalse);
          expect(
            drawn.getMaxIntrinsicWidth(double.infinity),
            lessThan(drawn.size.width),
          );

          await _key(tester, LogicalKeyboardKey.arrowDown);
          await _settle(tester);
          expect(words, findsNothing);
        },
      );
    }

    testWidgets('it says nothing of it with an address in the field', (
      tester,
    ) async {
      await _open(tester, preset: FormFactorPreset.tv, byKeys: true);
      expectFocus('form.address');
      expect(find.text('Press OK to type').hitTestable(), findsNothing);
    });
  });

  group('the keys', () {
    testWidgets('start in the field; Enter adds; what went wrong takes the '
        'focus to what helps', (tester) async {
      final (desk, _, _) = await _open(
        tester,
        preset: FormFactorPreset.desktop,
        byKeys: true,
      );
      expectFocus('form.address');
      expect(_field(tester).textInputAction, TextInputAction.done);

      Future<void> enter(CatalogFault fault) async {
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _settle(tester);
        // The field is locked: another Enter does nothing here.
        expectFocus('form.add');
        await _key(tester, LogicalKeyboardKey.enter);
        desk.last.answer.complete(AddRefused(fault));
        await _settle(tester);
      }

      await enter(faultOf(CatalogFaultCode.badAddress));
      expect(desk.tries, hasLength(1));
      expectFocus('form.address');
      await enter(faultOf(CatalogFaultCode.noHost, host: githubFileServer));
      expect(desk.tries, hasLength(2));
      expectFocus('form.way');
      _field(tester).focusNode.requestFocus();
      await tester.pump();
      await enter(faultOf(CatalogFaultCode.timeout));
      expect(desk.tries, hasLength(3));
      expectFocus('form.add');
      expect(_label(tester, 'form.add'), 'Retry');

      await _key(tester, LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(find.byType(NfForm), findsNothing);
      expectFocus('page.open');
    });

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      testWidgets('go into the field of a form that a tap opened, and a '
          'keyboard comes for it (${preset.name})', (tester) async {
        await _open(tester, preset: preset, address: '');
        expect(_field(tester).focusNode.hasPrimaryFocus, isTrue);
        expect(_field(tester).readOnly, isFalse);
        expect(tester.testTextInput.isVisible, isTrue);
      });
    }

    testWidgets('stay on Cancel when the person went there before the answer '
        'came', (tester) async {
      final (desk, _, _) = await _open(
        tester,
        preset: FormFactorPreset.desktop,
        byKeys: true,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _settle(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expectFocus('form.cancel');
      desk.last.answer.complete(
        AddRefused(faultOf(CatalogFaultCode.noHost, host: githubFileServer)),
      );
      await _settle(tester);
      expectFocus('form.cancel');
    });

    testWidgets('of a remote start on the field, whose keyboard waits for OK, '
        'and reach the reason\'s button', (tester) async {
      final (desk, _, _) = await _open(
        tester,
        preset: FormFactorPreset.tv,
        byKeys: true,
      );
      expectFocus('form.address');
      expect(tester.testTextInput.isVisible, isFalse);
      expect(_field(tester).readOnly, isTrue);
      Future<void> arrow(LogicalKeyboardKey key, String to) async {
        await _key(tester, key);
        await tester.pump();
        expectFocus(to);
      }

      // ↓ goes to what adds, and not to Cancel, which lies nearer.
      await arrow(LogicalKeyboardKey.arrowDown, 'form.add');
      await arrow(LogicalKeyboardKey.arrowLeft, 'form.cancel');
      await arrow(LogicalKeyboardKey.arrowUp, 'form.address');
      await arrow(LogicalKeyboardKey.arrowDown, 'form.add');
      await _key(tester, LogicalKeyboardKey.select);
      await _settle(tester);
      desk.last.answer.complete(
        AddRefused(_otherSystem(ExtensionSystem.stremio)),
      );
      await _settle(tester);
      expectFocus('form.way');
      expect(hubStop('form.way').hitTestable(), findsOneWidget);
      await arrow(LogicalKeyboardKey.arrowDown, 'form.add');
      await arrow(LogicalKeyboardKey.arrowLeft, 'form.cancel');
      await arrow(LogicalKeyboardKey.arrowUp, 'form.way');
      await arrow(LogicalKeyboardKey.arrowUp, 'form.address');
      await arrow(LogicalKeyboardKey.arrowDown, 'form.way');
    });
  });

  group('what was typed', () {
    testWidgets('stays, with its reason, after a turn, another window and '
        'another language', (tester) async {
      final (desk, _, _) = await _open(tester);
      await _fail(tester, desk, faultOf(CatalogFaultCode.notFound));
      final english = _said(tester)!;
      for (final size in const [
        Size(800, 360),
        Size(1280, 800),
        Size(360, 800),
      ]) {
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(_field(tester).controller.text, _address, reason: '$size');
        expect(_said(tester), english, reason: '$size');
      }
      tester.platformDispatcher.localesTestValue = const [Locale('hi')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await _settle(tester);
      expect(_field(tester).controller.text, _address);
      expect(_label(tester, 'form.add'), isNot('Add'));
      expect(_said(tester), isNot(english));
      expect(
        _said(tester),
        lookupAppLocalizations(const Locale('hi')).extFaultNotFound,
      );
    });

    testWidgets('its reason is said in the language of the moment', (
      tester,
    ) async {
      for (final locale in ['en', 'hi', 'kn']) {
        await tester.pumpWidget(const SizedBox());
        final (desk, _, _) = await _open(tester, locale: Locale(locale));
        await _fail(tester, desk, _otherSystem(ExtensionSystem.cloudstream));
        final l10n = AppLocalizations.of(
          tester.element(find.byType(NfInfoNote)),
        )!;
        expect(l10n.localeName, locale);
        expect(_said(tester), contains(l10n.cloudStreamExtensions));
        expect(
          _label(tester, 'form.way'),
          l10n.extAddOpenPage(l10n.cloudStreamExtensions),
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('stands in the field and nowhere else', (tester) async {
      final semantics = tester.ensureSemantics();
      final (desk, stage, _) = await _open(tester);
      void look() {
        for (final node in _nodes(tester)) {
          final said = [
            node.label,
            node.hint,
            node.tooltip,
            node.identifier,
            if (!node.flagsCollection.isTextField) node.value,
          ].join(' ');
          expect(said, isNot(contains('k3y')));
        }
        for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
          expect(text.text.toPlainText(), isNot(contains('k3y')));
        }
      }

      look();
      await _tap(tester, 'form.add');
      look();
      desk.last.answer.complete(
        AddRefused(faultOf(CatalogFaultCode.refused, host: 'files.test')),
      );
      await _settle(tester);
      look();
      expect(
        tester.widget<TextField>(find.byType(TextField)).restorationId,
        isNull,
      );
      expect(stage.log.join('\n'), isNot(contains('k3y')));
      semantics.dispose();
    });
  });

  group('for every hand', () {
    for (final (name, preset, locale) in [
      ('a phone', FormFactorPreset.phonePortrait, 'en'),
      ('a phone, from right to left', FormFactorPreset.phonePortrait, 'ar'),
      ('a tablet', FormFactorPreset.tabletPortrait, 'kn'),
      ('a desktop', FormFactorPreset.desktop, 'hi'),
      ('a TV', FormFactorPreset.tv, 'en'),
    ]) {
      testWidgets('it is laid out and named on $name', (tester) async {
        final semantics = tester.ensureSemantics();
        final (desk, _, _) = await _open(
          tester,
          preset: preset,
          locale: Locale(locale),
        );
        await takePicture(tester, 'add-$locale-${preset.name}');
        await _fail(
          tester,
          desk,
          faultOf(CatalogFaultCode.noConnection, host: githubFileServer),
        );
        expect(tester.takeException(), isNull);
        await takePicture(tester, 'add-failed-$locale-${preset.name}');
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        if (!preset.isTv && !preset.isDesktopOs) {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        }
        semantics.dispose();
      });
    }
  });
}

/// Every node a screen reader can come to.
List<SemanticsData> _nodes(WidgetTester tester) {
  final all = <SemanticsData>[];
  void visit(SemanticsNode node) {
    all.add(node.getSemanticsData());
    // What is merged into a node is no node to a screen reader.
    if (node.mergeAllDescendantsIntoThisNode) return;
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return all;
}
