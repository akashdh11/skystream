// One language in memory at a time: how its file is read, and what is let go.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/l10n/app_localizations_delegates.dart';
import 'package:skystream/common/l10n/app_texts.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/loaded_localizations.dart'
    show kTextCount;

import '../../app/support/test_preferences.dart';

const _hi = Locale('hi');
const _ar = Locale('ar');
const _en = Locale('en');

final _hindi = lookupAppLocalizations(_hi).home;
final _arabic = lookupAppLocalizations(_ar).home;

/// The app's files, each read when a test lets it.
class _Files {
  final Map<String, Completer<ByteData>> _asked = {};

  /// The files that were asked for, one after another.
  final List<String> names = [];

  Future<ByteData> read(String key) {
    final name = key.split('/').last;
    names.add(name);
    return (_asked[name] = Completer()).future;
  }

  /// Gives what stands on the disk, or [instead].
  Future<void> give(String name, {Uint8List? instead}) async {
    _asked[name]!.complete(
      ByteData.sublistView(instead ?? _file(name).readAsBytesSync()),
    );
    await pumpEventQueue();
  }

  Future<void> fail(String name) async {
    _asked[name]!.completeError(const FileSystemException('gone'));
    await pumpEventQueue();
  }
}

File _file(String name) => File('lib/l10n/generated/texts/$name');

