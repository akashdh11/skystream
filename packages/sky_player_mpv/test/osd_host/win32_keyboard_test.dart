import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/ffi/win32_keyboard.dart';
import 'package:sky_player_mpv/src/osd_host/accent_joiner.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'inputs.dart';

/// Asks the real Windows. What it has to answer is from its layouts in
/// Unicode's CLDR 42, and the numbers are the layouts' names in Windows.
void main() {
  group(
    'Windows',
    skip: Platform.isWindows ? false : 'It has the keyboards.',
    () {
      for (final (layout, number, accents, typed) in const [
        ('US', '00000409', '', "It's"),
        ('US International', '00020409', '\'"`^~', '\'e"u`a^o~n'),
        ('German', '00000407', '´`^', '´e`a^oWe´re'),
        ('French', '0000040C', '^¨`~', '^e¨i`u~n'),
        ('Spanish', '0000040A', '´`^¨~', '´a¨u´I~n'),
        ('Greek', '00000408', '΄¨΅', '΄α¨ι΅υ΄Ω'),
        ('Czech', '00000405', '´`^¨ˇ˘˙˝¸˛°', '´rˇs°u´S˛e'),
      ]) {
        test(
          'its dead keys are known, and typing with them gives what it gives '
          'elsewhere: $layout',
          () {
            _onLayout(number, (layout) {
              expect(Win32Keyboard.read(layout).accents, {
                ...accents.split(''),
              });
              expect(_joined(accents, typed), _type(layout, typed));
            });
          },
        );
      }

      for (final (layout, number, texts) in const [
        ('US', '00000409', <String>{}),
        ('Hindi', '00000439', {'्र', 'र्', 'ज्ञ', 'त्र', 'क्ष', 'श्र'}),
        ('Kannada', '0000044B', {'್ರ', 'ರ್', 'ಜ್ಞ', 'ತ್ರ', 'ಕ್ಷ', 'ಶ್ರ'}),
        (
          'Arabic (101)',
          '00000401',
          {'\u0644\u0627', '\u0644\u0625', '\u0644\u0623', '\u0644\u0622'},
        ),
      ]) {
        test('the keys that type several characters are known: $layout', () {
          final read = _onLayout(number, Win32Keyboard.read);
          expect({for (final (text, _) in read.clusters) text}, texts);
        });
      }

      test('each of them has its key and its modifiers', () {
        final hindi = _onLayout('00000439', Win32Keyboard.read).clusters;
        // Shift+6.
        expect(hindi.singleWhere((cluster) => cluster.$1 == 'त्र').$2, [
          0x36,
          0x10,
        ]);
        // W types و there, and Shift+W types it twice. Without Shift it is one.
        final kurdish = _onLayout('00000492', Win32Keyboard.read).clusters;
        expect(kurdish.map((cluster) => cluster.$2), [
          [0x57, 0x10],
        ]);
      });

      for (final (layout, number, places) in const [
        ('Russian', '00000419', {'а': 'f', 'А': 'F', 'м': 'v', 'х': '['}),
        ('Macedonian', '0000042F', {'т': 't', 'в': 'v', 'В': 'V', 'н': 'n'}),
        ('Bulgarian', '00030402', {'ш': 't', 'э': 'v', 'х': 'n', 'ц': '['}),
        ('Bulgarian (Phonetic)', '00020402', {'т': 't', 'в': 'v'}),
        ('Hebrew', '0000040D', {'\u05D4': 'v', '\u05D0': 't'}),
        ('Arabic (101)', '00000401', {'\u0644\u0627': 'b', '\u0631': 'v'}),
        ('Hindi', '00000439', {'न': 'v', 'त्र': null}),
      ]) {
        test('the letters have the names of their keys: $layout', () {
          final read = _onLayout(number, Win32Keyboard.read);
          places.forEach((letter, key) {
            expect(read.usKeys[letter], key, reason: letter);
          });
        });
      }

      test('the keyboard in use answers, with nothing held', () {
        final keyboard = Win32Keyboard();
        expect(keyboard.isDead('a'), isFalse);
        expect(keyboard.wholeText('\u0627'), isNull);
        expect(keyboard.usKeyOf('日'), isNull);
      });
    },
  );
}

