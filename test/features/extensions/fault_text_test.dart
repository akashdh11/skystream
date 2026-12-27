// The sentences of the extension pages' failures (plan 6C, 6C-R3 and 6C-R5):
// one for each code in each language the app keeps, the way on it offers, what
// it leaves out when the number or the host isn't known, and that it never
// holds a key, whatever the failure was made of.

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, redactAndCut;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/features/extensions/domain/fault_way.dart';
import 'package:skystream/features/extensions/presentation/fault_text.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

const _sky = ExtensionSystem.skystream;

/// A made-up key, as an address or a host's label holds one.
const _key = 'a1s2d3f4g5h6j7k8';

final AppLocalizations _en = lookupAppLocalizations(const Locale('en'));

/// The languages every new text is written in.
final Map<String, AppLocalizations> _languages = {
  for (final code in ['en', 'hi', 'kn'])
    code: lookupAppLocalizations(Locale(code)),
};

CatalogFault _fault(CatalogFaultCode code, {int? number, String? host}) =>
    CatalogFault(
      kind: CatalogErrorKind.unexpected,
      code: code,
      number: number,
      host: host,
    );

({String text, FaultWay wayOn}) _say(
  CatalogFault fault, {
  AppLocalizations? l10n,
  ExtensionSystem system = _sky,
  bool offer = false,
  String? words,
}) => (
  text: faultTextOf(
    l10n ?? _en,
    fault,
    system: system,
    offerGithubProxy: offer,
    words: words,
  ),
  wayOn: faultWayOf(fault, system: system, offerGithubProxy: offer),
);

