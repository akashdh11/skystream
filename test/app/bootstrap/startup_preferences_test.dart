// Task 1G-13: StartupPreferences, the five start-up switches read from the
// preferences, and what applying them sets for the process. Plan 3A added
// Nuvio's TMDB key, which applying mirrors behind the person's (Ruling 3A-26),
// logging nothing as it does. Every key is made up, and the keys' cases compare
// them as truth values, printing none.
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:skystream/app/bootstrap/startup_preferences.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/domain/qoe_log.dart' show QoeLog;

import '../../support/test_logging.dart';
import '../support/test_preferences.dart';

/// For the rest of the test: talker's history empty and `debugPrint` silent,
/// so that a line start-up logged is neither missed nor printed.
void _quietLog() {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  talker.cleanHistory();
  addTearDown(talker.cleanHistory);
}

void main() {
  test('reads the five start-up switches with their v2 defaults', () async {
    final p = StartupPreferences.read(await testPreferences());
    expect(
      [
        p.devQoeLog,
        p.alwaysOnTop,
        p.fullScreenMode,
        p.tmdbApiKey,
        p.nuvioTmdbApiKey,
      ],
      [false, false, false, null, null],
    );
  });
  test('applyToProcess sets the QoE switch and the saved TMDB key', () async {
    addTearDown(() {
      QoeLog.writeToAppLog = false;
      TmdbConfig.setUserApiKey(null);
    });
    StartupPreferences.read(
      await testPreferences({'dev_qoe_log': true, 'tmdb_api_key': 'k'}),
    ).applyToProcess();
    expect([QoeLog.writeToAppLog, TmdbConfig.apiKey], [true, 'k']);
  });

  test(
    'reads what is saved: Stay on Top, Full screen mode and the key',
    () async {
      final p = StartupPreferences.read(
        await testPreferences({
          'dev_qoe_log': true,
          'always_on_top': true,
          'full_screen_mode': true,
          'tmdb_api_key': 'k',
        }),
      );
      expect(
        [p.devQoeLog, p.alwaysOnTop, p.fullScreenMode, p.tmdbApiKey],
        [true, true, true, 'k'],
      );
    },
  );

  test('applyToProcess turns the QoE switch off and drops the saved key when '
      'none is saved', () async {
    addTearDown(() {
      QoeLog.writeToAppLog = false;
      TmdbConfig.setUserApiKey(null);
    });
    QoeLog.writeToAppLog = true;
    TmdbConfig.setUserApiKey('old');
    StartupPreferences.read(await testPreferences()).applyToProcess();
    expect(QoeLog.writeToAppLog, isFalse);
    expect(TmdbConfig.usingUserApiKey, isFalse);
  });

  test("applyToProcess mirrors Nuvio's key into TmdbConfig, behind the "
      "person's", () async {
    // Distinctive, so that a line holding either is plain to find.
    const nuvio = 'made-up-nuvio-key-3a8-mirror';
    const person = 'made-up-person-key-3a8-mirror';
    _quietLog();
    addTearDown(() {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
    });
    // Each apply starts from no key at all, so it shows what it set itself.
    Future<void> apply(Map<String, Object> saved) async {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
      StartupPreferences.read(await testPreferences(saved)).applyToProcess();
    }

    await apply({'nuvio_tmdb_api_key': nuvio});
    expect(TmdbConfig.apiKey == nuvio, isTrue, reason: "Nuvio's, alone saved");
    await apply({'nuvio_tmdb_api_key': nuvio, 'tmdb_api_key': person});
    expect(
      TmdbConfig.apiKey == person,
      isTrue,
      reason: "the person's, ahead of Nuvio's",
    );
    // Nuvio's is mirrored all the same, behind the person's.
    TmdbConfig.setUserApiKey(null);
    expect(TmdbConfig.apiKey == nuvio, isTrue, reason: "Nuvio's, behind it");
    // Start-up logs nothing as it mirrors: neither key, nor that one changed.
    expect(talker.history.length, 0, reason: 'lines start-up logged');
    expectLogHoldsNone([nuvio, person]);
  });

  test("applyToProcess drops Nuvio's key when none is saved", () async {
    const stale = 'made-up-nuvio-key-3a8-stale';
    _quietLog();
    addTearDown(() => TmdbConfig.setNuvioApiKey(null));
    TmdbConfig.setNuvioApiKey(stale);
    StartupPreferences.read(await testPreferences()).applyToProcess();
    expect(TmdbConfig.usingUserApiKey, isFalse);
    // Nor does it log that it dropped one.
    expect(talker.history.length, 0, reason: 'lines start-up logged');
    expectLogHoldsNone([stale]);
  });
}