/// Whether the texts of [locale] are in memory. [textsIn] says it by an
/// assertion, as in the app, where asking reads nothing.
bool _isThere(Locale locale) {
  final read = debugReadTexts;
  debugReadTexts = null;
  try {
    textsIn(locale);
    return true;
  } on AssertionError {
    return false;
  } finally {
    debugReadTexts = read;
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late _Files files;

  setUp(() {
    files = _Files();
    final before = debugReadTexts;
    debugReadTexts = files.read;
    keepTexts(_en);
    addTearDown(() => debugReadTexts = before);
    binding.platformDispatcher.localesTestValue = const [_en];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
  });

  test('English is there without a file', () {
    expect(loadTexts(_en), isTrue);
    expect(textsIn(_en).home, 'Home');
    expect(files.names, isEmpty);
  });

  test(
    'a language is there once its file is read, which happens once',
    () async {
      final first = loadTexts(_hi);
      final second = loadTexts(_hi);
      expect(files.names, ['hi.json']);
      expect(_isThere(_hi), isFalse);

      await files.give('hi.json');
      expect((await first, await second), (true, true));
      expect(textsIn(_hi).home, _hindi);
      // At once from now on.
      expect(loadTexts(_hi), isTrue);
      expect(files.names, ['hi.json']);

      keepTexts(_en);
      expect(_isThere(_hi), isFalse);
    },
  );

  test('whoever asks before a language is there is told so', () {
    debugReadTexts = null;
    expect(
      () => textsIn(_hi),
      throwsA(
        isA<AssertionError>().having((it) => '$it', 'text', contains('hi')),
      ),
    );
  });

  test('a file that is broken, too short, of another app or gone is none, and '
      'another try reads it again', () async {
    final whole = _file('hi.json').readAsBytesSync();
    final texts = jsonDecode(utf8.decode(whole)) as List;
    for (final broken in [
      Uint8List(0),
      Uint8List.sublistView(whole, 0, whole.length ~/ 2),
      utf8.encode('{"home":"घर"}'),
      utf8.encode(jsonEncode(texts.sublist(1))),
      utf8.encode(jsonEncode([7, ...texts.skip(1)])),
      // As many as there have to be, but of another version.
      utf8.encode(jsonEncode([...texts.take(kTextCount), 'another'])),
      Uint8List.fromList([0xff, 0xfe, ...whole]),
    ]) {
      final there = loadTexts(_hi);
      await files.give('hi.json', instead: broken);
      expect(await there, isFalse, reason: '${broken.length} bytes');
      expect(_isThere(_hi), isFalse);
    }
    final gone = loadTexts(_hi);
    await files.fail('hi.json');
    expect(await gone, isFalse);
    debugReadTexts = (_) => throw const FileSystemException('gone');
    expect(loadTexts(_hi), isFalse);

    debugReadTexts = files.read;
    final there = loadTexts(_hi);
    await files.give('hi.json');
    expect(await there, isTrue);
  });

  test('each file is in the app, by the name that it is asked for', () async {
    debugReadTexts = null;
    for (final locale in AppLocalizations.supportedLocales) {
      expect(await loadTexts(locale), isTrue, reason: '$locale');
      expect(
        textsIn(locale).languageName,
        lookupAppLocalizations(locale).languageName,
      );
      keepTexts(locale);
    }
  });

  test("a language with a script or a country is found as gen-l10n's lookup "
      'finds it', () {
    debugReadTexts = (key) => ByteData.sublistView(File(key).readAsBytesSync());
    for (final locale in const [
      Locale('hi', 'IN'),
      Locale('pt'),
      Locale('pt', 'PT'),
      Locale('pt', 'BR'),
      Locale('ar', 'EG'),
      Locale('ar', 'apc'),
      Locale('zh', 'TW'),
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
      Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hant',
        countryCode: 'HK',
      ),
      Locale('en', 'GB'),
    ]) {
      expect(
        textsIn(locale).localeName,
        lookupAppLocalizations(locale).localeName,
        reason: '$locale',
      );
    }
  });

  group("the delegate of the app's texts", () {
    final delegate = appLocalizationsDelegates.firstWhere(
      (it) => it.type == AppLocalizations,
    );

    test('answers at once where the language is there', () async {
      expect(delegate.load(_en), isA<SynchronousFuture<Object?>>());
      final there = loadTexts(_hi);
      await files.give('hi.json');
      await there;
      expect(delegate.load(_hi), isA<SynchronousFuture<Object?>>());
    });

    test('waits for one that is not, and is English where it cannot be '
        'read', () async {
      final hindi = delegate.load(_hi);
      await files.give('hi.json');
      expect((await hindi as AppLocalizations).home, _hindi);

      final arabic = delegate.load(_ar);
      await files.fail('ar.json');
      expect((await arabic as AppLocalizations).home, 'Home');
    });
  });

  group('the language of the app', () {
    late Preferences prefs;
    late List<Locale> spoken;

    /// The app's language over [saved], with each change of it in [spoken],
    /// where its texts have to be there as it is heard.
    Future<ProviderContainer> start([
      Map<String, Object> saved = const {},
    ]) async {
      prefs = await testPreferences(saved);
      final container = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      spoken = [];
      container.listen(appLocaleProvider, fireImmediately: true, (_, now) {
        expect(textsIn(now).localeName, '$now');
        spoken.add(now);
      });
      await pumpEventQueue();
      return container;
    }

    test('is what was saved from the first word on, where its texts are '
        'there', () async {
      final there = loadTexts(_hi);
      await files.give('hi.json');
      await there;
      await start({'language': 'hi'});
      expect(spoken, [_hi]);
      expect(files.names, ['hi.json']);
    });

    test(
      'is English until a file comes that start-up did not wait for',
      () async {
        await start({'language': 'hi'});
        expect(spoken, [_en]);
        await files.give('hi.json');
        expect(spoken, [_en, _hi]);
      },
    );

    test('changes once the new texts are there, and the old ones go', () async {
      final there = loadTexts(_hi);
      await files.give('hi.json');
      await there;
      final container = await start({'language': 'hi'});

      await prefs.set(PrefKeys.language, 'ar');
      await pumpEventQueue();
      expect(container.read(appLocaleProvider), _hi);
      expect(textsIn(_hi).home, _hindi);

      await files.give('ar.json');
      expect(spoken, [_hi, _ar]);
      expect(textsIn(_ar).home, _arabic);
      expect(_isThere(_hi), isFalse, reason: 'nobody speaks it any more');
    });

    test('is the last that was wanted, whichever file comes first', () async {
      await start();
      await prefs.set(PrefKeys.language, 'hi');
      await prefs.set(PrefKeys.language, 'ar');
      await pumpEventQueue();
      await files.give('ar.json');
      await files.give('hi.json');
      expect(spoken, [_en, _ar]);
      expect(_isThere(_hi), isFalse, reason: 'it came too late');

      // And one that is there at once stands against one that is on its way.
      await prefs.set(PrefKeys.language, 'hi');
      await prefs.set(PrefKeys.language, 'en');
      await pumpEventQueue();
      await files.give('hi.json');
      expect(spoken, [_en, _ar, _en]);
      expect(_isThere(_hi), isFalse);
      expect(_isThere(_ar), isFalse);
    });

    test('is English where its file is broken', () async {
      final there = loadTexts(_hi);
      await files.give('hi.json');
      await there;
      await start({'language': 'hi'});
      await prefs.set(PrefKeys.language, 'ar');
      await pumpEventQueue();
      await files.give('ar.json', instead: Uint8List(3));
      expect(spoken, [_hi, _en]);
      expect(prefs.peek(PrefKeys.language), 'ar', reason: 'the choice stands');
    });

    test("follows the device's list in the same way", () async {
      await start();
      binding.platformDispatcher.localesTestValue = const [Locale('ar', 'EG')];
      await pumpEventQueue();
      expect(spoken, [_en]);
      await files.give('ar.json');
      expect(spoken, [_en, _ar]);
    });

    test('is nothing to anybody once its container is gone', () async {
      final container = await start({'language': 'hi'});
      container.dispose();
      await files.give('hi.json');
      expect(spoken, [_en]);
    });
  });
}
