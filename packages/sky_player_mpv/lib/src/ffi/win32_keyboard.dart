import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:meta/meta.dart';

import '../osd_host/viewer_keyboard.dart';

/// What the keys of a layout type.
///
/// `accents` are those of its dead keys. `clusters` are the texts of more than
/// one character, each with the numbers of the keys that are down for it. And
/// `usKeys` has the names on a US keyboard for the other texts, as in
/// [ViewerKeyboard.usKeyOf].
typedef Win32Layout = ({
  Set<String> accents,
  List<(String text, List<int> keys)> clusters,
  Map<String, String> usKeys,
});

/// Asks Windows for the viewer's keyboard.
final class Win32Keyboard implements ViewerKeyboard {
  int? _number;
  late Win32Layout _layout;

  @override
  bool isDead(String accent) => _inUse.accents.contains(accent);

  /// mpv tells only the last character, so the key itself has to say whether it
  /// is one of these.
  @override
  String? wholeText(String character) {
    for (final (text, keys) in _inUse.clusters) {
      if (text.endsWith(character) && keys.every(_isDown)) return text;
    }
    return null;
  }

  @override
  String? usKeyOf(String text) => _inUse.usKeys[text];

  Win32Layout get _inUse {
    // Each window's thread has a layout of its own. The key came from the
    // window in front.
    final window = _getForegroundWindow();
    final thread = _getWindowThreadProcessId(window, nullptr);
    final number = _getKeyboardLayout(thread);
    if (number != _number) {
      _layout = read(number);
      _number = number;
    }
    return _layout;
  }

  static bool _isDown(int key) => _getAsyncKeyState(key) < 0;

  /// Tries every key of [layout]. `MapVirtualKeyEx` is quicker, but knows only
  /// the keys that are dead without Shift or AltGr: not the ¨ of a French
  /// keyboard.
  @visibleForTesting
  static Win32Layout read(int layout) => using((arena) {
    const length = 8;
    final held = arena<Uint8>(256);
    final typed = arena<Uint16>(length);
    // An accent may still wait for its letter in Windows, and would join the
    // first key tried. The keypad's point takes it.
    _toUnicodeEx(_decimalPoint, 0, held, typed, length, 0, layout);

    final accents = <String>{};
    final clusters = <(String, List<int>)>[];
    final usKeys = <String, String>{};
    for (final modifiers in const [
      <int>[],
      [_shift],
      [_control, _alt],
      [_shift, _control, _alt],
    ]) {
      for (final modifier in modifiers) {
        held[modifier] = 0x80;
      }
      for (var key = 0x20; key < 0xFF; key++) {
        final count = _toUnicodeEx(
          key,
          0,
          held,
          typed,
          length,
          _changeNothing,
          layout,
        );
        final text = String.fromCharCodes(typed.asTypedList(count.abs()));
        if (count < 0) accents.add(text);
        if (count <= 0) continue;
        // One key may have two that end alike, and Shift tells which.
        if (text.runes.length > 1) {
          clusters.insert(0, (text, [key, ...modifiers]));
        }
        final name = _usName(key);
        if (name == null || modifiers.contains(_alt)) continue;
        usKeys.putIfAbsent(
          text,
          () => modifiers.isEmpty ? name : name.toUpperCase(),
        );
      }
      for (final modifier in modifiers) {
        held[modifier] = 0;
      }
    }
    return (accents: accents, clusters: clusters, usKeys: usKeys);
  });

  /// What the keys that have a letter on some keyboard type on a US one.
  static String? _usName(int key) => switch (key) {
    // Windows numbers these by their capitals.
    >= 0x41 && <= 0x5A => String.fromCharCode(key).toLowerCase(),
    0xBB => '=',
    0xDB => '[',
    0xDD => ']',
    _ => null,
  };
}

// The numbers of keys in Windows. AltGr is Ctrl and Alt together.
const _shift = 0x10;
const _control = 0x11;
const _alt = 0x12;
const _decimalPoint = 0x6E;

/// Has `ToUnicodeEx` try a dead key without waiting for a letter after it.
const _changeNothing = 4;

final _user32 = DynamicLibrary.open('user32.dll');

final _getForegroundWindow = _user32
    .lookupFunction<IntPtr Function(), int Function()>('GetForegroundWindow');

final _getWindowThreadProcessId = _user32
    .lookupFunction<
      Uint32 Function(IntPtr window, Pointer<Uint32> process),
      int Function(int window, Pointer<Uint32> process)
    >('GetWindowThreadProcessId');

final _getKeyboardLayout = _user32
    .lookupFunction<IntPtr Function(Uint32 thread), int Function(int thread)>(
      'GetKeyboardLayout',
    );

/// Below zero while the key is down.
final _getAsyncKeyState = _user32
    .lookupFunction<Int16 Function(Int32 key), int Function(int key)>(
      'GetAsyncKeyState',
    );

/// Below zero for a dead key, whose accent is then what was typed.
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
