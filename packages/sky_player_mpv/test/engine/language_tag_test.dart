import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/language_tag.dart';

void main() {
  test('a language is the same one in every shape it comes in', () {
    for (final (language, tags) in [
      ('en', ['en', 'eng', 'EN', ' en ', 'en-US', 'en_GB', 'English']),
      ('hi', ['hi', 'hin', 'hi-IN', 'Hindi', 'हिन्दी', 'हिंदी']),
      ('pt', ['pt', 'por', 'pob', 'pt-BR', 'por_PT', 'Português (Brasil)']),
      ('de', ['de', 'ger', 'deu', 'de-AT', 'Deutsch']),
      ('zh', ['zh', 'chi', 'zho', 'cmn-Hans-CN', '中文']),
      ('he', ['he', 'heb', 'iw']),
      ('no', ['no', 'nor', 'nb', 'nob', 'nn-NO']),
      ('es', ['es-419', 'Latin American Spanish']),
    ]) {
      for (final tag in tags) {
        expect(parseLanguageTag(tag)?.language, language, reason: tag);
      }
    }
  });

  test('tags that say the same are equal', () {
    expect(parseLanguageTag('pt-BR'), parseLanguageTag('por_br'));
    expect(parseLanguageTag('eng'), parseLanguageTag('English'));
    expect(parseLanguageTag('pt-BR'), isNot(parseLanguageTag('pt-PT')));
    expect(parseLanguageTag('pt-BR'), isNot(parseLanguageTag('pt')));
  });

  test("OpenSubtitles' own codes say the region too", () {
    for (final (code, tag) in [
      ('pob', 'pt-BR'),
      ('pb', 'pt-BR'),
      ('spl', 'es-419'),
      ('ea', 'es-419'),
      ('zht', 'zh-Hant'),
      ('zt', 'zh-Hant'),
      ('sp', 'es'),
      ('spn', 'es'),
    ]) {
      expect(parseLanguageTag(code), parseLanguageTag(tag), reason: code);
    }
  });

  test('a code that is not known stands for itself', () {
    expect(parseLanguageTag('tlh'), parseLanguageTag('TLH'));
    expect(parseLanguageTag('tlh'), isNotNull);
    expect(parseLanguageTag('tlh'), isNot(parseLanguageTag('qya')));
  });

  test('a tag without a language is none', () {
    for (final tag in [
      ...[null, '', ' ', '-', 'und', 'UND', 'zxx', 'mul', 'mis'],
      ...['Director', '1', 'x-pirate'],
    ]) {
      expect(parseLanguageTag(tag), isNull, reason: tag);
    }
  });

  test('a label tells its language by name, never by a code', () {
    for (final (label, language) in [
      ('Hindi DD 5.1', 'hi'),
      ('Track 1 - [English]', 'en'),
      ('ESPAÑOL', 'es'),
      ('日本語', 'ja'),
      ('Tiếng Việt', 'vi'),
    ]) {
      expect(languageNamedIn(label), language, reason: label);
    }
    // "Fin" ends a film, and "no", "it" and "is" are words.
    for (final label in ['', 'Fin', 'No, it is', 'Stereo', 'eng', 'Germanic']) {
      expect(languageNamedIn(label), isNull, reason: label);
    }
  });
}
