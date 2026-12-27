// The form of an extension's own settings (plan 6D-3): each kind of setting and
// how it is stored, a save and one that fails, the ways out, what comes late,
// and a remote's way through it. Every extension in it is made up.
import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders;
import 'package:skystream/features/extensions/application/hub_controller.dart'
    show hubWorksProvider;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/presentation/extension_form.dart';
import 'package:skystream/features/extensions/presentation/extension_form_fields.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/app_golden.dart';
import '../../../support/page_names.dart' show expectLive;
import '../support/form_stage.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';

final AppLocalizationsEn _en = AppLocalizationsEn();

/// Chooses the option [at] of the choice at [stop], with a finger.
Future<void> _choose(WidgetTester tester, String stop, int at) async {
  await tapStop(tester, stop);
  await tapStop(tester, 'picker.$at');
}

/// Each way out of a form that a person has, but for "Close", with the form
/// factors it is on.
final Map<String, Future<void> Function(WidgetTester tester)> _waysOut = {
  'Close': (tester) => tester.tap(hubStop(closeStop)),
  'Back': (tester) => tester.binding.handlePopRoute(),
  'Esc': (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
  'a tap beside it': (tester) => tester.tapAt(const Offset(12, 12)),
  'a drag down': (tester) => tester.flingFrom(
    tester.getTopLeft(find.byType(ExtensionFormView)) + const Offset(150, -30),
    const Offset(0, 500),
    2500,
  ),
  "a remote's Back": (tester) => press(tester, 'B'),
};

const Map<FormFactorPreset, List<String>> _waysOn = {
  FormFactorPreset.phonePortrait: [
    'Close',
    'Back',
    'a tap beside it',
    'a drag down',
  ],
  FormFactorPreset.tabletPortrait: ['Close', 'Back', 'a tap beside it'],
  FormFactorPreset.desktop: ['Close', 'Esc', 'a tap beside it'],
  FormFactorPreset.tv: ['Close', "a remote's Back"],
};

void main() {
  setUpAll(loadAppTestFonts);

  group('is stored as it was before', () {
    Future<SkyStreamFormSave> saved(
      WidgetTester tester,
      FormStage stage,
      Future<void> Function() change,
    ) async {
      await openForm(tester, stage);
      await change();
      await tapStop(tester, saveStop);
      expect(formIsOpen, isFalse);
      return stage.saves.single;
    }

    testWidgets('a text', (tester) async {
      final stage = FormStage(wholeForm(fields: everyField));
      final save = await saved(
        tester,
        stage,
        () => typeIn(tester, 0, typedPlain),
      );
      expect(save.values.keys, ['user']);
      expect(save.values['user'] == typedPlain, isTrue);
      expect(save.address, isNull);
    });

    testWidgets('a hidden text', (tester) async {
      final stage = FormStage(
        wholeForm(fields: everyField),
        stored: const {'pass': storedHidden},
      );
      final save = await saved(
        tester,
        stage,
        () => typeIn(tester, 1, typedHidden),
      );
      expect(save.values.keys, ['pass']);
      expect(save.values['pass'] == typedHidden, isTrue);
    });

    testWidgets('a switch', (tester) async {
      final stage = FormStage(wholeForm(fields: [toggleField]));
      final save = await saved(
        tester,
        stage,
        () => tapStop(tester, fieldStop(0)),
      );
      expect(save.values, {'hd': 'true'});
    });

    testWidgets('a choice', (tester) async {
      final stage = FormStage(wholeForm(fields: [selectField]));
      final save = await saved(
        tester,
        stage,
        () => _choose(tester, fieldStop(0), 1),
      );
      expect(save.values, {'quality': '1080'});
    });

    testWidgets('an address, cut to its site', (tester) async {
      final stage = FormStage(wholeForm(fields: [urlField]));
      final save = await saved(
        tester,
        stage,
        () => typeIn(tester, 0, 'mirror.test/some/page?x=1'),
      );
      expect(save.values, {'mirror': 'https://mirror.test'});
    });

    testWidgets('a group of switches, in the order of its options', (
      tester,
    ) async {
      final stage = FormStage(wholeForm(fields: [groupField]));
      final save = await saved(
        tester,
        stage,
        () => tapStop(tester, fieldStop(0, 1)),
      );
      expect(save.values, {
        'audio': jsonEncode({'hi': true, 'en': true}),
      });
    });

    testWidgets("a provider's switch", (tester) async {
      final stage = FormStage(wholeForm(providers: twoProviders));
      final save = await saved(
        tester,
        stage,
        () => tapStop(tester, fieldStop(1)),
      );
      expect(save.values, {'${providerSwitch}shows': 'false'});
    });

    testWidgets('the website address, one of the list', (tester) async {
      final stage = FormStage(wholeForm(domains: twoAddresses));
      final save = await saved(
        tester,
        stage,
        () => _choose(tester, fieldStop(0), 2),
      );
      expect(save.values, isEmpty);
      expect(save.address, (url: 'https://third.test'));
    });

    testWidgets('the website address, a typed one, and an empty one is its '
        'own', (tester) async {
      final stage = FormStage(
        wholeForm(domains: twoAddresses),
        address: 'https://second.test',
      );
      final save = await saved(tester, stage, () async {
        // Its own, the two of the list, and then "Another address".
        await _choose(tester, fieldStop(0), 3);
        final typed = '${fieldStop(0)}.address';
        expectFocus(typed);
        await typeIn(tester, 0, 'fourth.test/a', stop: typed);
      });
      expect(save.address, (url: 'https://fourth.test'));

      final own = FormStage(
        wholeForm(domains: twoAddresses),
        address: 'https://second.test',
      );
      final second = await saved(tester, own, () async {
        await _choose(tester, fieldStop(0), 3);
        await typeIn(tester, 0, ' ', stop: '${fieldStop(0)}.address');
      });
      expect(second.address, (url: null));
    });

    testWidgets('several at once, and nothing that is as it was', (
      tester,
    ) async {
      final stage = FormStage(
        wholeForm(
          providers: twoProviders,
          fields: [textField, toggleField, selectField],
        ),
        stored: const {'user': 'before', 'quality': '1080'},
      );
      final save = await saved(tester, stage, () async {
        await tapStop(tester, fieldStop(0));
        await tapStop(tester, fieldStop(3));
        // Changed and put back.
        await typeIn(tester, 2, 'after');
        await typeIn(tester, 2, 'before');
        await _choose(tester, fieldStop(4), 0);
        await _choose(tester, fieldStop(4), 1);
      });
      expect(save.values, {'hd': 'true', '${providerSwitch}films': 'false'});
    });
  });

  group('shows', () {
    testWidgets('a stored choice that is offered no more as it is, and leaves '
        'it', (tester) async {
      final stage = FormStage(
        wholeForm(fields: [selectField, toggleField]),
        stored: const {'quality': '4k'},
      );
      await openForm(tester, stage);
      final row = hubStop(fieldStop(0));
      expect(textOf(tester, row), contains('4k'));
      await tapStop(tester, fieldStop(1));
      await tapStop(tester, saveStop);
      expect(stage.saves.single.values, {'hd': 'true'});
    });

    testWidgets('it on offer still once another was chosen, to go back to', (
      tester,
    ) async {
      final stage = FormStage(
        wholeForm(fields: [selectField, toggleField]),
        stored: const {'quality': '4k'},
      );
      await openForm(tester, stage);
      final row = hubStop(fieldStop(0));
      await _choose(tester, fieldStop(0), 1);
      expect(textOf(tester, row), contains('Full HD'));
      // After the three that it lists.
      await _choose(tester, fieldStop(0), 3);
      expect(textOf(tester, row), contains('4k'));
      await tapStop(tester, fieldStop(1));
      await tapStop(tester, saveStop);
      expect(stage.saves.single.values, {'hd': 'true'});
    });

    testWidgets('a stored address that is listed no more as it is', (
      tester,
    ) async {
      final stage = FormStage(
        wholeForm(domains: twoAddresses),
        address: 'https://gone.test',
      );
      await openForm(tester, stage);
      expect(
        textOf(tester, hubStop(fieldStop(0))),
        contains('https://gone.test'),
      );
    });

    testWidgets('of a stored address its site alone, in the row, in the picker '
        'and to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      final stage = FormStage(
        wholeForm(domains: twoAddresses),
        address:
            'https://me:$storedHidden@gone.test/$storedHidden'
            '?key=$storedHidden#$storedHidden',
      );
      await openForm(tester, stage);
      String shown() => [
        for (final text in tester.widgetList<RichText>(find.byType(RichText)))
          text.text.toPlainText(),
        spoken(tester),
      ].join('\n');
      expect(shown().contains('https://gone.test'), isTrue);
      expect(shown().contains('zq7731'), isFalse);
      await tapStop(tester, fieldStop(0));
      expect(hubStop('picker.3'), findsOneWidget);
      expect(shown().contains('zq7731'), isFalse);
      await tapStop(tester, 'picker.4');
      // To be typed anew: what was stored is not put into the field.
      expect(
        typedIn(tester, 0, stop: '${fieldStop(0)}.address').text,
        'https://gone.test',
      );
      expect(shown().contains('zq7731'), isFalse);
      handle.dispose();
    });

    testWidgets('that nothing can be set, once that is known', (tester) async {
      final stage = FormStage(firstPart());
      await openForm(tester, stage);
      expect(find.byType(FormStillRow), findsOneWidget);
      expect(find.text(_en.extFormNothing), findsNothing);
      stage.says(wholeForm());
      await settle(tester);
      expect(find.byType(FormStillRow), findsNothing);
      expect(find.text(_en.extFormNothing), findsOneWidget);
    });

    testWidgets("the manifest's part of one that is off, and what for", (
      tester,
    ) async {
      final stage = FormStage(
        firstPart(fields: [textField]),
        asksScript: false,
        isOff: true,
      );
      await openForm(tester, stage);
      expect(hubStop(fieldStop(0)), findsOneWidget);
      expect(find.text(_en.extFormSwitchOn), findsOneWidget);
      expect(find.byType(FormStillRow), findsNothing);
      expect(hubStop(againStop), findsNothing);
    });

    testWidgets('it for one that is on and does not run, never asks to switch '
        'that on, and can look again', (tester) async {
      final stage = FormStage(
        firstPart(fields: [textField]),
        asksScript: false,
      );
      await openForm(tester, stage);
      expect(hubStop(fieldStop(0)), findsOneWidget);
      expect(find.text(_en.extFormSwitchOn), findsNothing);
      final reason = find.text(_en.extFormMissing(_en.extFormNotRunning));
      expect(reason, findsOneWidget);
      expectLive(tester, reason);
      await tapStop(tester, againStop);
      expect((stage.asked, reason.evaluate().length), (2, 1));
      // By now it runs.
      stage.asksScript = true;
      await tapStop(tester, againStop);
      stage.says(wholeForm(fields: [textField, toggleField]));
      await settle(tester);
      expect(stage.asked, 3);
      expect(reason, findsNothing);
      expect(hubStop(againStop), findsNothing);
      expect(hubStop(fieldStop(1)), findsOneWidget);
    });

    testWidgets('it in a safe start too, and says that extensions are off', (
      tester,
    ) async {
      final stage = FormStage(
        firstPart(fields: [textField]),
        asksScript: false,
      );
      await openForm(tester, stage, decision: hubSafeStart);
      expect(hubStop(fieldStop(0)), findsOneWidget);
      expect(find.text(_en.extensionsOffThisLaunch), findsOneWidget);
      expect(hubStop(againStop), findsNothing);
    });

    testWidgets('a note while every provider is off, and saves that', (
      tester,
    ) async {
      final stage = FormStage(wholeForm(providers: twoProviders));
      await openForm(tester, stage);
      await tapStop(tester, fieldStop(0));
      expect(find.text(_en.extFormNoneOn), findsNothing);
      await tapStop(tester, fieldStop(1));
      expect(find.text(_en.extFormNoneOn), findsOneWidget);
      expectLive(tester, find.text(_en.extFormNoneOn));
      await tapStop(tester, saveStop);
      expect(stage.saves.single.values, hasLength(2));
    });
  });

  group('Save', () {
    testWidgets('that nothing was changed for writes nothing and closes', (
      tester,
    ) async {
      final stage = FormStage(wholeForm(fields: everyField));
      final hub = await openForm(tester, stage);
      await tapStop(tester, saveStop);
      expect(formIsOpen, isFalse);
      expect(stage.saves, isEmpty);
      expect(_works(tester), isEmpty);
      expect(hub.settings.looked, 1);
    });

    testWidgets('tells the row that it was done', (tester) async {
      final stage = FormStage(wholeForm(fields: [toggleField]));
      await openForm(tester, stage);
      await tapStop(tester, fieldStop(0));
      await tapStop(tester, saveStop);
      expect(_works(tester), {
        formId: const HubWorkDone(action: HubAction.save),
      });
    });

    testWidgets('that fails keeps every field, with the reason over the '
        'buttons, and works at the next press', (tester) async {
      final stage = FormStage(
        wholeForm(providers: twoProviders, fields: [textField, hiddenField]),
      )..fails = StateError('no such luck $typedHidden');
      final hub = await openForm(tester, stage);
      await tapStop(tester, fieldStop(0));
      await typeIn(tester, 2, typedPlain);
      await typeIn(tester, 3, typedHidden);
      await tapStop(tester, saveStop);
      expect(formIsOpen, isTrue);
      expect(typedIn(tester, 2).text == typedPlain, isTrue);
      expect(typedIn(tester, 3).text == typedHidden, isTrue);
      final reason = find.text(_en.extFormNotSaved);
      expectLive(tester, reason);
      expect(
        tester.getBottomLeft(reason).dy,
        lessThan(tester.getTopLeft(hubStop(saveStop)).dy),
      );
      expect(_works(tester), isEmpty);
      expect(hub.log.where((line) => line.contains('zq7731')), isEmpty);
      expect(hub.log.where((line) => line.contains('StateError')), isNotEmpty);

      stage
        ..fails = null
        ..holds = Completer();
      await tester.tap(hubStop(saveStop));
      await tester.pump();
      expect(reason, findsNothing);
      // Twice is once, and nobody leaves in the middle of it.
      await tester.tap(hubStop(saveStop), warnIfMissed: false);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(formIsOpen, isTrue);
      expect(find.text(_en.extFormDiscardTitle), findsNothing);
      stage.holds!.complete();
      await settle(tester);
      expect(formIsOpen, isFalse);
      // The same once more, which says no value where it isn't.
      final [first, second] = stage.saves;
      expect(first.values.keys.toSet(), {
        '${providerSwitch}films',
        'user',
        'pass',
      });
      expect(second.values.keys, first.values.keys);
      expect(
        first.values.keys.every(
          (key) => second.values[key] == first.values[key],
        ),
        isTrue,
      );
    });

    testWidgets(
      'asks the script of a form that closes no more, and of one that '
      'stays open again',
      (tester) async {
        final stage = FormStage(wholeForm(fields: [toggleField]));
        stage
          ..readsAnew = true
          ..fails = StateError('no');
        await openForm(tester, stage);
        await tapStop(tester, fieldStop(0));
        await tapStop(tester, saveStop);
        expect(formIsOpen, isTrue);
        // It hears again what is said of its settings.
        stage.says(wholeForm(fields: [toggleField, textField]));
        await settle(tester);
        expect(hubStop(fieldStop(1)), findsOneWidget);
        stage.fails = null;
        await tapStop(tester, saveStop);
        expect(formIsOpen, isFalse);
        expect(stage.asked, 1);
      },
    );

    testWidgets('goes to the first field that can not be saved, however far '
        'it is, and says why under it', (tester) async {
      final stage = FormStage(
        wholeForm(
          fields: [
            urlField,
            for (var i = 0; i < 30; i++)
              SkyStreamField(
                key: 'on$i',
                title: 'Switch $i',
                type: SkyStreamSettingType.toggle,
              ),
            const SkyStreamField(
              key: 'other',
              title: 'Other mirror',
              type: SkyStreamSettingType.url,
            ),
          ],
        ),
      );
      await openForm(tester, stage);
      await typeIn(tester, 0, 'not an address');
      final list = find.descendant(
        of: find.byType(ExtensionFormView),
        matching: find.byType(ListView),
      );
      await tester.fling(list, const Offset(0, -4000), 4000);
      await settle(tester);
      await tester.fling(list, const Offset(0, -4000), 4000);
      await settle(tester);
      await typeIn(tester, 31, 'nor is this');
      await tapStop(tester, saveStop);
      expect(stage.saves, isEmpty);
      expectFocus(fieldStop(0));
      expect(find.text(_en.extFaultNoAddress).hitTestable(), findsOneWidget);

      // What is typed next is given the benefit of the doubt.
      await typeIn(tester, 0, 'mirror.test');
      await settle(tester);
      expect(find.text(_en.extFaultNoAddress).hitTestable(), findsNothing);
    });

    testWidgets('says why a typed website address can not be saved', (
      tester,
    ) async {
      final stage = FormStage(wholeForm(domains: twoAddresses));
      await openForm(tester, stage);
      await _choose(tester, fieldStop(0), 3);
      await typeIn(tester, 0, 'ftp://x', stop: '${fieldStop(0)}.address');
      await tapStop(tester, saveStop);
      expect(stage.saves, isEmpty);
      expect(find.text(_en.extFaultNoAddress), findsOneWidget);
      expectFocus('${fieldStop(0)}.address');
    });
  });

  group('leaving', () {
    for (final MapEntry(key: preset, value: ways) in _waysOn.entries) {
      for (final way in ways) {
        testWidgets('by $way on a ${preset.name} asks when something was '
            'changed, and only then', (tester) async {
          final out = _waysOut[way]!;
          final stage = FormStage(wholeForm(fields: [toggleField, textField]));
          await openForm(tester, stage, preset: preset);
          await out(tester);
          await settle(tester);
          expect(formIsOpen, isFalse, reason: 'nothing was changed');
          expect(find.text(_en.extFormDiscardTitle), findsNothing);

          await openForm(tester, stage, preset: preset);
          if (preset.isTv) {
            await press(tester, 'O');
          } else {
            await tapStop(tester, fieldStop(0));
          }
          await settle(tester);
          await out(tester);
          await settle(tester);
          expect(find.text(_en.extFormDiscardTitle), findsOneWidget);
          expectFocus('confirm.cancel');
          await tapStop(tester, 'confirm.cancel');
          expect(formIsOpen, isTrue);
          expect(find.text(_en.extFormDiscardTitle), findsNothing);

          await out(tester);
          await settle(tester);
          await tapStop(tester, 'confirm.ok');
          expect(formIsOpen, isFalse);
          expect(stage.saves, isEmpty);
        });
      }
    }

    testWidgets('asks nothing once the change was put back', (tester) async {
      final stage = FormStage(
        wholeForm(fields: [textField]),
        stored: const {'user': 'before'},
      );
      await openForm(tester, stage);
      await typeIn(tester, 0, 'after');
      await typeIn(tester, 0, 'before');
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(formIsOpen, isFalse);
    });
  });

  group("the script's part", () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      testWidgets('comes under what stands and moves nothing, on a '
          '${preset.name}', (tester) async {
        final stage = FormStage(
          firstPart(fields: [textField, toggleField]),
          stored: const {'user': 'before'},
        );
        await openForm(tester, stage, preset: preset);
        expect(find.byType(FormStillRow), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: hubStop(fieldStop(0)),
            matching: find.byType(EditableText),
          ),
        );
        await typeIn(tester, 0, typedPlain);
        await settle(tester);
        expectFocus(fieldStop(0));
        final before = [
          for (final stop in [fieldStop(0), fieldStop(1), saveStop])
            tester.getRect(hubStop(stop)),
        ];
        stage.says(
          wholeForm(
            providers: twoProviders,
            // The first is said anew, as another kind and with a value.
            fields: [
              const SkyStreamField(
                key: 'user',
                title: 'Another title',
                type: SkyStreamSettingType.toggle,
                defaultValue: 'true',
              ),
              toggleField,
              selectField,
            ],
          ),
        );
        await settle(tester);
        expect(find.byType(FormStillRow), findsNothing);
        expect([
          for (final stop in [fieldStop(0), fieldStop(1), saveStop])
            tester.getRect(hubStop(stop)),
        ], before);
        expect(typedIn(tester, 0).text == typedPlain, isTrue);
        expectFocus(fieldStop(0));
        // The choice first, under the settings' caption, then the providers.
        expect(
          tester.getTopLeft(hubStop(fieldStop(2))).dy,
          greaterThan(before[1].top),
        );
        expect(
          tester.getTopLeft(hubStop(fieldStop(3))).dy,
          greaterThan(tester.getTopLeft(hubStop(fieldStop(2))).dy),
        );
        await tapStop(tester, saveStop);
        expect(stage.saves.single.values.keys, ['user']);
      });
    }

    testWidgets('that does not come leaves its reason and "Try again", which '
        'asks for it alone', (tester) async {
      final part = firstPart(fields: [textField]);
      final stage = FormStage(part);
      await openForm(tester, stage, preset: FormFactorPreset.tv);
      expectFocus(fieldStop(0));
      stage.says(
        part.withFault(ExtensionTimedOut(formId, const Duration(seconds: 20))),
      );
      await settle(tester);
      expectFocus(fieldStop(0));
      expect(find.byType(FormStillRow), findsNothing);
      expect(
        find.text(_en.extFormMissing(_en.extensionFailedTimeout)),
        findsOneWidget,
      );
      await press(tester, 'D');
      await settle(tester);
      expectFocus(againStop);
      await press(tester, 'O');
      await tester.pump(const Duration(milliseconds: 100));
      expect(stage.asked, 2);
      expectFocus(againStop);
      expect(
        tester
            .widget<NfButton>(
              find.ancestor(
                of: hubStop(againStop),
                matching: find.byType(NfButton),
              ),
            )
            .busy,
        isTrue,
      );
      stage.says(wholeForm(fields: [textField, toggleField]));
      await settle(tester);
      expect(hubStop(againStop), findsNothing);
      expectFocus(fieldStop(1));
    });

    testWidgets('that fails again leaves the button, for a third time', (
      tester,
    ) async {
      final part = firstPart(fields: [textField]);
      final failed = part.withFault(ExtensionTooLarge(formId, 900, 300));
      final stage = FormStage(part);
      await openForm(tester, stage);
      stage.says(failed);
      await settle(tester);
      for (var asked = 2; asked < 4; asked++) {
        await tester.tap(hubStop(againStop));
        await tester.pump();
        await tester.pump();
        expect(stage.asked, asked);
        stage.says(failed);
        await settle(tester);
      }
      expect(hubStop(againStop), findsOneWidget);
    });

    testWidgets('of one that hung twice says when it gets another try, and '
        'offers none', (tester) async {
      final part = firstPart(fields: [textField]);
      final stage = FormStage(part, isLeftAlone: true);
      await openForm(tester, stage);
      stage.says(
        part.withFault(ExtensionTimedOut(formId, const Duration(seconds: 20))),
      );
      await settle(tester);
      expect(find.text(_en.extFormMissing(_en.extFaultHung)), findsOneWidget);
      expect(hubStop(againStop), findsNothing);
    });

    testWidgets('has a remote wait at Close, and leaves it there when there '
        'is nothing to set', (tester) async {
      final stage = FormStage(firstPart());
      await openForm(tester, stage, preset: FormFactorPreset.tv);
      expectFocus(closeStop);
      stage.says(wholeForm());
      await settle(tester);
      expect(find.text(_en.extFormNothing), findsOneWidget);
      expectFocus(closeStop);
    });

    testWidgets('that does not come takes a remote to "Retry" where nothing '
        'else is there', (tester) async {
      final stage = FormStage(firstPart());
      await openForm(tester, stage, preset: FormFactorPreset.tv);
      stage.says(firstPart().withFault(ExtensionTooLarge(formId, 900, 300)));
      await settle(tester);
      expectFocus(againStop);
      await press(tester, 'O');
      expect(stage.asked, 2);
      stage.says(wholeForm(fields: [textField]));
      await settle(tester);
      expectFocus(fieldStop(0));
    });

    testWidgets('that does not come leaves a remote where somebody took it', (
      tester,
    ) async {
      final stage = FormStage(firstPart());
      await openForm(tester, stage, preset: FormFactorPreset.tv);
      await press(tester, 'R');
      expectFocus(saveStop);
      stage.says(firstPart().withFault(ExtensionTooLarge(formId, 900, 300)));
      await settle(tester);
      expectFocus(saveStop);
    });

    testWidgets('and all else is missing when the database is shut', (
      tester,
    ) async {
      final stage = FormStage(null);
      await openForm(tester, stage);
      stage.breaks();
      await settle(tester);
      expect(find.text(_en.catalogErrorUnexpected), findsOneWidget);
      await tester.tap(hubStop(againStop));
      await tester.pump();
      stage.says(wholeForm(fields: [toggleField]));
      await settle(tester);
      expect(hubStop(fieldStop(0)), findsOneWidget);
    });
  });

  group('what is typed', () {
    testWidgets('stays as the phone is turned and as the window grows, with '
        'the focus', (tester) async {
      final stage = FormStage(wholeForm(fields: everyField));
      await openForm(tester, stage);
      await tester.tap(
        find.descendant(
          of: hubStop(fieldStop(0)),
          matching: find.byType(EditableText),
        ),
      );
      await typeIn(tester, 0, typedPlain);
      for (final size in const [
        Size(844, 390),
        Size(834, 1194),
        Size(1194, 834),
        Size(390, 844),
      ]) {
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$size');
        expect(typedIn(tester, 0).text == typedPlain, isTrue, reason: '$size');
        expectFocus(fieldStop(0));
      }
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(_en.extFormDiscardTitle), findsOneWidget);
    });

    for (final (preset, keyboard) in [
      (FormFactorPreset.phonePortrait, 336.0),
      (FormFactorPreset.phoneLandscape, 200.0),
    ]) {
      testWidgets('is never under the keyboard of a ${preset.name}, nor is '
          'what is wrong with it', (tester) async {
        final stage = FormStage(
          wholeForm(
            fields: [
              for (var i = 0; i < 5; i++)
                SkyStreamField(
                  key: 'on$i',
                  title: 'Switch $i',
                  type: SkyStreamSettingType.toggle,
                ),
              urlField,
            ],
          ),
        );
        await openForm(tester, stage, preset: preset);
        final view = FocusEngine.of(
          tester.element(find.byType(ExtensionFormView)),
        );
        final field = hubStop(fieldStop(5));
        await tester.scrollUntilVisible(
          field,
          60,
          scrollable: find
              .descendant(
                of: find.byType(ExtensionFormView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        view.focusStop(
          FocusMemory.routeKeyOf(
            tester.element(find.byType(ExtensionFormView)),
          ),
          fieldStop(5),
        );
        await tester.pump();
        await typeIn(tester, 5, 'no address');
        void open(double height) => tester.view.viewInsets = FakeViewPadding(
          bottom: height * tester.view.devicePixelRatio,
        );
        open(keyboard);
        addTearDown(tester.view.resetViewInsets);
        await settle(tester);
        final top = preset.logicalSize.height - keyboard;
        expect(tester.getRect(field).bottom, lessThanOrEqualTo(top));
        expect(tester.getRect(field).top, greaterThanOrEqualTo(0));

        // Save: from under the keyboard, or once it has gone.
        open(0);
        await settle(tester);
        await tester.scrollUntilVisible(
          hubStop(saveStop),
          60,
          scrollable: find
              .descendant(
                of: find.byType(ExtensionFormView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tapStop(tester, saveStop);
        expectFocus(fieldStop(5));
        open(keyboard);
        await settle(tester);
        final why = tester.getRect(find.text(_en.extFaultNoAddress));
        expect(why.bottom, lessThanOrEqualTo(top));
        expect(tester.getRect(field).top, greaterThanOrEqualTo(0));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('is hidden where it is a password, until the eye is pressed, '
        'and nobody reads it out', (tester) async {
      final handle = tester.ensureSemantics();
      final stage = FormStage(
        wholeForm(fields: [textField, hiddenField]),
        stored: const {'pass': storedHidden},
      );
      final hub = await openForm(tester, stage);
      EditableText field() => tester.widget<EditableText>(
        find.descendant(
          of: hubStop(fieldStop(1)),
          matching: find.byType(EditableText),
        ),
      );
      expect(field().obscureText, isTrue);
      for (final place in [0, 1]) {
        final typed = tester.widget<EditableText>(
          find.descendant(
            of: hubStop(fieldStop(place)),
            matching: find.byType(EditableText),
          ),
        );
        expect(typed.autocorrect, isFalse);
        expect(typed.enableSuggestions, isFalse);
      }
      expect(spoken(tester).contains(storedHidden), isFalse);
      expect(spoken(tester), contains('Account code'));

      await typeIn(tester, 1, typedHidden);
      expect(spoken(tester).contains(typedHidden), isFalse);
      await tester.tap(find.bySemanticsLabel(_en.accountShowPassword));
      await tester.pump();
      expect(field().obscureText, isFalse);

      // It is in no stop, no text of the screen's own and no log.
      final stops = [
        for (final element in find.byType(FocusStop).evaluate())
          (element.widget as FocusStop).id,
      ];
      expect(stops.where((stop) => stop.contains('zq7731')), isEmpty);
      expect(stops.where((stop) => stop.contains('pass')), isEmpty);
      await tapStop(tester, saveStop);
      expect(hub.log.where((line) => line.contains('zq7731')), isEmpty);
      expect('${stage.saves}'.contains('zq7731'), isFalse);
      handle.dispose();
    });
  });

  testWidgets('of a hundred settings builds what is in sight', (tester) async {
    final stage = FormStage(
      wholeForm(
        fields: [
          for (var i = 0; i < 100; i++)
            SkyStreamField(
              key: 'on$i',
              title: 'Setting $i',
              type: i.isEven
                  ? SkyStreamSettingType.toggle
                  : SkyStreamSettingType.text,
            ),
        ],
      ),
    );
    await openForm(tester, stage);
    int rows() => find
        .byWidgetPredicate((widget) {
          return widget is FocusStop && widget.id.contains('.field-');
        }, skipOffstage: false)
        .evaluate()
        .length;
    expect(rows(), inInclusiveRange(5, 30));
    await tapStop(tester, fieldStop(0));
    await tapStop(tester, saveStop);
    expect(stage.saves.single.values, {'on0': 'true'});
  });

  group('with a remote', () {
    testWidgets('goes from its first row through each to its buttons and back, '
        'and gives the focus back', (tester) async {
      final stage = FormStage(
        wholeForm(providers: twoProviders, fields: everyField),
      );
      await openForm(tester, stage, preset: FormFactorPreset.tv);
      final down = [
        for (var place = 0; place < 7; place++) ...[
          fieldStop(place),
          // The eye of the hidden one.
          if (place == 3) '${fieldStop(place)}.reveal',
        ],
        fieldStop(7, 0),
        fieldStop(7, 1),
      ];
      expectFocus(down.first);
      for (final stop in down.skip(1)) {
        await press(tester, 'D');
        await settle(tester);
        expectFocus(stop);
      }
      await press(tester, 'D');
      await settle(tester);
      expectFocus(saveStop);
      await press(tester, 'L');
      await settle(tester);
      expectFocus(closeStop);
      for (final stop in down.reversed) {
        await press(tester, 'U');
        await settle(tester);
        expectFocus(stop);
      }
      // The caption over the first row comes back into sight with it.
      expect(find.text(_en.extFormProviders).hitTestable(), findsOneWidget);
      await press(tester, 'B');
      await settle(tester);
      expect(formIsOpen, isFalse);
      expectFocus(openerStop);
    });

    testWidgets('switches, chooses and saves', (tester) async {
      final stage = FormStage(wholeForm(fields: [toggleField, selectField]));
      await openForm(tester, stage, preset: FormFactorPreset.tv);
      await press(tester, 'O');
      await settle(tester);
      await press(tester, 'D');
      await settle(tester);
      await press(tester, 'O');
      await settle(tester);
      expectFocus('picker.0');
      await press(tester, 'D');
      await press(tester, 'O');
      await settle(tester);
      expectFocus(fieldStop(1));
      await press(tester, 'D');
      await settle(tester);
      expectFocus(saveStop);
      await press(tester, 'O');
      await settle(tester);
      expect(stage.saves.single.values, {'hd': 'true', 'quality': '1080'});
      expectFocus(openerStop);
    });
  });

  testWidgets("on a page from right to left an author's sentences end where "
      'they do by themselves', (tester) async {
    const quality = SkyStreamField(
      key: 'quality',
      title: 'Quality',
      type: SkyStreamSettingType.select,
      description: 'The best one that it finds.',
      defaultValue: 'auto',
      options: [
        SkyStreamSettingOption(
          label: 'Automatic',
          value: 'auto',
          description: 'By the speed of the link.',
        ),
      ],
    );
    const audio = SkyStreamField(
      key: 'audio',
      title: 'Audio',
      type: SkyStreamSettingType.toggleGroup,
      options: [
        SkyStreamSettingOption(
          label: 'Hindi',
          value: 'hi',
          description: 'Where there is any.',
        ),
      ],
    );
    await openForm(
      tester,
      FormStage(wholeForm(fields: const [toggleField, quality, audio])),
      locale: const Locale('ar'),
    );
    expect(find.text('\u2068Leaves out what is worse.\u2069'), findsOneWidget);
    expect(find.text('\u2068Where there is any.\u2069'), findsOneWidget);
    await tapStop(tester, fieldStop(1));
    expect(find.text('\u2068By the speed of the link.\u2069'), findsOneWidget);
    expect(
      find.text('\u2068The best one that it finds.\u2069'),
      findsOneWidget,
    );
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
          final stage = FormStage(
            wholeForm(providers: twoProviders, fields: everyField),
          )..fails = StateError('no');
          await openForm(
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
              if (!id.startsWith(formGroup)) continue;
              seen[id] = (element.renderObject! as RenderBox).size;
            }
          }

          look();
          final list = find.descendant(
            of: find.byType(ExtensionFormView),
            matching: find.byType(ListView),
          );
          for (var i = 0; i < 12; i++) {
            await tester.drag(list, const Offset(0, -150), warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 50));
            look();
          }
          await settle(tester);
          expect(tester.takeException(), isNull);
          expect(
            seen.keys,
            containsAll([
              for (var place = 0; place < 7; place++) fieldStop(place),
              fieldStop(7, 1),
              closeStop,
              saveStop,
            ]),
          );
          // Under a finger; a mouse has the kit's own size.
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

  testWidgets('a save that fails on a phone on its side says why where the '
      'person is, though the buttons go to the end of a long list', (
    tester,
  ) async {
    final stage = FormStage(
      wholeForm(providers: twoProviders, fields: everyField),
    )..fails = StateError('no');
    await openForm(tester, stage, preset: FormFactorPreset.phoneLandscape);
    await tapStop(tester, fieldStop(0));
    await tester.tap(hubStop(saveStop));
    await settle(tester);
    expect(stage.saves, hasLength(1));
    expect(find.text(_en.extFormNotSaved).hitTestable(), findsOneWidget);
    expect(hubStop(saveStop).hitTestable(), findsOneWidget);
  });

  group('looks', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('as in the pictures, on a ${preset.name}', (tester) async {
        await openForm(
          tester,
          FormStage(
            wholeForm(providers: twoProviders, fields: everyField),
            stored: const {'user': 'made-up', 'pass': storedHidden},
          ),
          preset: preset,
        );
        await takePicture(tester, 'form_${preset.name}');
        final part = firstPart(fields: [toggleField, selectField]);
        final late = FormStage(part);
        await openForm(tester, late, preset: preset);
        await takePicture(tester, 'form_${preset.name}_still');
        late
          ..says(
            part.withFault(
              ExtensionTimedOut(formId, const Duration(seconds: 20)),
            ),
          )
          ..fails = StateError('no');
        await settle(tester);
        if (preset.isTv) {
          await press(tester, 'O');
        } else {
          await tapStop(tester, fieldStop(0));
        }
        await tester.tap(hubStop(saveStop), warnIfMissed: false);
        await settle(tester);
        await takePicture(tester, 'form_${preset.name}_failed');
        expect(tester.takeException(), isNull);
      });
    }
  });

  test('how many of its providers are off is said of those it has', () {
    SkyStreamRegistered registered(List<String?>? ids) => SkyStreamRegistered(
      plugin: formId,
      name: 'Made-up site',
      registration: 1,
      providers: ids == null
          ? null
          : [
              for (final id in ids)
                SkyStreamServed(namespace: 'site.$id', name: '$id', subId: id),
            ],
    );
    ({int off, int all})? of(Set<String>? off, List<String?>? ids) =>
        providersOffOf(
          formId,
          view: SearchableProviders(const [], switchedOff: {formId: ?off}),
          registered: [registered(ids)],
        );
    expect(of({'a', 'gone'}, ['a', 'b', 'c']), (off: 1, all: 3));
    expect(of({'gone'}, ['a', 'b']), isNull);
    expect(of(null, ['a', 'b']), isNull);
    expect(of({'a'}, null), isNull);
    expect(providersOffOf(formId, view: null, registered: const []), isNull);
    expect(_en.extFormProvidersOff(2, 5), '2 of 5 providers are off');
  });
}

/// What the hub knows of each extension's work.
Map<Object, HubWork> _works(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .read(hubWorksProvider(formId.system));