/// The text the joiner makes of [typed] on a keyboard with these dead keys.
String _joined(String accents, String typed) {
  final joiner = AccentJoiner(FakeKeyboard(accents))..isTyping = true;
  return [
    for (final character in typed.split(''))
      for (final key in joiner.add(
        OsdKey(character, OsdKeyPhase.down, text: character),
      ))
        ?key.text,
  ].join();
}

/// The text Windows itself makes of [typed], key by key.
String _type(int layout, String typed) => using((arena) {
  const length = 8;
  final held = arena<Uint8>(256);
  final out = arena<Uint16>(length);
  final text = StringBuffer();
  for (final unit in typed.codeUnits) {
    final found = _vkKeyScan(unit, layout);
    expect(found, isNot(-1), reason: 'no key for ${String.fromCharCode(unit)}');
    // The second byte has a bit each for Shift, Ctrl and Alt.
    for (final (bit, key) in const [(1, 0x10), (2, 0x11), (4, 0x12)]) {
      held[key] = (found >> 8) & bit == 0 ? 0 : 0x80;
    }
    final count = _toUnicodeEx(found & 0xFF, 0, held, out, length, 0, layout);
    // Below zero for a dead key: it waits for the next one.
    for (var i = 0; i < count; i++) {
      text.writeCharCode(out[i]);
    }
  }
  return '$text';
});

/// Calls [body] with a layout, and takes it out of the session again if it
/// wasn't in it before.
T _onLayout<T>(String number, T Function(int layout) body) => using((arena) {
  const length = 64;
  final loaded = arena<IntPtr>(length);
  final count = _getKeyboardLayoutList(length, loaded);
  final before = {for (var i = 0; i < count; i++) loaded[i]};

  final layout = _loadKeyboardLayout(
    number.toNativeUtf16(allocator: arena),
    _tellNoShell,
  );
  expect(layout, isNot(0), reason: 'Windows has no layout $number');
  try {
    return body(layout);
  } finally {
    if (!before.contains(layout)) _unloadKeyboardLayout(layout);
  }
});

const _tellNoShell = 0x80;

final _user32 = DynamicLibrary.open('user32.dll');

final _getKeyboardLayoutList = _user32
    .lookupFunction<
      Int32 Function(Int32 length, Pointer<IntPtr> layouts),
      int Function(int length, Pointer<IntPtr> layouts)
    >('GetKeyboardLayoutList');

final _loadKeyboardLayout = _user32
    .lookupFunction<
      IntPtr Function(Pointer<Utf16> number, Uint32 flags),
      int Function(Pointer<Utf16> number, int flags)
    >('LoadKeyboardLayoutW');

final _unloadKeyboardLayout = _user32
    .lookupFunction<Int32 Function(IntPtr layout), int Function(int layout)>(
      'UnloadKeyboardLayout',
    );

/// The key for a character, with its modifiers. -1 where there is none.
final _vkKeyScan = _user32
    .lookupFunction<
      Int16 Function(Uint16 character, IntPtr layout),
      int Function(int character, int layout)
    >('VkKeyScanExW');

final _toUnicodeEx = _user32
    .lookupFunction<
      Int32 Function(
        Uint32 key,
        Uint32 scanCode,
        Pointer<Uint8> held,
        Pointer<Uint16> typed,
        Int32 length,
        Uint32 flags,
        IntPtr layout,
      ),
      int Function(
        int key,
        int scanCode,
        Pointer<Uint8> held,
        Pointer<Uint16> typed,
        int length,
        int flags,
        int layout,
      )
    >('ToUnicodeEx');
