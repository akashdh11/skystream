import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/osd_host/accent_joiner.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'inputs.dart';

const _spanish = FakeKeyboard('´`^¨~');
const _slovak = FakeKeyboard('´^¨˝ˇ°˘˙¸˛');
const _greek = FakeKeyboard('΄¨΅');
const _usInternational = FakeKeyboard("'\"`^~");

/// A key goes down that types [text], or its own name.
OsdKey _down(String name, [String? text]) => OsdKey(
  name,
  OsdKeyPhase.down,
  text: text ?? (name.length == 1 ? name : null),
);

/// What goes out when [keys] go down one after the other.
List<String> _press(FakeKeyboard keyboard, List<OsdKey> keys) {
  final joiner = AccentJoiner(keyboard)..isTyping = true;
  return keys.expand(joiner.add).map(words).toList();
}

/// The text that typing [characters] one by one gives.
String _type(FakeKeyboard keyboard, String characters) {
  final joiner = AccentJoiner(keyboard)..isTyping = true;
  return [
    for (final character in characters.split(''))
      ...joiner.add(_down(character == ' ' ? 'SPACE' : character, character)),
  ].map((key) => key.text ?? '').join();
}

void main() {
  test('the letter after a dead key types both as one', () {
    expect(_press(german, [_down('´'), _down('a')]), ['down a "á"']);
    expect(_type(german, 'Caf´e'), 'Café');
    expect(_type(german, '`A´Y'), 'ÀÝ');
  });

  test('each accent joins the letters it does on Windows', () {
    expect(_type(_spanish, '´a´e´i´o´u´y'), 'áéíóúý');
    expect(_type(_spanish, '`a`e`i`o`u'), 'àèìòù');
    expect(_type(_spanish, '^a^e^i^o^u^w^y'), 'âêîôûŵŷ');
    expect(_type(_spanish, '¨a¨e¨i¨o¨u¨y'), 'äëïöüÿ');
    expect(_type(_spanish, '~a~n~o~A~N~O'), 'ãñõÃÑÕ');
    expect(_type(_usInternational, "'a'c'e'i'o'u'y'C"), 'áçéíóúýÇ');
    expect(_type(_usInternational, '"a"e"i"o"u"y'), 'äëïöüÿ');
    expect(_type(_slovak, 'ˇcˇdˇeˇlˇnˇrˇsˇtˇz'), 'čďěľňřšťž');
    expect(_type(_slovak, '˝o˝u˘a˙z¸c¸s¸t˛a˛e°a°u'), 'őűăżçşţąęåů');
    expect(_type(_greek, '΄α΄ε΄η΄ι΄ο΄υ΄ω΄Ω'), 'άέήίόύώΏ');
    expect(_type(_greek, '¨ι¨υ΅ι΅υ'), 'ϊϋΐΰ');
  });

  test('an accent that has no such letter is typed as it is', () {
    expect(_press(_spanish, [_down('~'), _down('u')]), [
      'down ~ "~"',
      'up ~',
      'down u "u"',
    ]);
    expect(_type(_usInternational, "Schitt's"), "Schitt's");
    expect(_type(_greek, '΅Ι'), '΅Ι');
    expect(_press(german, [_down('^'), _down('😀', '😀')]), [
      'down ^ "^"',
      'up ^',
      'down 😀 "😀"',
    ]);
  });

  test('an acute joins consonants only where the caron is dead too', () {
    expect(_type(_slovak, 'Ziv´i m´rtvi'), 'Ziví mŕtvi');
    expect(_type(_slovak, '´c´l´n´r´s´z´S'), 'ćĺńŕśźŚ');
    expect(_type(_slovak, '^s'), '^s');
    // Many type an apostrophe with that key.
    expect(_type(german, 'We´re'), 'We´re');
  });

  test('a space after it types the accent alone', () {
    expect(_press(german, [_down('^'), _down('SPACE', ' ')]), [
      'down SPACE "^"',
    ]);
  });

  test('two of them are both typed', () {
    expect(_type(german, '^^'), '^^');
    expect(_type(german, '´`a'), '´`a');
  });

  test('a key that types nothing comes after the accent', () {
    expect(_press(german, [_down('^'), _down('ENTER')]), [
      'down ^ "^"',
      'up ^',
      'down ENTER',
    ]);
  });

  test('Backspace takes the accent away and nothing else', () {
    expect(_press(german, [_down('´'), _down('BS'), _down('a')]), [
      'down a "a"',
    ]);
  });

  test('Escape drops the accent and goes on', () {
    expect(_press(german, [_down('´'), _down('ESC'), _down('a')]), [
      'down ESC',
      'down a "a"',
    ]);
  });

  test('a dropped accent joins nothing', () {
    final joiner = AccentJoiner(german)
      ..isTyping = true
      ..add(_down('´'))
      ..drop();
    expect(joiner.add(_down('a')).map(words), ['down a "a"']);
  });

  test('a key that is not dead types at once', () {
    expect(_press(const FakeKeyboard(''), [_down("'")]), ["down ' \"'\""]);
  });

  test('a dead key that is no accent types at once', () {
    // Some letters are dead keys on Russia's mnemonic layout.
    expect(_press(const FakeKeyboard('с'), [_down('с')]), ['down с "с"']);
  });
}
