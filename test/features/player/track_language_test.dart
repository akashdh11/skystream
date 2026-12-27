import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/track_language.dart';

/// What language a track is in, read from its name.
///
/// A track that carries no tag has its name left to say it: `Track 2 -
/// [Hindi]`, a source's own `Hindi DD 5.1 - [Hindi]`, a release group's `Tam
/// 5.1`, or a name in the language's own script.
void main() {
  group('a track name', () {
    test('is read for the language in its brackets', () {
      expect(languageCodeOfTrackName('Track 2 - [Hindi]'), 'hi');
      expect(languageCodeOfTrackName('Hindi DD 5.1 - [Hindi]'), 'hi');
      expect(languageCodeOfTrackName('Track 1 - [English]'), 'en');
    });

    test('names Punjabi where it is spelled Panjabi', () {
      expect(languageCodeOfTrackName('Track 2 - [Panjabi]'), 'pa');
    });

    test('takes the brackets over the description beside them', () {
      // The brackets are the language the source declared; the words in front
      // are whatever its maker typed.
      expect(languageCodeOfTrackName('Hindi (dub) - [English]'), 'en');
    });

    test('falls back to the description when the brackets name no language '
        'known here', () {
      expect(languageCodeOfTrackName('Hindi - [qaa]'), 'hi');
      expect(languageCodeOfTrackName('Track 3 - [Dogri]'), isNull);
    });

    test('reads the three-letter code a release group leads with', () {
      expect(languageCodeOfTrackName('Tam 5.1'), 'ta');
      expect(languageCodeOfTrackName('Hin - AAC'), 'hi');
      expect(languageCodeOfTrackName('Eng DD 5.1'), 'en');
      expect(languageCodeOfTrackName('ENG 2.0'), 'en');
      expect(languageCodeOfTrackName('[Mal] DD+ 5.1'), 'ml');
    });

    test('reads the shorthand before a codec, a channel layout or the end of '
        'the name', () {
      expect(languageCodeOfTrackName('Ita AC3'), 'it');
      expect(languageCodeOfTrackName('Ger TrueHD Atmos 7.1'), 'de');
      expect(languageCodeOfTrackName('Jpn FLAC'), 'ja');
      expect(languageCodeOfTrackName('Rus Stereo'), 'ru');
      expect(languageCodeOfTrackName('Kor-Opus'), 'ko');
      expect(languageCodeOfTrackName('Tel6ch'), 'te');
      expect(languageCodeOfTrackName('Kan'), 'kn');
      expect(languageCodeOfTrackName('Eng SDH'), 'en');
    });

    test('takes no shorthand from a name that goes on in words', () {
      // Each of these leads with a code that is also a word, and goes on the
      // way a sentence does rather than the way a track label does.
      for (final name in <String>['Fra Diavolo', 'Tel quel', 'Mal de mer']) {
        expect(languageCodeOfTrackName(name), isNull, reason: name);
      }
    });

    test('takes no shorthand from a code that is an everyday word', () {
      for (final name in <String>[
        'Ben 2.0',
        'Mar 2.0',
        'Pan 5.1',
        'Por favor',
        'Fin',
        'Vie Sauvage',
        'Per non vedenti',
        "Dan's Commentary",
        'May 2019 Remaster',
        'Ori 5.1',
      ]) {
        expect(languageCodeOfTrackName(name), isNull, reason: name);
      }
    });

    test('reads a name in the language\'s own script', () {
      expect(languageCodeOfTrackName('ಕನ್ನಡ'), 'kn');
      expect(languageCodeOfTrackName('മലയാളം'), 'ml');
      expect(languageCodeOfTrackName('বাংলা'), 'bn');
      expect(languageCodeOfTrackName('मराठी 5.1'), 'mr');
      expect(languageCodeOfTrackName('ગુજરાતી'), 'gu');
      expect(languageCodeOfTrackName('ਪੰਜਾਬੀ'), 'pa');
      expect(languageCodeOfTrackName('অসমীয়া'), 'as');
    });

    test('says nothing when it names no language', () {
      for (final name in <String?>[
        null,
        '',
        'Track 1',
        'AAC 5.1',
        'Stereo',
        'Original',
        'Hi-Res Audio',
        'DTS',
        'Dub 2.0',
      ]) {
        expect(languageCodeOfTrackName(name), isNull, reason: '$name');
      }
    });
  });

  group('Odia', () {
    test('is known by its codes, its names and its script', () {
      expect(languageCodeOf('or'), 'or');
      expect(languageCodeOf('ori'), 'or');
      expect(languageCodeOf('ory'), 'or');
      expect(languageCodeOf('Odia'), 'or');
      expect(languageCodeOf('ଓଡ଼ିଆ'), 'or');
      expect(languageNameForCode('or'), 'Odia');
    });

    test('is what Oriya is', () {
      expect(languageCodeOfTrackName('Track 3 - [Oriya]'), 'or');
    });

    test('is not read into the English word "or"', () {
      expect(languageCodeOfTrackName('Stereo or 5.1'), isNull);
    });
  });

  group('the codes the engine is asked for a language by', () {
    test('are its ISO 639-2 codes and its ISO 639-1 code', () {
      expect(everyCodeOf('hi'), <String>['hin', 'hi']);
      expect(everyCodeOf('de'), <String>['ger', 'deu', 'de']);
    });

    test('are the same whichever of them names it', () {
      expect(everyCodeOf('ger'), <String>['ger', 'deu', 'de']);
      expect(everyCodeOf('pt-BR'), everyCodeOf('pt'));
    });

    test('include a retired code', () {
      // An old file still tags Hebrew `iw`.
      expect(everyCodeOf('he'), containsAllInOrder(<String>['heb', 'iw']));
    });

    test('are none for a tag that names no language known here', () {
      expect(everyCodeOf(null), isEmpty);
      expect(everyCodeOf('und'), isEmpty);
      expect(everyCodeOf('qaa'), isEmpty);
    });
  });

  group('the variant of a language', () {
    test('is its region or its script, in one spelling', () {
      for (final (tag, code, variant) in [
        ('pt-BR', 'pt', 'BR'),
        ('por_br', 'pt', 'BR'),
        ('pob', 'pt', 'BR'),
        ('Brazilian Portuguese', 'pt', 'BR'),
        ('es-419', 'es', '419'),
        ('es-AR', 'es', '419'),
        ('es-es', 'es', 'ES'),
        ('zh-Hant-HK', 'zh', 'Hant'),
        ('zh_TW', 'zh', 'Hant'),
        ('zh-CN', 'zh', 'Hans'),
        ('sr-latn-RS', 'sr', 'Latn'),
        ('en-GB', 'en', 'GB'),
        ('eng', 'en', null),
        ('en-forced', 'en', null),
        ('und', 'en', null),
        ('', 'en', null),
        (null, 'en', null),
      ]) {
        expect(languageVariantIn(tag, code), variant, reason: '$tag');
      }
    });

    test('is what the name says where the tag names none', () {
      for (final (tag, name, all) in [
        ('por', 'Brazilian', 'pt-BR'),
        ('por', 'Português (Brasil)', 'pt-BR'),
        ('pt-PT', 'Brazilian', 'pt-PT'),
        ('spa', 'Latino 5.1', 'es-419'),
        ('es', 'es-419', 'es-419'),
        ('spa', 'Castellano', 'es-ES'),
        ('chi', '繁體中文', 'zh-Hant'),
        ('chi', '简体', 'zh-Hans'),
        ('fre', 'VFQ', 'fr-CA'),
        ('eng', 'English (US)', 'en-US'),
        // A word, and the language itself.
        ('eng', 'Between us', 'en'),
        ('por', 'PT', 'pt'),
        ('spa', 'ES 2.0', 'es'),
        ('jpn', 'Latin', 'ja'),
      ]) {
        final code = languageCodeOf(tag)!;
        expect(withLanguageVariant(code, tag: tag, name: name), all);
      }
    });

    test('is asked for before the language alone', () {
      expect(everyTagOf('pt_br'), ['pt-BR', ...everyCodeOf('pt')]);
      expect(everyTagOf('por'), everyCodeOf('pt'));
      expect(everyTagOf('qaa-BR'), isEmpty);
      expect(everyTagOf(null), isEmpty);
    });
  });

  // The OpenSubtitles add-on's own codes (2026-10-11): its Traditional and
  // bilingual Chinese, Spain's Spanish and Kurdish were read as no language,
  // so the viewer's language never picked them.
  group('the OpenSubtitles add-on\'s own codes', () {
    test('are read as the language they are in', () {
      expect(languageCodeOf('zht'), 'zh');
      expect(languageCodeOf('zhe'), 'zh');
      expect(languageCodeOf('spn'), 'es');
      expect(languageCodeOf('kur'), 'ku');
    });
  });

  group('the languages the player offers', () {
    test('are the forty the subtitle search has always offered and four '
        'more, India\'s first', () {
      expect(playerLanguages.values.take(10), <String>[
        'en',
        'hi',
        'bn',
        'te',
        'mr',
        'ta',
        'gu',
        'kn',
        'ml',
        'pa',
      ]);
      expect(playerLanguages, hasLength(44));
      expect(playerLanguages.values.toSet(), hasLength(44));
    });

    // Persian, Filipino and Thai were offered for audio before the list was
    // shared; Azerbaijani is a language the app itself is in.
    test('offer Persian, Filipino, Thai and Azerbaijani', () {
      for (final code in <String>['fa', 'fil', 'th', 'az']) {
        expect(playerLanguages.values, contains(code));
      }
    });

    test('keep the rest of the forty the subtitle search has always '
        'offered', () {
      for (final code in <String>[
        'kn', 'gu', 'as', 'be', 'bg', 'cs', 'el', 'he', //
        'hr', 'hu', 'lv', 'mk', 'ro', 'sv',
      ]) {
        expect(playerLanguages.values, contains(code));
      }
    });

    test('are each named as track_language names them', () {
      for (final MapEntry(key: name, value: code) in playerLanguages.entries) {
        expect(languageNameForCode(code), name);
        expect(languageCodeOf(name), code);
      }
    });
  });

  // The table a Stremio subtitle is named by (plan 2I, Ruling 2I-6), as v2
  // named an add-on's subtitles.
  test('languageNameOf names a code or tag the table knows, else null', () {
    expect(languageNameOf('eng'), 'English');
    expect(languageNameOf('en'), 'English');
    expect(languageNameOf('hin'), 'Hindi');
    expect(languageNameOf('zz'), isNull);
  });
}
