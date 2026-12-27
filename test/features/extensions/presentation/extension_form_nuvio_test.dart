// The settings form of a Nuvio scraper (plan 6G, 6G-R6): 6D's form with what only
// Nuvio's format has. Its texts and numbers, a password that is saved and never
// shown, "Use the defaults", a store that refuses, a script that fails, and a
// remote's way through it. The scraper in it is made up.
import 'dart:async' show Completer;

import 'package:drift/native.dart' show SqliteException;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:sky_data/sky_data.dart' show DataStoreException;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/features/extensions/presentation/extension_form.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../common/extensions/support/expect_settings.dart';
import '../support/form_stage.dart'
    show formIsOpen, openerStop, settle, spoken, tapStop, typeIn, typedIn;
import '../support/hub_pump.dart';
import '../support/nuvio_form_stage.dart';

final AppLocalizationsEn _en = AppLocalizationsEn();

/// The places of [everyKind]'s fields.
const _host = 0, _pass = 1, _quality = 2, _hd = 3, _limit = 4;

const _passField = NuvioSettingsField(
  type: 'text',
  key: 'pass',
  label: 'Pass word',
  isPassword: true,
);

Future<void> _choose(WidgetTester tester, int place, int at) async {
  await tapStop(tester, placeStop(place));
  await tapStop(tester, 'picker.$at');
}

/// The list builds what is near alone, so what is at its end is gone to.
Future<void> _bringUp(
  WidgetTester tester,
  String stop, {
  bool isAbove = false,
}) async {
  await tester.dragUntilVisible(
    hubStop(stop),
    find.descendant(
      of: find.byType(ExtensionFormView),
      matching: find.byType(ListView),
    ),
    Offset(0, isAbove ? 100 : -100),
  );
  await settle(tester);
}

String _typedText(WidgetTester tester, int place) =>
    typedIn(tester, place, stop: placeStop(place)).text;

/// Whether the switch at [place] is on.
bool? _isOn(WidgetTester tester, int place) => tester
    .widget<NfRow>(
      find.ancestor(
        of: hubStop(placeStop(place)),
        matching: find.byType(NfRow),
      ),
    )
    .value;

/// Where a password may be read by somebody who is not to: on the page, by a
/// screen reader, in a dump of the widgets, and in one of what is drawn.
void _expectSilent(WidgetTester tester, List<String> passwords) {
  final said = {
    'the texts of the page': [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        text.data ?? text.textSpan!.toPlainText(),
    ].join('|'),
    'what is read out': spoken(tester),
    'the stops': [
      for (final stop in tester.widgetList<FocusStop>(find.byType(FocusStop)))
        stop.id,
    ].join('|'),
    'a dump of the widgets': tester.binding.rootElement!.toStringDeep(),
    'a dump of what is drawn': [
      for (final view in tester.binding.renderViews) view.toStringDeep(),
    ].join(),
  };
  for (final MapEntry(key: where, value: text) in said.entries) {
    expect(passwords.any(text.contains), isFalse, reason: 'a value in $where');
  }
}

