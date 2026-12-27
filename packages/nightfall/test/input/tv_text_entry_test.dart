import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/three_fields.dart';

/// A page whose one stop, `open`, has focus and asks the entry that
/// `TvTextEntry.of` finds for a line of text when OK goes down.
class _Opener extends StatelessWidget {
  const _Opener(this.results);

  final List<String?> results;

  @override
  Widget build(BuildContext context) => TestStop(
    'open',
    autofocus: true,
    onActivate: () async => results.add(
      await TvTextEntry.of(context).edit(
        context,
        initial: '',
        hint: 'URL',
        title: 'Stream URL',
        submitLabel: 'Play',
      ),
    ),
  );
}

void main() {
  testWidgets(
    'TV: a panel with the field focused and the keyboard asked for; submit returns the text',
    (tester) async {
      final results = <String?>[];
      await pumpNf(
        tester,
        _Opener(results),
        preset: FormFactorPreset.tv,
        theme: NfTheme.build(device: DeviceClass.tv),
      );
      tester.testTextInput.log.clear();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text('Stream URL'), findsOneWidget);
      expect(
        tester.testTextInput.log.map((c) => c.method),
        contains('TextInput.show'),
      );
      await tester.enterText(
        find.byType(EditableText),
        'http://host/video.mp4',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(results, ['http://host/video.mp4']);
      expectFocus('open');
    },
  );
  testWidgets('Back returns null and focus to the opener', (tester) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      _Opener(results),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(results, [null]);
    expectFocus('open');
  });
  testWidgets('a scope hands its own entry to descendants', (tester) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      TvTextEntryScope(entry: const _Fixed('abc'), child: _Opener(results)),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    expect(results, ['abc']);
  });
  testWidgets(
    'an NfTextField on TV with no entry of its own opens this panel',
    (tester) async {
      final c = TextEditingController();
      await pumpNf(
        tester,
        NfTextField(controller: c, autofocus: true, hint: 'URL'),
        preset: FormFactorPreset.tv,
        theme: NfTheme.build(device: DeviceClass.tv),
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'abc');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(c.text, 'abc');
    },
  );
  testWidgets('a hidden text is in no dump of the widgets', (tester) async {
    final code = 'made-up-' * 3;
    await pumpNf(
      tester,
      NfTextField(
        controller: TextEditingController(),
        autofocus: true,
        obscure: true,
      ),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, code);
    await tester.pump();
    final dump = tester.binding.rootElement!.toStringDeep();
    expect(dump.contains('_EntryText#'), isTrue, reason: 'the entry is in it');
    expect(dump.contains(code), isFalse, reason: 'the dump');
  });
  testWidgets('the field and the button carry semantics', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpNf(
      tester,
      const _Opener(<String?>[]),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(EditableText)),
      isSemantics(isTextField: true, isFocused: true),
    );
    expect(
      tester.getSemantics(find.text('Play')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    // The panel is a route of its own, and its title is its name: the one
    // heading that names the route (1C Ruling 158).
    expect(
      find.semantics.byPredicate((node) => node.flagsCollection.scopesRoute),
      findsOne,
    );
    expect(
      find.semantics.byPredicate(
        (node) =>
            node.flagsCollection.namesRoute &&
            node.flagsCollection.isHeader &&
            node.label == 'Stream URL',
      ),
      findsOne,
    );
    semantics.dispose();
  });
  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    for (final dir in TextDirection.values) {
      testWidgets(
        'golden: system IME entry, ${preset.name}, ${dir.name}; Reduce Motion opens it with a fade only',
        (tester) async {
          // No `loadNfFonts` here: test/flutter_test_config.dart has loaded the
          // fonts for every test of the package. `loadNfFonts` memoises a
          // Future that completed outside the test's fake-async zone, so
          // awaiting it in a test body leaves the test's next pump never
          // completing.
          await pumpNf(
            tester,
            const _Opener(<String?>[]),
            preset: preset,
            textDirection: dir,
            reduceMotion: true,
            theme: NfTheme.build(
              device: preset.isTv ? DeviceClass.tv : DeviceClass.phone,
            ),
          );
          await press(tester, 'O');
          final at = tester.getTopLeft(find.byType(EditableText));
          await tester.pump(const Duration(milliseconds: 60));
          // Overlays only fade under Reduce Motion: the field never moves
          // (1C-17 builds its motion from its own widgets, so a
          // SlideTransition count proves nothing; 1D Ruling 57).
          expect(tester.getTopLeft(find.byType(EditableText)), at);
          await tester.pumpAndSettle();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              'goldens/system_ime_entry_${preset.name}_${dir.name}.png',
            ),
          );
        },
        // A kit golden, made without kitGolden: this one opens an overlay.
        tags: ['nf-golden'],
        skip: skipGoldens,
      );
    }
  }

  // Beyond the brief: what its tests leave open, each read on its own.

  testWidgets('of answers the scope\'s entry, and the system entry where '
      'there is none; a widget that asked rebuilds for a new entry', (
    tester,
  ) async {
    const first = _Fixed('first');
    const second = _Fixed('second');
    final inside = <TvTextEntry>[];
    TvTextEntry? outside;
    // One widget, handed to every pump: only a change the scope reports can
    // rebuild it.
    final asker = Builder(
      builder: (c) {
        inside.add(TvTextEntry.of(c));
        return const SizedBox();
      },
    );
    Widget pumped(TvTextEntry entry) => Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          TvTextEntryScope(entry: entry, child: asker),
          Builder(
            builder: (c) {
              outside = TvTextEntry.of(c);
              return const SizedBox();
            },
          ),
        ],
      ),
    );

    await tester.pumpWidget(pumped(first));
    expect(inside, [same(first)]);
    expect(outside, isA<SystemImeEntry>());
    await tester.pumpWidget(pumped(first));
    expect(inside, [same(first)], reason: 'the same entry is not a change');
    await tester.pumpWidget(pumped(second));
    expect(inside, [same(first), same(second)]);
  });

  // The surface that holds the panel is the one `showNfAdaptive` picks for a
  // form: a sheet on a phone, a dialog on a tablet or a desktop, the TV's
  // panel. A tablet tells a form from a detail (a side sheet) and a menu (a
  // popover).
  for (final (preset, surface) in <(FormFactorPreset, Type)>[
    (FormFactorPreset.phonePortrait, NfSheetSurface),
    (FormFactorPreset.tabletLandscape, NfDialogSurface),
    (FormFactorPreset.desktop, NfDialogSurface),
    (FormFactorPreset.tv, NfTvPanelSurface),
  ]) {
    testWidgets('${preset.name}: the entry is a form, in a $surface; the field '
        'has focus and the keyboard is asked for', (tester) async {
      final results = <String?>[];
      await pumpNf(
        tester,
        _Opener(results),
        preset: preset,
        theme: NfTheme.build(device: preset.device),
      );
      tester.testTextInput.log.clear();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(surface), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      expect(
        tester.testTextInput.log.map((c) => c.method),
        contains('TextInput.show'),
      );
      expect(results, isEmpty);
    });
  }

  testWidgets('touch: the field has focus and the keyboard is asked for '
      'though no key showed focus', (tester) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      Center(
        child: Builder(
          builder: (context) => NfButton(
            label: 'Name it',
            onPressed: () async => results.add(
              await const SystemImeEntry().edit(
                context,
                initial: '',
                title: 'Name',
              ),
            ),
          ),
        ),
      ),
      theme: NfTheme.build(device: DeviceClass.phone),
    );
    tester.testTextInput.log.clear();
    await tester.tap(find.byType(NfButton));
    await tester.pumpAndSettle();
    final field = find.byType(EditableText);
    expect(find.byType(NfSheetSurface), findsOneWidget);
    expect(InputModality.of(tester.element(field)).focusVisible, isFalse);
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    expect(
      tester.testTextInput.log.map((c) => c.method),
      contains('TextInput.show'),
    );
  });

  testWidgets('the text it was given is in the field with the caret at its '
      'end, the hint is the field\'s, and what is edited goes back', (
    tester,
  ) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      _Page(
        results,
        (c) => const SystemImeEntry().edit(
          c,
          initial: 'http://host',
          hint: 'URL',
          title: 'Stream URL',
        ),
      ),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(
      [editable.controller.text, editable.controller.selection],
      ['http://host', const TextSelection.collapsed(offset: 11)],
    );
    // Drawn in the field, unseen while there is text in it.
    expect(
      find.descendant(of: find.byType(NfTextField), matching: find.text('URL')),
      findsOneWidget,
    );
    await tester.enterText(find.byType(EditableText), 'http://host/a');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(results, ['http://host/a']);
  });

  for (final preset in [FormFactorPreset.tv, FormFactorPreset.phonePortrait]) {
    testWidgets('${preset.name}: opened over a text the panel shows no '
        'selection handle under the caret', (tester) async {
      final results = <String?>[];
      await pumpNf(
        tester,
        _Page(
          results,
          (c) => const SystemImeEntry().edit(c, initial: 'http://host'),
        ),
        preset: preset,
        theme: NfTheme.build(device: preset.device),
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      final field = tester.state<EditableTextState>(find.byType(EditableText));
      expect(field.widget.focusNode.hasFocus, isTrue);
      expect(field.selectionOverlay?.handlesAreVisible ?? false, isFalse);
    });
  }

  testWidgets('an empty text is an answer too, and not a dismissal', (
    tester,
  ) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      _Opener(results),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(results, ['']);
  });

  testWidgets('with no title, hint or label the panel has the field and the '
      'localization\'s OK button', (tester) async {
    final results = <String?>[];
    final labels = <String>[];
    for (final locale in const [Locale('en', 'US'), Locale('es')]) {
      await pumpNf(
        tester,
        _Page(results, (c) => const SystemImeEntry().edit(c, initial: 'x')),
        preset: FormFactorPreset.tv,
        theme: NfTheme.build(device: DeviceClass.tv),
        locale: locale,
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      final panel = find.byType(NfTvPanelSurface);
      final texts = [
        for (final t in tester.widgetList<Text>(
          find.descendant(of: panel, matching: find.byType(Text)),
        ))
          t.data,
      ];
      final ok = MaterialLocalizations.of(tester.element(panel)).okButtonLabel;
      expect(texts, [ok], reason: locale.toString());
      labels.add(ok);
      await press(tester, 'B');
      await tester.pumpAndSettle();
    }
    expect(results, [null, null]);
    expect(labels.toSet(), hasLength(2), reason: 'the two languages differ');
  });

  testWidgets('the field is handled by remoteTextFieldKeys: Down leaves it for '
      'the button and Up comes back, OK on it asks for the keyboard again, and '
      'the button submits what was typed', (tester) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      _Opener(results),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('ime.field');
    await tester.enterText(find.byType(EditableText), 'abc');
    await press(tester, 'D');
    expectFocus('ime.submit');
    await press(tester, 'U');
    expectFocus('ime.field');
    tester.testTextInput.log.clear();
    await press(tester, 'O');
    expectFocus('ime.field');
    expect(
      tester.testTextInput.log.map((c) => c.method),
      contains('TextInput.show'),
    );
    expect(results, isEmpty, reason: 'OK on the field submits nothing');
    await press(tester, 'D O');
    await tester.pumpAndSettle();
    expect(results, ['abc']);
    expectFocus('open');
  });

  testWidgets('OK on the panel\'s own field opens no other entry, whatever '
      'scope is above', (tester) async {
    final other = _Recording();
    final results = <String?>[];
    await pumpNf(
      tester,
      _Page(results, (c) => const SystemImeEntry().edit(c, initial: 'x')),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
      // Above the navigator, so above the panel's route as well: a scope round
      // the home route alone would never be asked by the panel's field.
      around: (navigator) => TvTextEntryScope(entry: other, child: navigator),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(
      TvTextEntry.maybeOf(tester.element(find.byType(EditableText))),
      same(other),
      reason: 'the scope reaches the panel, so the field could ask it',
    );
    tester.testTextInput.log.clear();
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(other.calls, 0);
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    expect(
      tester.testTextInput.log.map((c) => c.method),
      contains('TextInput.show'),
    );
  });

  testWidgets('Esc and a tap on the scrim leave without a text, whatever was '
      'typed, and focus goes back', (tester) async {
    for (final (preset, leave) in <(FormFactorPreset, Future<void> Function())>[
      (
        FormFactorPreset.desktop,
        () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
      ),
      (
        FormFactorPreset.phonePortrait,
        // Above the sheet's top edge: the scrim.
        () => tester.tapAt(
          tester.getTopLeft(find.byType(NfSheetSurface)) +
              const Offset(20, -20),
        ),
      ),
    ]) {
      final results = <String?>[];
      await pumpNf(
        tester,
        _Opener(results),
        preset: preset,
        theme: NfTheme.build(device: preset.device),
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'abc');
      await leave();
      await tester.pumpAndSettle();
      expect(results, [null], reason: preset.name);
      expect(find.byType(EditableText), findsNothing, reason: preset.name);
      expectFocus('open');
    }
  });

  // 1D Ruling 62: an air mouse's click and a screen reader's tap put focus on
  // the field as they open the panel, but Flutter applies a focus request in a
  // microtask, so the panel would record the control that had focus before and
  // give focus back to that one. The field settles its focus first.
  for (final how in ['an air mouse click', 'a screen reader tap']) {
    for (final leave in ['Back', 'Done']) {
      testWidgets(
        'TV: $how on a field while another control has focus; after $leave '
        'focus is on the field',
        (tester) async {
          final semantics = tester.ensureSemantics();
          final text = TextEditingController();
          addTearDown(text.dispose);
          await pumpKit(
            tester,
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfButton(
                  label: 'Other',
                  onPressed: () {},
                  stopId: 'other',
                  autofocus: true,
                ),
                const SizedBox(height: 12),
                NfTextField(controller: text, stopId: 'f', label: 'Address'),
              ],
            ),
            preset: FormFactorPreset.tv,
          );
          await tester.pumpAndSettle();
          expectFocus('other');
          if (how == 'an air mouse click') {
            await tester.tap(
              find.byType(EditableText),
              kind: PointerDeviceKind.mouse,
            );
          } else {
            tester.semantics.tap(find.semantics.byLabel('Address'));
          }
          await tester.pumpAndSettle();
          expect(find.byType(NfTvPanelSurface), findsOneWidget);
          if (leave == 'Back') {
            await press(tester, 'B');
          } else {
            await tester.enterText(find.byType(EditableText).last, 'abc');
            await tester.testTextInput.receiveAction(TextInputAction.done);
          }
          await tester.pumpAndSettle();
          expect(find.byType(NfTvPanelSurface), findsNothing);
          expectFocus('f');
          expect(text.text, leave == 'Back' ? '' : 'abc');
          semantics.dispose();
        },
      );
    }
  }

  // 1D Ruling 60: the panel asks for the kind of text the field holds. A
  // password is hidden there as in the page, and an address or an email
  // address reaches the keyboard as typed, with autocorrect and suggestions off
  // (1C Ruling 71).
  testWidgets('an obscure text is asked for obscured: the panel\'s field hides '
      'it, and what is typed goes back as typed', (tester) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      _Page(
        results,
        (c) => const SystemImeEntry().edit(
          c,
          initial: 'secret',
          title: 'Password',
          obscure: true,
        ),
      ),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(
      [editable.obscureText, editable.autocorrect, editable.enableSuggestions],
      [true, false, false],
    );
    expect(editable.controller.text, 'secret');
    await tester.enterText(find.byType(EditableText), 'hunter2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(results, ['hunter2']);
  });

  testWidgets('a text that is not obscure is asked for as plain text: shown, '
      'with the keyboard\'s corrections as they come', (tester) async {
    final results = <String?>[];
    await pumpNf(
      tester,
      _Page(results, (c) => const SystemImeEntry().edit(c, initial: 'x')),
      preset: FormFactorPreset.tv,
      theme: NfTheme.build(device: DeviceClass.tv),
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(
      [
        editable.obscureText,
        editable.keyboardType,
        editable.autocorrect,
        editable.enableSuggestions,
      ],
      [false, TextInputType.text, true, true],
    );
  });

  for (final type in [
    TextInputType.url,
    TextInputType.emailAddress,
    TextInputType.visiblePassword,
  ]) {
    testWidgets('a ${type.toJson()['name']} text is asked for with that '
        'keyboard, as typed: autocorrect and suggestions are off', (
      tester,
    ) async {
      final results = <String?>[];
      await pumpNf(
        tester,
        _Page(
          results,
          (c) =>
              const SystemImeEntry().edit(c, initial: '', keyboardType: type),
        ),
        preset: FormFactorPreset.tv,
        theme: NfTheme.build(device: DeviceClass.tv),
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(
        [
          editable.keyboardType,
          editable.autocorrect,
          editable.enableSuggestions,
        ],
        [type, false, false],
      );
    });
  }

  // 1D Ruling 61: the panel's keyboard offers the page field's action, and Done
  // where the field has none.
  for (final (action, shown) in <(TextInputAction?, String)>[
    (null, 'TextInputAction.done'),
    (TextInputAction.done, 'TextInputAction.done'),
    (TextInputAction.search, 'TextInputAction.search'),
    (TextInputAction.go, 'TextInputAction.go'),
    (TextInputAction.send, 'TextInputAction.send'),
    (TextInputAction.next, 'TextInputAction.next'),
    (TextInputAction.previous, 'TextInputAction.previous'),
    (TextInputAction.none, 'TextInputAction.none'),
  ]) {
    testWidgets(
      'the panel\'s keyboard offers ${action?.name ?? 'done, where '
              'the field has no action'}',
      (tester) async {
        final results = <String?>[];
        await pumpNf(
          tester,
          _Page(
            results,
            (c) => const SystemImeEntry().edit(
              c,
              initial: '',
              textInputAction: action,
            ),
          ),
          preset: FormFactorPreset.tv,
          theme: NfTheme.build(device: DeviceClass.tv),
        );
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(_keyboardAction(tester), shown);
      },
    );
  }

  // A field on a TV with a keyboard type, an action or a hidden text hands them
  // to the system panel, and what the panel confirms is done as Flutter does it
  // for a field typed in place (1D Rulings 61 and 63): with focus back on the
  // field, a move of focus for next and previous, and then onSubmitted for every
  // action.
  testWidgets('TV: an obscured field is asked for in a panel that hides the '
      'text, and the text goes to the field', (tester) async {
    final c = TextEditingController(text: 'secret');
    await pumpKit(
      tester,
      threeFields(
        NfTextField(controller: c, stopId: 'b', autofocus: true, obscure: true),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    await press(tester, 'O');
    await tester.pumpAndSettle();
    final panelField = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(
      [panelField.obscureText, panelField.controller.text],
      [true, 'secret'],
    );
    await tester.enterText(find.byType(EditableText).last, 'hunter2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect([c.text, focusedStopId()], ['hunter2', 'b']);
  });

  testWidgets('TV: a field of web addresses is asked for in a panel with the '
      'url keyboard and no corrections', (tester) async {
    await pumpKit(
      tester,
      threeFields(
        NfTextField(
          controller: TextEditingController(),
          stopId: 'b',
          autofocus: true,
          keyboardType: TextInputType.url,
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    await press(tester, 'O');
    await tester.pumpAndSettle();
    final panelField = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(
      [
        panelField.keyboardType,
        panelField.autocorrect,
        panelField.enableSuggestions,
      ],
      [TextInputType.url, false, false],
    );
  });

  for (final confirm in ['the keyboard\'s action', 'the button']) {
    testWidgets('TV: a search field confirmed with $confirm is submitted with '
        'the text, and focus is back on the field as it is', (tester) async {
      final c = TextEditingController();
      final submitted = <(String, String?)>[];
      await pumpKit(
        tester,
        threeFields(
          NfTextField(
            controller: c,
            stopId: 'b',
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (text) => submitted.add((text, focusedStopId())),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_keyboardAction(tester), 'TextInputAction.search');
      await tester.enterText(find.byType(EditableText).last, 'batman');
      if (confirm == 'the button') {
        await press(tester, 'D O');
      } else {
        await tester.testTextInput.receiveAction(TextInputAction.search);
      }
      await tester.pumpAndSettle();
      expect(
        [c.text, submitted, focusedStopId()],
        [
          'batman',
          [('batman', 'b')],
          'b',
        ],
      );
    });
  }

  for (final (action, focus) in <(TextInputAction, String)>[
    (TextInputAction.next, 'c'),
    (TextInputAction.previous, 'a'),
  ]) {
    testWidgets('TV: a ${action.name} field confirmed in the panel moves focus '
        'on to $focus, and submits the text', (tester) async {
      final c = TextEditingController();
      final submitted = <String>[];
      await pumpKit(
        tester,
        threeFields(
          NfTextField(
            controller: c,
            stopId: 'b',
            autofocus: true,
            textInputAction: action,
            onSubmitted: submitted.add,
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_keyboardAction(tester), 'TextInputAction.${action.name}');
      await tester.enterText(find.byType(EditableText).last, 'abc');
      await tester.testTextInput.receiveAction(action);
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsNothing);
      expect(
        [c.text, submitted, focusedStopId()],
        [
          'abc',
          ['abc'],
          focus,
        ],
      );
    });
  }

  // onSubmitted runs once focus is back on the field, so that what it does with
  // focus is the last word. A handler that ran as the panel closed would find
  // focus put back on the field in the frame that follows, and lose.
  testWidgets('TV: a search field whose onSubmitted moves focus to another '
      'field leaves focus on that field', (tester) async {
    final last = FocusNode(debugLabel: 'c');
    addTearDown(last.dispose);
    await pumpKit(
      tester,
      threeFields(
        NfTextField(
          controller: TextEditingController(),
          stopId: 'b',
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => last.requestFocus(),
        ),
        last: last,
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'abc');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsNothing);
    expectFocus('c');
  });

  // Flutter moves focus for next and previous and then calls onSubmitted, so a
  // handler that moves focus has the last word over the move.
  for (final (action, moves, handlerFocuses)
      in <(TextInputAction, String, String)>[
        (TextInputAction.next, 'c', 'a'),
        (TextInputAction.previous, 'a', 'c'),
      ]) {
    testWidgets('TV: a ${action.name} field moves focus to $moves and then '
        'calls onSubmitted, whose move to $handlerFocuses wins', (
      tester,
    ) async {
      final nodes = {
        'a': FocusNode(debugLabel: 'a'),
        'c': FocusNode(debugLabel: 'c'),
      };
      addTearDown(() {
        for (final node in nodes.values) {
          node.dispose();
        }
      });
      await pumpKit(
        tester,
        threeFields(
          NfTextField(
            controller: TextEditingController(),
            stopId: 'b',
            autofocus: true,
            textInputAction: action,
            onSubmitted: (_) => nodes[handlerFocuses]!.requestFocus(),
          ),
          first: nodes['a'],
          last: nodes['c'],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'abc');
      await tester.testTextInput.receiveAction(action);
      await tester.pumpAndSettle();
      expectFocus(handlerFocuses);
    });
  }

  // The reference for 1D Ruling 63 is Flutter's own: the same field, typed in
  // place on a phone, with the same action. A TV's panel must call onSubmitted
  // as often, with the same text, and for next and previous land focus where
  // the in-place field does. After the other actions the in-place field has let
  // go of focus and the TV's has not: that part differs by design.
  for (final action in [
    TextInputAction.done,
    TextInputAction.go,
    TextInputAction.search,
    TextInputAction.send,
    TextInputAction.next,
    TextInputAction.previous,
    TextInputAction.none,
  ]) {
    testWidgets('TV: a ${action.name} field confirmed in the panel is '
        'submitted as it is typed in place on a phone', (tester) async {
      Future<(List<String>, String?)> confirm(FormFactorPreset preset) async {
        final submitted = <String>[];
        await pumpKit(
          tester,
          threeFields(
            NfTextField(
              controller: TextEditingController(),
              stopId: 'b',
              autofocus: true,
              textInputAction: action,
              onSubmitted: submitted.add,
            ),
          ),
          preset: preset,
        );
        await tester.pumpAndSettle();
        if (preset.isTv) {
          await press(tester, 'O');
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(EditableText).last, 'abc');
          if (action == TextInputAction.none) {
            // A keyboard with no action key has the button to confirm with.
            await press(tester, 'D O');
          } else {
            await tester.testTextInput.receiveAction(action);
          }
        } else {
          await tester.enterText(find.byType(EditableText).at(1), 'abc');
          await tester.testTextInput.receiveAction(action);
        }
        await tester.pumpAndSettle();
        return (submitted, focusedStopId());
      }

      final (inPlace, inPlaceFocus) = await confirm(
        FormFactorPreset.phonePortrait,
      );
      final (panel, panelFocus) = await confirm(FormFactorPreset.tv);
      expect(inPlace, ['abc'], reason: 'the reference: Flutter, in place');
      expect(panel, inPlace);
      if (action == TextInputAction.next ||
          action == TextInputAction.previous) {
        expect(panelFocus, inPlaceFocus);
      }
    });
  }

  testWidgets('TV: Back out of the panel submits nothing and moves nothing, '
      'whatever the field\'s action', (tester) async {
    for (final action in [
      TextInputAction.search,
      TextInputAction.next,
      TextInputAction.previous,
    ]) {
      final c = TextEditingController(text: 'abc');
      final submitted = <String>[];
      await pumpKit(
        tester,
        threeFields(
          NfTextField(
            controller: c,
            stopId: 'b',
            autofocus: true,
            textInputAction: action,
            onSubmitted: submitted.add,
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, 'xyz');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(find.byType(NfTvPanelSurface), findsNothing, reason: action.name);
      expect(
        [c.text, submitted, focusedStopId()],
        ['abc', <String>[], 'b'],
        reason: action.name,
      );
    }
  });

  testWidgets('TV: a field that opens a route of its own as its text is '
      'confirmed leaves focus in that route: next moves on only from the '
      'field', (tester) async {
    final c = TextEditingController();
    await pumpKit(
      tester,
      threeFields(
        Builder(
          builder: (context) => NfTextField(
            controller: c,
            stopId: 'b',
            autofocus: true,
            textInputAction: TextInputAction.next,
            onChanged: (_) => unawaited(
              showNfDialog<void>(
                context,
                title: 'Saved',
                builder: (_) => NfButton(
                  label: 'Dialog',
                  stopId: 'dialog',
                  autofocus: true,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pumpAndSettle();
    await press(tester, 'O');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'abc');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.byType(NfDialogSurface), findsOneWidget);
    expect([c.text, focusedStopId()], ['abc', 'dialog']);
  });

  // Under Reduce Motion an overlay only fades, with controllers of full
  // length (1C-17). The field's position is what tells: 1C-17 builds its
  // motion from its own widgets, so counting transitions proves nothing (1D
  // Ruling 57). The golden tests above read it too, and skip off ARM Linux.
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.tv,
  ]) {
    for (final dir in TextDirection.values) {
      testWidgets(
        'Reduce Motion: ${preset.name}, ${dir.name}: the field is where it '
        'ends from the first frame; without it the field moves in',
        (tester) async {
          Future<(Offset, Offset)> opening({required bool reduceMotion}) async {
            await pumpNf(
              tester,
              const _Opener(<String?>[]),
              preset: preset,
              textDirection: dir,
              reduceMotion: reduceMotion,
              theme: NfTheme.build(device: preset.device),
            );
            await press(tester, 'O');
            final at = tester.getTopLeft(find.byType(EditableText));
            await tester.pump(const Duration(milliseconds: 60));
            return (at, tester.getTopLeft(find.byType(EditableText)));
          }

          final (reducedAt, reducedLater) = await opening(reduceMotion: true);
          expect(reducedLater, reducedAt);
          final (movingAt, movingLater) = await opening(reduceMotion: false);
          expect(
            movingLater,
            isNot(movingAt),
            reason:
                'a control: with motion on, this reading sees the field move',
          );
        },
      );
    }
  }

  testWidgets('no overflow at 200 % text on a phone, with long words', (
    tester,
  ) async {
    final results = <String?>[];
    await pumpKit(
      tester,
      _Page(
        results,
        (c) => const SystemImeEntry().edit(
          c,
          initial: 'http://a-very-long-host-name.example/some/long/path.mp4',
          hint: 'A hint that is a good deal longer than the field is wide',
          title: 'The address of the stream that you want to play now',
          submitLabel: 'Play this stream from the address above right now',
        ),
      ),
      textScale: 2.0,
    );
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsOneWidget);
    expect(tester.takeException(), isNull);
    await press(tester, 'D O');
    await tester.pumpAndSettle();
    expect(results, [
      'http://a-very-long-host-name.example/some/long/path.mp4',
    ]);
  });
}

/// A page whose one stop, `open`, has focus and calls [ask] when OK goes down,
/// and notes what that completes with.
class _Page extends StatelessWidget {
  const _Page(this.results, this.ask);

  final List<String?> results;

  final Future<String?> Function(BuildContext context) ask;

  @override
  Widget build(BuildContext context) => TestStop(
    'open',
    autofocus: true,
    onActivate: () async => results.add(await ask(context)),
  );
}

class _Fixed implements TvTextEntry {
  const _Fixed(this.value);

  final String value;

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
  }) async => value;
}

/// An entry that notes that it was asked.
class _Recording implements TvTextEntry {
  int calls = 0;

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
    calls++;
    return null;
  }
}

/// The action the keyboard of the field that last asked for one offers, as the
/// engine was told it: `TextInputAction.done`, `TextInputAction.search` ...
String _keyboardAction(WidgetTester tester) {
  final call = tester.testTextInput.log.lastWhere(
    (call) => call.method == 'TextInput.setClient',
  );
  final configuration = (call.arguments as List<dynamic>)[1] as Map;
  return configuration['inputAction'] as String;
}
