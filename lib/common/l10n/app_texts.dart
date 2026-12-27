/// The app's texts, one language in memory at a time.
///
/// gen-l10n's classes hold every text of every language in the program, and a
/// program that names them all has them all in memory. So `lib/` names English's
/// alone, which stands in for whatever can't be read, and any other language is
/// read from its file (tool/texts.dart writes them) before the app speaks it.
library;

import 'dart:async' show FutureOr;
import 'dart:convert' show JsonDecoder, Utf8Decoder;
import 'dart:typed_data' show ByteData, Uint8List;
import 'dart:ui' show Locale;

import 'package:flutter/services.dart' show rootBundle;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:skystream/l10n/generated/loaded_localizations.dart';

/// Gives the asset with [key]. It may throw.
typedef AssetReader = FutureOr<ByteData> Function(String key);

/// What reads the files in a test: at once, from the disk. In the app, null.
AssetReader? debugReadTexts;

/// English, which is always there.
final AppLocalizations englishTexts = AppLocalizationsEn();

const String _english = 'en';

/// The languages in memory but English, by the names of their files, and those
/// that are being read.
final Map<String, AppLocalizations> _loaded = {};
final Map<String, Future<bool>> _coming = {};

/// The app's texts in [locale], whose language is in memory: that of
/// `appLocaleProvider`, or one that [loadTexts] has said is there.
///
/// Whoever asks for another asks too early, which an assertion says; a release
/// says it in the log and answers in English.
AppLocalizations textsIn(Locale locale) {
  final name = _fileOf(locale);
  if (name == _english) return englishTexts;
  // In a test each language is there as soon as somebody wants it.
  if (debugReadTexts != null) loadTexts(locale);
  final texts = _loaded[name];
  if (texts != null) return texts;
  assert(false, 'The texts of $name are not loaded');
  talker.warning('Texts: $name was asked for and is not loaded');
  return englishTexts;
}

/// Reads the texts of [locale]'s language unless they are in memory, and says
/// whether they are there now. It never throws: a file that can't be read is
/// logged, and [textsIn] has nothing for it.
///
/// It answers at once for a language that is there, as English is.
FutureOr<bool> loadTexts(Locale locale, {AssetReader? read}) {
  final name = _fileOf(locale);
  if (name == _english || _loaded.containsKey(name)) return true;
  if (_coming[name] case final coming?) return coming;
  try {
    final file = (read ?? debugReadTexts ?? rootBundle.load)(
      'lib/l10n/generated/texts/$name.json',
    );
    if (file is! Future<ByteData>) return _take(name, file);
    // A future of our own around it: a SynchronousFuture, which the assets of a
    // test answer with, has a `catchError` that never ends.
    return _coming[name] = Future.value(file)
        .then((file) => _take(name, file))
        .catchError((Object error) => _fail(name, error))
        // Not `=>`: it would give back this very future, and wait for itself.
        .whenComplete(() {
          _coming.remove(name);
        });
  } on Object catch (error) {
    return _fail(name, error);
  }
}

/// Lets go of every language but [locale]'s.
void keepTexts(Locale locale) =>
    _loaded.removeWhere((name, _) => name != _fileOf(locale));

final _decoder = const Utf8Decoder().fuse(const JsonDecoder());

bool _take(String name, ByteData file) {
  final texts = _decoder.convert(Uint8List.sublistView(file));
  // The texts have numbers and no names, so those of another version would be
  // wrong ones: an update can change the files under an app that runs.
  if (texts is! List<Object?> ||
      texts.length != kTextCount + 1 ||
      texts.last != kTextsMark ||
      !texts.every((text) => text is String || text is List<Object?>)) {
    throw const FormatException('Not the texts of this app');
  }
  _loaded[name] = LoadedLocalizations(name, texts);
  return true;
}

bool _fail(String name, Object error) {
  // Its type alone: the text could hold a path.
  talker.error('Texts: $name could not be read (${error.runtimeType})');
  return false;
}

/// The name of the file that has [locale]'s texts, by gen-l10n's own rule: the
/// language with its script, else with its country, else alone. A language that
/// the app doesn't have is English.
String _fileOf(Locale locale) {
  final Locale(:languageCode, :scriptCode, :countryCode) = locale;
  for (final variant in [scriptCode, countryCode]) {
    final name = '${languageCode}_$variant';
    if (kLanguageNames.containsKey(name)) return name;
  }
  return kLanguageNames.containsKey(languageCode) ? languageCode : _english;
}

/// What the app's language [locale] calls itself, whether it is in memory or
/// not.
String languageNameIn(Locale locale) => kLanguageNames[_fileOf(locale)]!;