void main() {
  testWidgets('it opens with a still row, and Close works at once', (
    tester,
  ) async {
    final stage = NuvioFormStage(waits: true);
    await openNuvioForm(tester, stage);
    expect(find.byType(NfSkeleton), findsWidgets);
    expect(spoken(tester), contains(_en.extFormReading));
    expect(hubStop(nuvioDefaults), findsNothing);
    await tapStop(tester, nuvioClose);
    expect(formIsOpen, isFalse);
    expect(stage.saves, isEmpty);
  });

  testWidgets('a save of nothing yet writes nothing', (tester) async {
    final stage = NuvioFormStage(waits: true);
    await openNuvioForm(tester, stage);
    await tapStop(tester, nuvioSave);
    expect(formIsOpen, isFalse);
    expect(stage.saves, isEmpty);
  });

  testWidgets('each field stands under the words that go before it', (
    tester,
  ) async {
    await openNuvioForm(
      tester,
      NuvioFormStage(saved: everySaved),
      preset: FormFactorPreset.tabletPortrait,
    );
    double topOf(Finder what) => tester.getTopLeft(what).dy;
    final tops = [
      topOf(find.text('Your site')),
      topOf(find.text('It needs one of your own.\nWith its port.')),
      for (final place in [_host, _pass, _quality])
        topOf(hubStop(placeStop(place))),
      topOf(find.text('More of it')),
      topOf(hubStop(placeStop(_hd))),
    ];
    expect(tops, [...tops]..sort());
    expect(_typedText(tester, _host), 'one.test');
    expect(find.text('What a browser takes.'), findsOneWidget);
    expect(find.text('Full HD'), findsOneWidget);
    expect(_isOn(tester, _hd), isFalse);
    expect(_typedText(tester, _limit), '7');
    // The extension's own caption stands in the place of the form's.
    expect(find.text(_en.settings), findsNothing);
    await _bringUp(tester, nuvioDefaults);
    final last = [
      topOf(hubStop(placeStop(_hd))),
      topOf(hubStop(placeStop(_limit))),
      topOf(find.text('Made by nobody.')),
      topOf(hubStop(nuvioDefaults)),
    ];
    expect(last, [...last]..sort());
  });

  testWidgets('what it says of a site shows while its field is empty', (
    tester,
  ) async {
    await openNuvioForm(tester, NuvioFormStage());
    expect(find.text('files.example.test'), findsOneWidget);
  });

  group('a save', () {
    testWidgets('writes all that it shows, also when nothing was changed', (
      tester,
    ) async {
      final stage = NuvioFormStage();
      final hub = await openNuvioForm(tester, stage);
      await tapStop(tester, nuvioSave);
      expect(formIsOpen, isFalse);
      final save = stage.saves.single;
      expectSettings(save.values, {'quality': 'auto', 'hd': true, 'limit': 20});
      expect(save.remove, isEmpty);
      expect(save.form, {'host', 'pass', 'quality', 'hd', 'limit'});
      expect(hub.settings.looked, 1);
    });

    testWidgets('writes what was changed, each to its type', (tester) async {
      final stage = NuvioFormStage(saved: everySaved);
      await openNuvioForm(
        tester,
        stage,
        preset: FormFactorPreset.tabletPortrait,
      );
      await typeIn(tester, _host, 'two.test', stop: placeStop(_host));
      await _choose(tester, _quality, 0);
      await tapStop(tester, placeStop(_hd));
      await typeIn(tester, _limit, '2.5', stop: placeStop(_limit));
      await tapStop(tester, nuvioSave);
      expectSettings(stage.saves.single.values, {
        'host': 'two.test',
        'quality': 'auto',
        'hd': true,
        'limit': 2.5,
      });
    });

    testWidgets('that is pressed twice is made once', (tester) async {
      final stage = NuvioFormStage()..holds = Completer();
      await openNuvioForm(tester, stage);
      await tester.tap(hubStop(nuvioSave));
      await tester.pump();
      await tester.tap(hubStop(nuvioSave));
      await settle(tester);
      expect(formIsOpen, isTrue);
      expect(stage.saves, hasLength(1));
      stage.holds!.complete();
      await settle(tester);
      expect(formIsOpen, isFalse);
      expect(stage.saves, hasLength(1));
    });

    testWidgets('on a device that is full says so', (tester) async {
      final stage = NuvioFormStage()
        ..fails = DataStoreException(
          'insert',
          'SqliteException',
          SqliteException(extendedResultCode: 13, message: 'full'),
        );
      await openNuvioForm(tester, stage);
      await tapStop(tester, nuvioSave);
      expect(formIsOpen, isTrue);
      expect(find.text(_en.extFormNoRoom), findsOneWidget);
    });

    testWidgets('of what is no number says so under it, and writes nothing', (
      tester,
    ) async {
      final stage = NuvioFormStage(saved: everySaved);
      await openNuvioForm(
        tester,
        stage,
        preset: FormFactorPreset.tabletPortrait,
      );
      await typeIn(tester, _limit, 'seven', stop: placeStop(_limit));
      await tapStop(tester, nuvioSave);
      expect(stage.saves, isEmpty);
      expect(find.text(_en.extFormNoNumber).hitTestable(), findsOneWidget);
      expectFocus(placeStop(_limit));
      await typeIn(tester, _limit, '8', stop: placeStop(_limit));
      await settle(tester);
      expect(find.text(_en.extFormNoNumber), findsNothing);
      await tapStop(tester, nuvioSave);
      expect(stage.saves.single.values['limit'], 8);
    });
  });

  group('a choice', () {
    const choice = NuvioSettingsField(
      type: 'select',
      key: 'quality',
      label: 'Quality',
      options: [(label: 'Automatic', value: 'auto')],
    );

    testWidgets('that nobody made says so', (tester) async {
      final stage = NuvioFormStage(layout: const [choice]);
      await openNuvioForm(tester, stage);
      expect(find.text(_en.extFormNotChosen), findsOneWidget);
      // It stands over what there is to choose, however long that is.
      await _choose(tester, 0, 1);
      expect(find.text('Automatic'), findsOneWidget);
      await tapStop(tester, nuvioSave);
      expectSettings(stage.saves.single.values, {'quality': 'auto'});
    });

    testWidgets('that is on offer no more stays until another is made', (
      tester,
    ) async {
      final stage = NuvioFormStage(
        layout: const [choice],
        saved: const NuvioSavedSettings(values: {'quality': 'tiny'}),
      );
      await openNuvioForm(tester, stage);
      expect(find.text('tiny'), findsOneWidget);
      await tapStop(tester, nuvioSave);
      expectSettings(stage.saves.single.values, {'quality': 'tiny'});
    });

    testWidgets('that its name made a secret is what it is, and is settled by '
        'one save', (tester) async {
      final stage = NuvioFormStage(
        layout: const [
          NuvioSettingsField(
            type: 'select',
            key: 'pinMode',
            label: 'Ask for the PIN',
            defaultValue: 'ask',
            options: [
              (label: 'Every time', value: 'ask'),
              (label: 'Never', value: 'never'),
            ],
          ),
        ],
        saved: const NuvioSavedSettings(
          passwords: {'pinMode'},
          unread: {'pinMode'},
          state: NuvioSettingsState.missing,
        ),
      );
      await openNuvioForm(tester, stage);
      expect(find.text('Every time'), findsOneWidget);
      expect(find.text(_en.extFormPasswordLost), findsNothing);
      expect(find.text(_en.extFormLost), findsOneWidget);
      await tapStop(tester, nuvioSave);
      expectSettings(stage.saves.single.values, {'pinMode': 'ask'});
    });
  });

  group('the defaults', () {
    testWidgets('fill the fields, and are nothing before Save', (tester) async {
      final stage = NuvioFormStage(saved: everySaved);
      await openNuvioForm(
        tester,
        stage,
        preset: FormFactorPreset.tabletPortrait,
      );
      await _bringUp(tester, nuvioDefaults);
      await tapStop(tester, nuvioDefaults);
      expect(_isOn(tester, _hd), isTrue);
      expect(_typedText(tester, _limit), '20');
      await _bringUp(tester, placeStop(_quality), isAbove: true);
      expect(find.text('Automatic'), findsOneWidget);
      await _bringUp(tester, placeStop(_pass), isAbove: true);
      expect(find.text(_en.extFormPasswordGoes), findsOneWidget);
      await _bringUp(tester, placeStop(_host), isAbove: true);
      expect(_typedText(tester, _host), '');
      expect(stage.saves, isEmpty);

      // Close asks, since something would be lost.
      await tapStop(tester, nuvioClose);
      expect(find.text(_en.extFormDiscardTitle), findsOneWidget);
      await tapStop(tester, 'confirm.ok');
      expect(formIsOpen, isFalse);
      expect(stage.saves, isEmpty);
    });

    testWidgets('are saved by Save, and a password without one goes', (
      tester,
    ) async {
      final stage = NuvioFormStage(saved: everySaved);
      await openNuvioForm(
        tester,
        stage,
        preset: FormFactorPreset.tabletPortrait,
      );
      await _bringUp(tester, nuvioDefaults);
      await tapStop(tester, nuvioDefaults);
      await tapStop(tester, nuvioSave);
      final save = stage.saves.single;
      expectSettings(save.values, {'quality': 'auto', 'hd': true, 'limit': 20});
      expect(save.remove, {'pass'});
    });

    testWidgets('undo what was typed and is no number', (tester) async {
      final stage = NuvioFormStage();
      await openNuvioForm(
        tester,
        stage,
        preset: FormFactorPreset.tabletPortrait,
      );
      await typeIn(tester, _limit, 'seven', stop: placeStop(_limit));
      await tapStop(tester, nuvioSave);
      expect(find.text(_en.extFormNoNumber), findsOneWidget);
      await _bringUp(tester, nuvioDefaults);
      await tapStop(tester, nuvioDefaults);
      expect(find.text(_en.extFormNoNumber), findsNothing);
      await tapStop(tester, nuvioSave);
      expect(stage.saves.single.values['limit'], 20);
    });
  });

  group('a saved password', () {
    const saved = NuvioSavedSettings(
      values: {'pass': keptHidden},
      passwords: {'pass'},
    );

    Finder field() => find.descendant(
      of: find.byType(ExtensionFormView),
      matching: find.byType(EditableText),
    );

    testWidgets('is said to be there, and stays when nobody touches it', (
      tester,
    ) async {
      final stage = NuvioFormStage(layout: const [_passField], saved: saved);
      await openNuvioForm(tester, stage);
      expect(find.text(_en.extFormPassword), findsOneWidget);
      expect(field(), findsNothing);
      await tapStop(tester, nuvioSave);
      final save = stage.saves.single;
      expect(save.values.containsKey('pass'), isFalse);
      expect(save.remove, isEmpty);
    });

    testWidgets('is replaced by what is typed, and by nothing else', (
      tester,
    ) async {
      final stage = NuvioFormStage(layout: const [_passField], saved: saved);
      await openNuvioForm(tester, stage);
      await _choose(tester, 0, 1);
      expect(field(), findsOneWidget);
      expect(tester.widget<EditableText>(field()).controller.text, isEmpty);
      expect(tester.widget<EditableText>(field()).obscureText, isTrue);
      expect(find.text(_en.extFormPasswordEmpty), findsOneWidget);
      expectFocus('${placeStop(0)}.typed');

      await tapStop(tester, nuvioSave);
      expect(stage.saves.single.values.containsKey('pass'), isFalse);
      expect(stage.saves.single.remove, isEmpty);

      await openNuvioForm(tester, stage);
      await _choose(tester, 0, 1);
      await typeIn(tester, 0, newHidden, stop: '${placeStop(0)}.typed');
      await tapStop(tester, nuvioSave);
      expect(stage.saves.last.values['pass'] == newHidden, isTrue);
    });

    testWidgets(
      'goes with the save when it is removed, unless it is taken back',
      (tester) async {
        final stage = NuvioFormStage(layout: const [_passField], saved: saved);
        await openNuvioForm(tester, stage);
        await _choose(tester, 0, 2);
        expect(find.text(_en.extFormPasswordGoes), findsOneWidget);
        expect(stage.saves, isEmpty);
        await tapStop(tester, nuvioSave);
        expect(stage.saves.single.remove, {'pass'});

        await openNuvioForm(tester, stage);
        await _choose(tester, 0, 2);
        await _choose(tester, 0, 0);
        expect(find.text(_en.extFormPassword), findsOneWidget);
        await tapStop(tester, nuvioSave);
        expect(stage.saves.last.remove, isEmpty);
      },
    );

    for (final (name, state, line, note) in [
      (
        'that nothing can read any more',
        NuvioSettingsState.missing,
        _en.extFormPasswordLost,
        _en.extFormLost,
      ),
      (
        'that can not be read just now',
        NuvioSettingsState.unreadable,
        _en.extFormPasswordShut,
        _en.extFormShut,
      ),
    ]) {
      testWidgets('$name says so, and can be replaced', (tester) async {
        final stage = NuvioFormStage(
          layout: const [_passField],
          saved: NuvioSavedSettings(
            passwords: const {'pass'},
            unread: const {'pass'},
            state: state,
          ),
        );
        await openNuvioForm(tester, stage);
        expect(find.text(line), findsOneWidget);
        expect(find.text(note), findsOneWidget);
        await _choose(tester, 0, 1);
        expect(
          find.text(_en.extFormPasswordEmpty),
          state == NuvioSettingsState.missing ? findsNothing : findsOneWidget,
          reason: 'an empty field keeps nothing that is lost',
        );
        await typeIn(tester, 0, newHidden, stop: '${placeStop(0)}.typed');
        await tapStop(tester, nuvioSave);
        expect(stage.saves.single.values['pass'] == newHidden, isTrue);
      });
    }
  });

  group('a protected storage that does not answer', () {
    testWidgets('has the save say so, keep what was typed, and go on anyway', (
      tester,
    ) async {
      final stage = NuvioFormStage(layout: const [_passField]);
      stage.fails = stage.keyShut;
      final hub = await openNuvioForm(tester, stage);
      await typeIn(tester, 0, newHidden, stop: placeStop(0));
      expect(hubStop(nuvioAnyway), findsNothing);
      await tapStop(tester, nuvioSave);
      expect(formIsOpen, isTrue);
      expect(find.text(_en.extFormKeyShut), findsOneWidget);
      expect(_typedText(tester, 0) == newHidden, isTrue);

      // Once more, by the button that now says so.
      expect(
        find.descendant(of: hubStop(nuvioSave), matching: find.text(_en.retry)),
        findsOneWidget,
      );
      await tapStop(tester, nuvioSave);
      expect(stage.saves, hasLength(2));
      expect(stage.savedAnyway, isEmpty);

      await tapStop(tester, nuvioAnyway);
      expect(formIsOpen, isFalse);
      expect(stage.saves, hasLength(2));
      expect(stage.savedAnyway.single.values['pass'] == newHidden, isTrue);
      expect(hub.log.any((line) => line.contains(newHidden)), isFalse);
      expect(hub.log.where((line) => line.contains('FormKeyShut')), isNotEmpty);
    });

    testWidgets('offers no price where the save failed for another reason', (
      tester,
    ) async {
      final stage = NuvioFormStage()..fails = StateError('no');
      await openNuvioForm(tester, stage);
      await tapStop(tester, nuvioSave);
      expect(find.text(_en.extFormNotSaved), findsOneWidget);
      expect(hubStop(nuvioAnyway), findsNothing);
    });

    for (final (preset, isSaid) in [
      (FormFactorPreset.desktop, true),
      (FormFactorPreset.phonePortrait, false),
      (FormFactorPreset.tv, false),
    ]) {
      testWidgets('leaves a password in the open, which a ${preset.name} '
          '${isSaid ? 'says' : 'leaves out'}', (tester) async {
        await openNuvioForm(
          tester,
          NuvioFormStage(isInTheOpen: true),
          preset: preset,
        );
        expect(
          find.text(_en.accountUnprotected),
          isSaid ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('says nothing of it where there is no password', (
      tester,
    ) async {
      await openNuvioForm(
        tester,
        NuvioFormStage(
          layout: const [
            NuvioSettingsField(type: 'toggle', key: 'hd', label: 'Only HD'),
          ],
          isInTheOpen: true,
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(find.text(_en.accountUnprotected), findsNothing);
    });
  });

  group('no form', () {
    testWidgets('for a script that failed says why, and that all is kept', (
      tester,
    ) async {
      final stage = NuvioFormStage(
        saved: everySaved,
        fault: ExtensionTimedOut(scraperId, const Duration(seconds: 20)),
      );
      await openNuvioForm(tester, stage);
      expect(
        find.text(_en.extFormNoFields(_en.extensionFailedTimeout)),
        findsOneWidget,
      );
      expect(hubStop(nuvioDefaults), findsNothing);
      stage.fault = null;
      await tapStop(tester, nuvioAgain);
      expect(stage.asked, 2);
      expect(_typedText(tester, _host), 'one.test');
      expect(find.text(_en.extFormPassword), findsOneWidget);
    });

    testWidgets('has nothing to save', (tester) async {
      final stage = NuvioFormStage(
        fault: ExtensionTimedOut(scraperId, const Duration(seconds: 20)),
      );
      await openNuvioForm(tester, stage);
      await tapStop(tester, nuvioSave);
      expect(formIsOpen, isFalse);
      expect(stage.saves, isEmpty);
    });

    testWidgets('where nothing that is saved can be read', (tester) async {
      final stage = NuvioFormStage(
        fault: ExtensionPasswordUnread(scraperId, missing: false),
        isUnread: true,
      );
      await openNuvioForm(tester, stage);
      expect(find.text(_en.extFormUnread), findsOneWidget);
      expect(hubStop(nuvioAgain), findsOneWidget);
      await tapStop(tester, nuvioSave);
      expect(stage.saves, isEmpty);
    });

    testWidgets('where the script has none', (tester) async {
      final stage = NuvioFormStage(layout: const []);
      await openNuvioForm(tester, stage);
      expect(find.text(_en.extFormNothing), findsOneWidget);
      expect(hubStop(nuvioDefaults), findsNothing);
      await tapStop(tester, nuvioSave);
      expect(stage.saves, isEmpty);
    });

    testWidgets('where the script only has something to say', (tester) async {
      await openNuvioForm(
        tester,
        NuvioFormStage(
          layout: const [
            NuvioSettingsField(type: 'info', label: 'All is set.'),
          ],
        ),
      );
      expect(find.text('All is set.'), findsOneWidget);
      expect(find.text(_en.extFormNothing), findsNothing);
    });

    testWidgets('in a start without extensions', (tester) async {
      final stage = NuvioFormStage();
      await openNuvioForm(
        tester,
        stage,
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      expect(find.text(_en.extensionsOffThisLaunch), findsOneWidget);
      expect(hubStop(placeStop(0)), findsNothing);
      await tapStop(tester, nuvioSave);
      expect(stage.saves, isEmpty);
    });
  });

  testWidgets('no value of a password is said anywhere', (tester) async {
    final semantics = tester.ensureSemantics();
    final stage = NuvioFormStage(
      layout: const [
        NuvioSettingsField(type: 'info', label: 'You are in with $keptHidden.'),
        _passField,
        NuvioSettingsField(
          type: 'text',
          key: 'token',
          label: 'Code',
          defaultValue: keptHidden,
        ),
        NuvioSettingsField(type: 'text', key: 'apiKey', label: 'Its code'),
      ],
      saved: const NuvioSavedSettings(
        values: {'pass': keptHidden},
        passwords: {'pass'},
      ),
    );
    stage.fails = stage.keyShut;
    final hub = await openNuvioForm(
      tester,
      stage,
      preset: FormFactorPreset.tabletPortrait,
    );
    _expectSilent(tester, [keptHidden]);
    await tapStop(tester, placeStop(0));
    _expectSilent(tester, [keptHidden]);
    await tapStop(tester, 'picker.1');
    await typeIn(tester, 0, newHidden, stop: '${placeStop(0)}.typed');
    await typeIn(tester, 2, newHidden, stop: placeStop(2));
    await tapStop(tester, nuvioSave);
    expect(find.text(_en.extFormKeyShut), findsOneWidget);
    _expectSilent(tester, [keptHidden, newHidden]);
    for (final (at, line) in hub.log.indexed) {
      expect(
        line.contains(keptHidden) || line.contains(newHidden),
        isFalse,
        reason: 'a value in line $at of the log',
      );
    }
    semantics.dispose();
  });

  testWidgets('a remote goes from its first row to its buttons and back', (
    tester,
  ) async {
    await openNuvioForm(
      tester,
      NuvioFormStage(saved: everySaved),
      preset: FormFactorPreset.tv,
    );
    final down = [
      for (var place = 0; place < 5; place++) placeStop(place),
      nuvioDefaults,
    ];
    expectFocus(down.first);
    for (final stop in down.skip(1)) {
      await press(tester, 'D');
      await settle(tester);
      expectFocus(stop);
    }
    expect(find.text('Made by nobody.').hitTestable(), findsOneWidget);
    await press(tester, 'D');
    await settle(tester);
    expect(focusedStopId(), anyOf(nuvioClose, nuvioSave));
    for (final stop in down.reversed) {
      await press(tester, 'U');
      await settle(tester);
      expectFocus(stop);
    }
    // The words over the first row come back into sight with it.
    expect(find.text('Your site').hitTestable(), findsOneWidget);
    await press(tester, 'B');
    await settle(tester);
    expect(formIsOpen, isFalse);
    expectFocus(openerStop);
  });

  testWidgets('a remote replaces a password, and saves anyway', (tester) async {
    final stage = NuvioFormStage(
      layout: const [_passField],
      saved: const NuvioSavedSettings(
        values: {'pass': keptHidden},
        passwords: {'pass'},
      ),
    );
    stage.fails = stage.keyShut;
    await openNuvioForm(tester, stage, preset: FormFactorPreset.tv);
    expectFocus(placeStop(0));
    await press(tester, 'O');
    await settle(tester);
    expectFocus('picker.0');
    await press(tester, 'D');
    await press(tester, 'O');
    await settle(tester);
    expectFocus('${placeStop(0)}.typed');
    // OK opens the system's keyboard, and its Done closes it.
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, newHidden);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expectFocus('${placeStop(0)}.typed');
    for (var i = 0; i < 4 && focusedStopId() != nuvioDefaults; i++) {
      await press(tester, 'D');
      await settle(tester);
    }
    expectFocus(nuvioDefaults);
    await press(tester, 'D');
    await settle(tester);
    if (focusedStopId() != nuvioSave) await press(tester, 'R');
    await settle(tester);
    expectFocus(nuvioSave);
    await press(tester, 'O');
    await settle(tester);
    expect(find.text(_en.extFormKeyShut).hitTestable(), findsOneWidget);
    expectFocus(nuvioSave);
    await press(tester, 'L');
    await settle(tester);
    expectFocus(nuvioAnyway);
    await press(tester, 'O');
    await settle(tester);
    expect(formIsOpen, isFalse);
    expect(stage.savedAnyway.single.values['pass'] == newHidden, isTrue);
    expectFocus(openerStop);
  });

  testWidgets('a key of a keyboard closes it', (tester) async {
    await openNuvioForm(
      tester,
      NuvioFormStage(saved: everySaved),
      preset: FormFactorPreset.desktop,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(formIsOpen, isFalse);
  });

  group('is whole', () {
    for (final (name, scale, locale) in [
      ('in English', 1.0, null),
      ('at 200 % in Hindi,', 2.0, const Locale('hi')),
      ('at 200 % in Kannada,', 2.0, const Locale('kn')),
      ('from right to left,', 1.0, const Locale('ar')),
    ]) {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        testWidgets('$name on a ${preset.name}', (tester) async {
          final stage = NuvioFormStage(
            saved: const NuvioSavedSettings(
              values: {'host': 'one.test'},
              passwords: {'pass'},
              unread: {'pass'},
              state: NuvioSettingsState.missing,
            ),
            isInTheOpen: true,
          );
          stage.fails = stage.keyShut;
          await openNuvioForm(
            tester,
            stage,
            preset: preset,
            textScale: scale,
            locale: locale,
          );
          final seen = <String, Size>{};
          void look() {
            for (final element in find.byType(FocusStop).evaluate()) {
              final id = (element.widget as FocusStop).id;
              if (!id.startsWith(nuvioGroup)) continue;
              seen[id] = (element.renderObject! as RenderBox).size;
            }
          }

          Future<void> lookThrough(double by) async {
            look();
            final list = find.descendant(
              of: find.byType(ExtensionFormView),
              matching: find.byType(ListView),
            );
            for (var i = 0; i < 16; i++) {
              await tester.drag(list, Offset(0, by), warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 50));
              look();
            }
            await settle(tester);
          }

          await lookThrough(-150);
          await tester.tap(hubStop(nuvioSave));
          await settle(tester);
          expect(stage.saves, hasLength(1));
          await lookThrough(-150);
          expect(tester.takeException(), isNull);
          expect(
            seen.keys,
            containsAll([
              for (var place = 0; place < 5; place++) placeStop(place),
              nuvioDefaults,
              nuvioClose,
              nuvioAnyway,
              nuvioSave,
            ]),
          );
          if (!preset.isTv && !preset.isDesktopOs) {
            for (final MapEntry(key: stop, value: size) in seen.entries) {
              expect(size.height, greaterThanOrEqualTo(48), reason: stop);
              expect(size.width, greaterThanOrEqualTo(48), reason: stop);
            }
          }
        });
      }
    }
  });
}
