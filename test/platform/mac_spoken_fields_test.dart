/// The Mac's window keeps a hidden text from a screen reader
/// (`SpokenFields` in macos/Runner/MainFlutterWindow.swift), which Flutter's own
/// engine doesn't. It does so inside three methods of the engine, which no compiler
/// checks: where a later Flutter names them differently, the mend does nothing and
/// a password is read out again.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfTextField, NfTheme;
import 'package:path/path.dart' as p;
import 'package:sky_test/sky_test.dart';

void main() {
  final runner = File('macos/Runner/MainFlutterWindow.swift')
      .readAsStringSync();

  test('it is there before the window has its first field', () {
    final mend = runner.indexOf('SpokenFields.mend()');
    expect(mend, isNonNegative);
    expect(runner.indexOf('= FlutterViewController()'), greaterThan(mend));
  });

  test('this Flutter still has what it mends', () {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) fail('FLUTTER_ROOT is not set, and flutter test sets it');
    final source = p.join(
      root,
      'engine/src/flutter/shell/platform/darwin/macos/framework/Source',
    );
    if (!Directory(source).existsSync()) {
      markTestSkipped('this Flutter came without the source of its engine');
      return;
    }
    final input = File(p.join(source, 'FlutterTextInputPlugin.mm'))
        .readAsStringSync();
    final header = File(p.join(source, 'FlutterTextInputPlugin.h'))
        .readAsStringSync();

    expect(
      input,
      allOf(
        contains(
          '- (void)handleMethodCall:(FlutterMethodCall*)call '
          'result:(FlutterResult)result {',
        ),
        contains('- (void)updateTextAndSelection {'),
        contains('@"TextInput.setClient"'),
        contains('@"TextInput.clearClient"'),
        contains('@"obscureText"'),
      ),
      reason:
          'look at SpokenFields again: is it still needed, and does it work?',
    );
    expect(header, contains('FlutterTextField* client;'));
    // A native field takes the input by the setter that is wrapped.
    expect(
      File(p.join(source, 'FlutterTextInputSemanticsObject.mm'))
          .readAsStringSync(),
      contains('_plugin.client = self;'),
    );
    // The day the engine hides the text itself, the mend can go.
    final write = input.substring(
      input.indexOf('- (void)updateTextAndSelection {'),
    );
    expect(
      write.substring(0, write.indexOf('\n}')),
      isNot(contains('kSecureTextEntry')),
    );
  });

  testWidgets('a field that can hide its text says so with its eye open too, '
      'whatever its keyboard, and no other does', (tester) async {
    // As `SpokenFields.read` has it.
    bool canHide() =>
        tester.testTextInput.setClientArgs!['smartQuotesType'] == '0';
    bool hides() => tester.testTextInput.setClientArgs!['obscureText'] as bool;

    final controller = TextEditingController(text: 'made up');
    addTearDown(controller.dispose);
    Future<void> show(TextInputType? type, {required bool obscure}) async {
      await tester.pumpWidget(const SizedBox());
      await pumpNf(
        tester,
        Material(
          child: Center(
            child: NfTextField(
              controller: controller,
              keyboardType: type,
              obscure: obscure,
              revealLabel: obscure ? 'Show' : null,
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
        theme: NfTheme.build(device: DeviceClass.desktop),
      );
    }

    Future<void> press(Finder what) async {
      await tester.tap(what);
      await tester.pump();
    }

    for (final type in [
      null,
      TextInputType.visiblePassword,
      TextInputType.url,
      TextInputType.emailAddress,
      TextInputType.number,
    ]) {
      final why = '${type?.toJson()['name']}';
      await show(type, obscure: false);
      await press(find.byType(EditableText));
      expect(canHide(), isFalse, reason: '$why, an ordinary field');

      await show(type, obscure: true);
      await press(find.byType(EditableText));
      expect((hides(), canHide()), (true, true), reason: why);
      await press(find.byMaterialTooltip('Show'));
      expect((hides(), canHide()), (false, true), reason: '$why, eye open');

      // The eye first: the field never says then that it hides anything.
      await show(type, obscure: true);
      await press(find.byMaterialTooltip('Show'));
      await press(find.byType(EditableText));
      expect((hides(), canHide()), (false, true), reason: '$why, eye first');
    }
  });
}