/// What English says for each code on SkyStream's page, with the host a.test
/// and the number in the second place, and its way on.
const Map<CatalogFaultCode, (int?, String, FaultWay)> _english = {
  CatalogFaultCode.empty: (null, 'Enter an address or a code', FaultWay.none),
  CatalogFaultCode.badAddress: (
    null,
    "That's neither a web address nor a code",
    FaultWay.none,
  ),
  CatalogFaultCode.unknownCode: (
    null,
    "No repository has that code. Check how it's written.",
    FaultWay.none,
  ),
  CatalogFaultCode.codeServiceBusy: (
    429,
    'The service that knows the codes is busy. Try again in a minute, or enter '
        "the repository's own address.",
    FaultWay.none,
  ),
  CatalogFaultCode.webPage: (
    null,
    "That address shows a web page. A repository's own address leads to a "
        'file, often ending in .json.',
    FaultWay.none,
  ),
  CatalogFaultCode.notARepository: (
    null,
    "There is a file at that address, but it isn't a repository",
    FaultWay.none,
  ),
  // Whose it is, isn't said: see "another system's file".
  CatalogFaultCode.otherSystem: (
    null,
    "There is a file at that address, but it isn't a repository",
    FaultWay.none,
  ),
  CatalogFaultCode.broken: (
    null,
    "Its file is damaged and can't be read. Only its owner can repair it.",
    FaultWay.retry,
  ),
  CatalogFaultCode.emptyList: (
    null,
    'It lists nothing to install',
    FaultWay.none,
  ),
  CatalogFaultCode.tooMany: (
    1200,
    'It lists more than this app can follow (1,200 at most)',
    FaultWay.none,
  ),
  CatalogFaultCode.noHost: (
    null,
    "Couldn't find a.test. Check your connection and the address.",
    FaultWay.retry,
  ),
  CatalogFaultCode.noConnection: (
    null,
    "Couldn't connect to a.test. Check your connection, or try later.",
    FaultWay.retry,
  ),
  CatalogFaultCode.timeout: (
    null,
    'a.test takes too long to answer. Try again later.',
    FaultWay.retry,
  ),
  CatalogFaultCode.insecure: (
    null,
    "The connection to a.test isn't safe. Check your device's date and time.",
    FaultWay.retry,
  ),
  CatalogFaultCode.notFound: (
    404,
    'There is nothing at that address',
    FaultWay.none,
  ),
  CatalogFaultCode.refused: (
    403,
    'a.test refuses to answer this app',
    FaultWay.none,
  ),
  CatalogFaultCode.rateLimited: (
    429,
    'a.test asks for a pause. Try again in a few minutes.',
    FaultWay.retry,
  ),
  CatalogFaultCode.serverError: (
    503,
    'a.test has a problem right now (error 503). Try later.',
    FaultWay.retry,
  ),
  CatalogFaultCode.needsPerson: (
    null,
    'a.test needs a quick check',
    FaultWay.verify,
  ),
  CatalogFaultCode.tooLarge: (
    8 * 1024 * 1024,
    "It's too large to load (8 MB at most)",
    FaultWay.none,
  ),
  CatalogFaultCode.noRoom: (
    null,
    'Your repositories are too large together. Remove one first.',
    FaultWay.none,
  ),
  CatalogFaultCode.badDownload: (
    null,
    'The download is damaged',
    FaultWay.retry,
  ),
  CatalogFaultCode.wrongPlugin: (
    null,
    "The download is another extension than the one listed, so it wasn't "
        'installed',
    FaultWay.none,
  ),
  CatalogFaultCode.incompatible: (
    null,
    "It doesn't work with this version of the app",
    FaultWay.none,
  ),
  CatalogFaultCode.notListed: (
    null,
    'Its repository no longer lists it',
    FaultWay.none,
  ),
  CatalogFaultCode.nameClash: (
    null,
    'An installed extension uses the same folder name',
    FaultWay.none,
  ),
  CatalogFaultCode.systemOff: (
    null,
    'Switch CloudStream on first',
    FaultWay.none,
  ),
  CatalogFaultCode.reservedName: (
    null,
    "Its name belongs to this app, so it can't be installed",
    FaultWay.none,
  ),
  CatalogFaultCode.noSpace: (
    null,
    'This device has no space left',
    FaultWay.retry,
  ),
  CatalogFaultCode.filesMissing: (
    null,
    'Its files are missing',
    FaultWay.retry,
  ),
  CatalogFaultCode.memory: (
    null,
    'It needs more memory than this device can give it',
    FaultWay.retry,
  ),
  CatalogFaultCode.hung: (
    null,
    'It stopped answering twice. It gets another try when the app starts '
        'again.',
    FaultWay.none,
  ),
  CatalogFaultCode.loadFailed: (null, "It can't be loaded", FaultWay.retry),
  CatalogFaultCode.unexpected: (
    400,
    'a.test answered with error 400',
    FaultWay.retry,
  ),
  CatalogFaultCode.changedKind: (
    null,
    'This address holds something else than before. Remove it, then add it '
        'again.',
    FaultWay.none,
  ),
  CatalogFaultCode.signInWanted: (
    null,
    'This Wi-Fi needs a sign-in',
    FaultWay.signIn,
  ),
};

