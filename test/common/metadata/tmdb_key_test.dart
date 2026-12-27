/// The person's TMDB key (plan 6E, Rulings 6E-R11 and 6E-R12): whose key wins,
/// that a new one is in force at once, who hears of it, and how one is tried.
library;

import 'dart:convert' show utf8;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/tmdb_key.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import '../../app/support/test_preferences.dart';

const _own = 'fixture-own';
const _nuvio = 'fixture-nuvio';

/// A store that keeps nothing.
final class _Full extends InMemorySharedPreferencesAsync {
  _Full() : super.empty();

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async => throw StateError('full');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Preferences prefs;
  late ProviderContainer container;
  late List<int> heard;

  Future<void> open([Map<String, Object> stored = const {}]) async {
    prefs = await testPreferences(stored);
    TmdbConfig.setUserApiKey(prefs.peek(PrefKeys.tmdbApiKey));
    TmdbConfig.setNuvioApiKey(prefs.peek(PrefKeys.nuvioTmdbApiKey));
    container = ProviderContainer.test(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    heard = [];
    container.listen(tmdbKeyChangesProvider, (_, now) => heard.add(now));
  }

  tearDown(() {
    TmdbConfig.setUserApiKey(null);
    TmdbConfig.setNuvioApiKey(null);
  });

  test('the owner is the one whose key TMDB is asked with', () {
    for (final (own, nuvio, built, owner) in [
      (_own, _nuvio, true, TmdbKeyOwner.person),
      (' ', _nuvio, true, TmdbKeyOwner.nuvio),
      (null, _nuvio, false, TmdbKeyOwner.nuvio),
      (null, ' ', true, TmdbKeyOwner.build),
      (null, null, false, TmdbKeyOwner.nobody),
    ]) {
      expect(TmdbKeyOwner.of(own: own, nuvio: nuvio, built: built), owner);
      if (built) continue;
      TmdbConfig.setUserApiKey(own);
      TmdbConfig.setNuvioApiKey(nuvio);
      expect(TmdbConfig.apiKey.isEmpty, owner == TmdbKeyOwner.nobody);
    }
  });

  test('a key that is kept is in force before anybody hears of it', () async {
    await open({PrefKeys.nuvioTmdbApiKey.name: _nuvio});
    final inForce = <String>[];
    container.listen(
      tmdbKeyChangesProvider,
      (_, _) => inForce.add(TmdbConfig.apiKey),
    );
    await keepTmdbKey(container.read, ' $_own ');
    await pumpEventQueue();
    expect(inForce, [_own]);
    expect(prefs.peek(PrefKeys.tmdbApiKey), _own);
    await keepTmdbKey(container.read, '');
    await pumpEventQueue();
    expect(inForce, [_own, _nuvio]);
    expect(prefs.peekRaw(PrefKeys.tmdbApiKey.name), isNull);
    expect(heard, hasLength(2));
  });

  test("Nuvio's goes for its scrapers and for the rest of the app", () async {
    await open({PrefKeys.nuvioTmdbApiKey.name: _nuvio});
    expect(TmdbConfig.apiKey, _nuvio);
    await forgetNuvioTmdbKey(container.read);
    await pumpEventQueue();
    expect(TmdbConfig.apiKey, isEmpty);
    expect(prefs.peek(PrefKeys.nuvioTmdbApiKey), isNull);
    expect(heard, hasLength(1));
  });

  test('a key that could not be stored is in force until the app closes, and '
      'says so', () async {
    SharedPreferencesAsyncPlatform.instance = _Full();
    prefs = await Preferences.open();
    container = ProviderContainer.test(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    await expectLater(keepTmdbKey(container.read, _own), throwsStateError);
    expect(TmdbConfig.apiKey, _own);
    expect(prefs.peek(PrefKeys.tmdbApiKey), _own);
  });

  group('A key is tried', () {
    late ScriptedAdapter net;

    Future<String> check(ScriptedAnswer answer) async {
      net = ScriptedAdapter()..enqueue(answer);
      container = ProviderContainer.test(
        overrides: [
          skyDioProvider.overrideWithValue(Dio()..httpClientAdapter = net),
        ],
      );
      return '${await container.read(tmdbKeyCheckProvider)(_own)}';
    }

    test('with itself, not with the one in force', () async {
      TmdbConfig.setUserApiKey(_nuvio);
      expect(
        await check(ScriptedAnswer.json({'success': true})),
        'ServiceAccepted()',
      );
      expect(net.calls.single.uri.queryParameters, {'api_key': _own});
    });

    test('and only a 401 is a no', () async {
      for (final (answer, means) in [
        (
          ScriptedAnswer.json({'success': false}, status: 401),
          'ServiceRefused(key)',
        ),
        (
          ScriptedAnswer.bytes(utf8.encode('Not here'), status: 403),
          'ServiceNotChecked(blocked, null)',
        ),
        (
          ScriptedAnswer.bytes(
            utf8.encode('<html></html>'),
            headers: {
              'content-type': ['text/html'],
            },
          ),
          'ServiceNotChecked(blocked, null)',
        ),
        (
          ScriptedAnswer.json({'success': false}),
          'ServiceNotChecked(unreadable, null)',
        ),
        (
          ScriptedAnswer.error(DioExceptionType.connectionError),
          'ServiceNotChecked(noAnswer, null)',
        ),
      ]) {
        expect(await check(answer), means);
      }
    });
  });
}
