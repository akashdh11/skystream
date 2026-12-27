/// The page of open-source licences (plan 6F, Task 6F-5): the notice, the list,
/// the text of one, and what stands there while they load or when they can't.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart' show Locale, Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfDialogSurface,
        NfRow,
        NfSheetSurface,
        NfSpinner,
        NfTextPage,
        NfTextPart;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/application/licences.dart';
import 'package:skystream/features/settings/settings.dart';

import '../../support/app_golden.dart';
import '../../support/settings_fakes.dart';

const _page = 'settings-about-licences';

LicencedPackage _package(String name, List<String> texts) =>
    LicencedPackage(name, [
      for (final text in texts) LicenseEntryWithLineBreaks([name], text),
    ]);

final _packages = [
  _package(kOwnPackage, ['                The GPL\n\n  0. Definitions.']),
  _package('dart.dev', ['One.\n\n   Set in.', 'Two.']),
  _package('zlib', ['Three.']),
  for (var i = 0; i < 60; i++) _package('zz$i', ['Text $i.']),
];

void main() {
  /// How often they were asked for, and what comes of it.
  late int asked;
  late FutureOr<List<LicencedPackage>> Function() answer;

  setUp(() {
    asked = 0;
    answer = () => _packages;
  });

  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    Locale? locale,
    double textScale = 1,
    bool settle = true,
  }) async {
    final at = SettingsPlace.tryParse('about/licences')!;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final tree = SettingsTree([
      [
        fakeSection('about', [licencesRow]),
      ],
    ]);
    await pumpAppScreen(
      tester,
      preset.isTv
          ? SettingsScreen(
              tree: tree,
              open: at,
              twoPanes: true,
              onGo: (_) {},
              note: SettingsNote()..leave(at),
            )
          : SettingsPlacePage(tree: tree, place: at, onGo: (_) {}),
      preset: preset,
      locale: locale,
      overrides: [
        keptAppVersionProvider.overrideWith((_) async => '3.0.0 +300'),
        licencedPackagesProvider.overrideWith((ref) async {
          asked++;
          return answer();
        }),
      ],
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  Finder row(String name) => find.widgetWithText(NfRow, name);
  List<NfTextPart> parts(WidgetTester tester) =>
      tester.widget<NfTextPage>(find.byType(NfTextPage)).parts;

  testWidgets('has the notice, then each package with its count, the app under '
      'the name people know', (tester) async {
    await pump(tester);
    expect(find.text('SkyStream 3.0.0 +300'), findsOneWidget);
    expect(find.textContaining('ABSOLUTELY NO WARRANTY'), findsOneWidget);
    expect(find.text('Powered by Flutter'), findsOneWidget);
    final rows = tester.widgetList<NfRow>(find.byType(NfRow)).take(3);
    expect(
      [for (final row in rows) (row.title, row.line)],
      [
        ('SkyStream', '1 licence'),
        ('dart.dev', '2 licences'),
        ('zlib', '1 licence'),
      ],
    );
    // It is a lazy list: those far down aren't built.
    expect(row('zz59'), findsNothing);
  });

  testWidgets("opens a package's licences in a sheet, one under the other with "
      'a line between, and Back returns to the list', (tester) async {
    await pump(tester);
    await tester.tap(row('dart.dev'));
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsOneWidget);
    expect(
      [
        for (final part in parts(tester))
          (part.text, part.indent, part.divided),
      ],
      [('One.', 0, false), ('Set in.', 1, false), ('Two.', 0, true)],
    );
    expect(find.text('Two.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NfTextPage), findsNothing);
    expect(row('dart.dev'), findsOneWidget);
  });

  testWidgets('a name is read from left to right on a page that goes the other '
      'way, also over its text', (tester) async {
    answer = () => [
      _package('_shared', ['One.']),
    ];
    await pump(tester, locale: const Locale('ar'));
    const name = '\u2066_shared\u2069';
    expect(tester.widget<NfRow>(find.byType(NfRow)).title, name);
    await tester.tap(row(name));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(NfSheetSurface),
        matching: find.text(name),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a centred title stands at the start of its line', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(row('SkyStream'));
    await tester.pumpAndSettle();
    expect(
      [for (final part in parts(tester)) (part.text, part.indent)],
      [('The GPL', 0), ('0. Definitions.', 0)],
    );
  });

  testWidgets('two OKs in one frame open it once', (tester) async {
    await pump(tester, preset: FormFactorPreset.tv);
    // A second tap would prove nothing: until the next frame the navigator
    // takes none.
    for (var count = 0; count < 2; count++) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey.select,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.select,
      );
    }
    await tester.pumpAndSettle();
    expect(find.byType(NfTextPage, skipOffstage: false), findsOneWidget);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfTextPage, skipOffstage: false), findsNothing);
    expectFocus('$_page.list.0');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfTextPage), findsOneWidget);
  });

  for (final (preset, locale) in [
    (FormFactorPreset.phonePortrait, const Locale('en')),
    (FormFactorPreset.phoneLandscape, const Locale('kn')),
    (FormFactorPreset.desktopNarrow, const Locale('ar')),
    (FormFactorPreset.tv, const Locale('hi')),
  ]) {
    testWidgets('fits at twice the text on ${preset.name} in '
        '${locale.languageCode}', (tester) async {
      await pump(tester, preset: preset, locale: locale, textScale: 2);
      expect(tester.takeException(), isNull);
      // In Arabic a name says by itself which way it is read.
      final ours = row(
        locale.languageCode == 'ar' ? '\u2066SkyStream\u2069' : 'SkyStream',
      );
      // The notice alone can fill the page.
      await tester.scrollUntilVisible(
        ours,
        200,
        // On a TV the list of the sections stands beside it.
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(ours);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(NfTextPage)).height, greaterThan(60));
    });

    testWidgets(
      'fits at twice the text on ${preset.name} in '
      '${locale.languageCode} when nothing can be read: Try again is reached',
      (tester) async {
        answer = () => throw StateError('no bundle');
        await pump(tester, preset: preset, locale: locale, textScale: 2);
        expect(tester.takeException(), isNull);
        final retry = find.byType(NfButton, skipOffstage: false);
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(asked, 2);
      },
    );
  }

  testWidgets('is a dialog on a desktop', (tester) async {
    await pump(tester, preset: FormFactorPreset.desktop);
    await tester.tap(row('zlib'));
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsOneWidget);
    expect(find.text('Three.'), findsOneWidget);
  });

  testWidgets('on a TV the first package has the focus, a text fills the screen '
      'under its name, and Back returns to the same row', (tester) async {
    await pump(tester, preset: FormFactorPreset.tv);
    expectFocus('$_page.list.0');
    await press(tester, 'DO');
    await tester.pumpAndSettle();
    expectFocus('licence.text');
    expect(
      tester.getSize(find.byType(NfTextPage)).width,
      greaterThan(800),
      reason: 'the whole screen but its edges',
    );
    // The page under a full screen isn't drawn, so the name is the text's own.
    expect(find.text('dart.dev'), findsOneWidget);
    expect(find.text('2 licences'), findsOneWidget);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(NfTextPage), findsNothing);
    expectFocus('$_page.list.1');
    // The notice is over the first row, and comes back with it.
    await press(tester, 'DDDDDDDDUUUUUUUUU');
    await tester.pumpAndSettle();
    expectFocus('$_page.list.0');
    expect(find.text('Powered by Flutter').hitTestable(), findsOneWidget);
  });

  testWidgets('the notice stands while they load, and when they can\'t be read '
      'one can ask again', (tester) async {
    final first = Completer<List<LicencedPackage>>();
    answer = () => first.future;
    await pump(tester, settle: false);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NfSpinner), findsOneWidget);
    expect(find.text('Powered by Flutter'), findsOneWidget);

    first.completeError(StateError('no bundle'));
    await tester.pumpAndSettle();
    expect(find.text("The licences couldn't be read."), findsOneWidget);
    expect(find.byType(NfSpinner), findsNothing);
    expect(find.text('Powered by Flutter'), findsOneWidget);

    answer = () => _packages;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(asked, 2);
    expect(row('zlib'), findsOneWidget);
  });

  testWidgets('on a TV the focus waits for the list, or for the button', (
    tester,
  ) async {
    final first = Completer<List<LicencedPackage>>();
    answer = () => first.future;
    await pump(tester, preset: FormFactorPreset.tv, settle: false);
    await tester.pump(const Duration(seconds: 1));
    first.completeError(StateError('no bundle'));
    await tester.pumpAndSettle();
    expectFocus('$_page.retry');
    answer = () => _packages;
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('$_page.list.0');
  });
}