void main() {
  test('every code has its sentence and its way on', () {
    expect(_english.keys.toSet(), CatalogFaultCode.values.toSet());
    for (final MapEntry(key: code, value: (number, text, wayOn))
        in _english.entries) {
      expect(_say(_fault(code, number: number, host: 'a.test')), (
        text: text,
        wayOn: wayOn,
      ), reason: code.name);
    }
  });

  test('of a collection that holds one repository now names the button that a '
      'collection has', () {
    final fault = _fault(CatalogFaultCode.changedKind);
    for (final l10n in _languages.values) {
      final text = faultTextOf(l10n, fault, system: _sky, isCollection: true);
      expect(text, l10n.extFollowAgain);
      expect(text, isNot(l10n.extFaultChangedKind));
    }
    expect(_en.extFollowAgain, contains(_en.extStopFollowing));
    // All others are the same for both.
    for (final code in CatalogFaultCode.values) {
      if (code == CatalogFaultCode.changedKind) continue;
      final fault = _fault(code, number: 503, host: 'a.test');
      expect(
        faultTextOf(_en, fault, system: _sky, isCollection: true),
        faultTextOf(_en, fault, system: _sky),
        reason: code.name,
      );
    }
  });

  test(
    'in each language, for each system: a text of its own, whole, and closed '
    'as a sentence is only when there are more than one',
    () {
      for (final MapEntry(key: language, value: l10n) in _languages.entries) {
        final stop = language == 'hi' ? '।' : '.';
        for (final code in CatalogFaultCode.values) {
          for (final system in ExtensionSystem.values) {
            for (final (number, host) in [
              (503, 'a.test'),
              (null, 'a.test'),
              (503, null),
              (null, null),
            ]) {
              for (final offer in [true, false]) {
                final fault = _fault(code, number: number, host: host);
                final text = _say(
                  fault,
                  l10n: l10n,
                  system: system,
                  offer: offer,
                ).text;
                final why = '$language, ${code.name}, ${system.name}: $text';
                expect(text.trim(), text, reason: why);
                expect(text, isNotEmpty, reason: why);
                expect(text, isNot(matches(RegExp('[{}]|null'))), reason: why);
                expect(text, isNot(contains('  ')), reason: why);
                final inner = text.contains('$stop ');
                expect(text.endsWith(stop), inner, reason: why);
                if (language == 'en') continue;
                expect(
                  text,
                  isNot(_say(fault, system: system, offer: offer).text),
                  reason: why,
                );
              }
            }
          }
        }
      }
    },
  );

  test("another system's file is told by its system and that system's page, in "
      'each language, as a sentence of its own for an add-on', () {
    String says(ExtensionSystem other, AppLocalizations l10n) => _say(
      CatalogFault(
        kind: CatalogErrorKind.notARepository,
        code: CatalogFaultCode.otherSystem,
        otherSystem: other,
      ),
      l10n: l10n,
      system: other == _sky ? ExtensionSystem.nuvio : _sky,
    ).text;
    expect(
      {for (final other in ExtensionSystem.values) other: says(other, _en)},
      {
        _sky:
            'This is a SkyStream repository. Add it under ${_en.settingsSkystream}.',
        ExtensionSystem.cloudstream:
            'This is a CloudStream repository. Add it under ${_en.cloudStreamExtensions}.',
        ExtensionSystem.nuvio:
            'This is a Nuvio repository. Add it under ${_en.nuvioPlugins}.',
        ExtensionSystem.stremio:
            'This is a Stremio add-on. Add it under ${_en.stremioAddons}.',
      },
    );
    for (final MapEntry(key: language, value: l10n) in _languages.entries) {
      for (final (other, page) in [
        (_sky, l10n.settingsSkystream),
        (ExtensionSystem.cloudstream, l10n.cloudStreamExtensions),
        (ExtensionSystem.nuvio, l10n.nuvioPlugins),
        (ExtensionSystem.stremio, l10n.stremioAddons),
      ]) {
        final text = says(other, l10n);
        expect(text, contains(page), reason: language);
        expect(text, endsWith(language == 'hi' ? '।' : '.'), reason: language);
        expect(text, isNot(matches(RegExp('[{}]|null'))), reason: language);
        if (language != 'en') expect(text, isNot(says(other, _en)));
      }
    }
  });

  test('no sentence, in any language, holds a key that the address, the host '
      'or the message had', () {
    for (final code in CatalogFaultCode.values) {
      for (final host in [
        _key,
        '$_key.addon.test',
        'addon.test/$_key/manifest.json',
        'us3r:$_key@addon.test',
        '$_key.$_key',
      ]) {
        final fault = _fault(code, number: 503, host: host);
        // As the store keeps it, which redacts every message.
        final stored = redactAndCut(
          fault.stored('https://addon.test/$_key/manifest.json'),
        );
        for (final l10n in _languages.values) {
          for (final said in [
            _say(fault, l10n: l10n).text,
            _say(catalogFaultOf(stored), l10n: l10n, offer: true).text,
            loadFaultTextOf(l10n, stored, system: _sky),
          ]) {
            expect(said.contains(_key), isFalse, reason: code.name);
            expect(said, isNot(contains('….….')), reason: code.name);
          }
        }
      }
    }
  });

  test('on a page from right to left a sentence keeps its own direction, a '
      'host at its start too', () {
    final arabic = lookupAppLocalizations(const Locale('ar'));
    final fault = _fault(CatalogFaultCode.refused, host: '$_key.addon.test');
    final sentence = arabic.extFaultRefused('yes', '….addon.test');
    expect(sentence, startsWith('….addon.test'));
    // Its own direction is the page's once the sentence is in Arabic, though
    // the host's Latin letters begin it: U+200F says so.
    final inArabic = Bidi.hasAnyRtl(sentence);
    expect(
      _say(fault, l10n: arabic).text,
      '\u2068${inArabic ? '\u200F' : ''}$sentence\u2069',
    );
  });

  test('without the host, or the number, it says the rest', () {
    String says(CatalogFaultCode code, {int? number, String? host}) =>
        _say(_fault(code, number: number, host: host)).text;
    expect(
      says(CatalogFaultCode.noHost),
      "Couldn't find that address. Check it, and your connection.",
    );
    expect(
      says(CatalogFaultCode.noConnection),
      "Couldn't connect. Check your connection, or try later.",
    );
    expect(
      says(CatalogFaultCode.timeout),
      'It takes too long to answer. Try again later.',
    );
    expect(
      says(CatalogFaultCode.serverError),
      'Its server has a problem right now (error 5xx). Try later.',
    );
    expect(says(CatalogFaultCode.tooLarge), "It's too large to load");
    expect(
      [
        for (final most in [
          kSkyPluginJsonMaxBytes,
          kSkyArchiveMaxBytes,
          kCloudStreamPluginMaxBytes,
        ])
          says(CatalogFaultCode.tooLarge, number: most),
      ],
      [
        for (final most in [1, 16, 32])
          "It's too large to load ($most MB at most)",
      ],
    );
    expect(says(CatalogFaultCode.tooMany), "It's too large to load");
    expect(
      says(CatalogFaultCode.unexpected, number: 400),
      'Something went wrong',
    );
    expect(
      says(CatalogFaultCode.unexpected, host: 'a.test'),
      'Something went wrong',
    );
  });

  // Read from right to left a bare "16 MB" stands as "MB 16".
  test('a limit keeps its number before its unit in every language', () {
    final fault = CatalogFault(
      kind: CatalogErrorKind.tooLarge,
      code: CatalogFaultCode.tooLarge,
      number: kSkyArchiveMaxBytes,
    );
    for (final (language, size) in [
      ('en', '(16 MB '),
      ('hi', '16 MB'),
      ('ar', '\u206816 MB\u2069'),
      ('he', '\u206816 MB\u2069'),
      ('ur', '\u206816 MB\u2069'),
    ]) {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(_say(fault, l10n: l10n).text, contains(size), reason: language);
    }
  });

  test("a site's check is opened by its host alone: with none, or with what "
      'is left of one, another check finds it first', () {
    CatalogFault at(String? host) =>
        _fault(CatalogFaultCode.needsPerson, host: host);
    expect(_say(at('a.test')).wayOn, FaultWay.verify);
    expect(_say(at('$_key.addon.test')), (
      text: '….addon.test needs a quick check',
      wayOn: FaultWay.retry,
    ));
    expect(_say(at(null)), (
      text: 'Its site wants a check: open it and pass the check',
      wayOn: FaultWay.retry,
    ));
  });

  group('GitHub blocked (6C-R5)', () {
    const unreached = [
      CatalogFaultCode.noHost,
      CatalogFaultCode.noConnection,
      CatalogFaultCode.timeout,
      CatalogFaultCode.insecure,
    ];

    test('the four ways its file server is not reached name the switch, on '
        "SkyStream's page alone, when it is offered", () {
      for (final code in CatalogFaultCode.values) {
        for (final host in [githubFileServer, 'github.com', 'a.test', null]) {
          for (final system in ExtensionSystem.values) {
            for (final offer in [true, false]) {
              final said = _say(
                _fault(code, host: host),
                system: system,
                offer: offer,
              );
              final names =
                  unreached.contains(code) &&
                  host == githubFileServer &&
                  system == _sky &&
                  offer;
              expect(
                (
                  said.wayOn == FaultWay.network,
                  said.text.contains('turn on GitHub proxy'),
                ),
                (names, names),
                reason: '${code.name}, $host, ${system.name}, $offer',
              );
            }
          }
        }
      }
    });

    test('the reason stays in front of it', () {
      expect(
        _say(
          _fault(CatalogFaultCode.timeout, host: githubFileServer),
          offer: true,
        ).text,
        'raw.githubusercontent.com takes too long to answer. Try again later. '
        'If GitHub is blocked where you are, turn on GitHub proxy.',
      );
    });
  });

  test('each system is asked for what its field takes', () {
    String says(CatalogFaultCode code, ExtensionSystem system) =>
        _say(_fault(code), system: system).text;
    for (final system in [_sky, ExtensionSystem.cloudstream]) {
      expect(
        says(CatalogFaultCode.empty, system),
        'Enter an address or a code',
      );
    }
    for (final system in [ExtensionSystem.nuvio, ExtensionSystem.stremio]) {
      expect(says(CatalogFaultCode.empty, system), 'Enter an address');
      expect(
        says(CatalogFaultCode.badAddress, system),
        "That isn't a web address",
      );
    }
    expect(
      says(CatalogFaultCode.webPage, ExtensionSystem.stremio),
      "That address shows a web page. An add-on's own address leads to a file, "
      'often manifest.json.',
    );
    expect(
      says(CatalogFaultCode.notARepository, ExtensionSystem.stremio),
      "There is a file at that address, but it isn't an add-on",
    );
    expect(
      says(CatalogFaultCode.nameClash, ExtensionSystem.nuvio),
      'Two of its scrapers share a file name',
    );
  });

  test('a failure that names its kind alone says the line of its kind, and one '
      'without a kind only that the check failed', () {
    String says(CatalogErrorKind? kind) => _say(CatalogFault(kind: kind)).text;
    expect(
      {for (final kind in CatalogErrorKind.values) kind: says(kind)},
      {
        CatalogErrorKind.notARepository: "That address isn't a repository",
        CatalogErrorKind.unreachable: "Couldn't reach it",
        CatalogErrorKind.needsPerson:
            'Its site wants a check: open it and pass the check',
        CatalogErrorKind.tooLarge: "It's too large to load",
        CatalogErrorKind.badArchive: "The download isn't a usable plugin",
        CatalogErrorKind.incompatible:
            "It doesn't work with this version of the app",
        CatalogErrorKind.alreadyAdded: "It's already added",
        CatalogErrorKind.systemOff: 'Switch CloudStream on first',
        CatalogErrorKind.notListed: 'Its repository no longer lists it',
        CatalogErrorKind.nameClash: 'Two of its scrapers share a file name',
        CatalogErrorKind.unexpected: 'Something went wrong',
      },
    );
    expect(says(null), 'Its last check failed');
  });

  group('one that does not load', () {
    String says(String stored, {AppLocalizations? l10n}) =>
        loadFaultTextOf(l10n ?? _en, stored, system: _sky);

    test('says its own words after ours, on one line, cut, and without what '
        'turns the text round them', () {
      String threw(String words) =>
          says(storedLoadFault(CatalogFaultCode.loadFailed, words));
      expect(
        threw('TypeError: x is\n  not a function'),
        "It can't be loaded: TypeError: x is not a function",
      );
      expect(threw('  \n\t'), "It can't be loaded");
      expect(threw('\u202Eabc\u0007def'), "It can't be loaded: abc def");
      final long = threw('x' * 5000);
      expect(long, "It can't be loaded: ${'x' * 160}");
    });

    test("words that read the other way keep to themselves, and in a page "
        "that goes that way ours don't mix with them", () {
      const hebrew = 'שגיאה';
      expect(
        says(storedLoadFault(CatalogFaultCode.loadFailed, '$hebrew (1)')),
        "It can't be loaded: \u2068$hebrew (1)\u2069",
      );
      expect(
        says(
          storedLoadFault(CatalogFaultCode.loadFailed, 'TypeError (1)'),
          l10n: lookupAppLocalizations(const Locale('ar')),
        ),
        contains('\u2068TypeError (1)\u2069'),
      );
    });

    test('for another code says ours alone, and an older version\'s row is '
        'its words', () {
      expect(
        says(storedLoadFault(CatalogFaultCode.timeout, 'took over 30 s')),
        'It takes too long to answer. Try again later.',
      );
      expect(
        says('unexpected: [hung] It wedged its worker twice'),
        startsWith('It stopped answering twice.'),
      );
      expect(says('SyntaxError: x'), "It can't be loaded: SyntaxError: x");
      expect(says(''), "It can't be loaded");
    });
  });
}
