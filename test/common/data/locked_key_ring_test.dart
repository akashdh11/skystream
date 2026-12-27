// A Linux whose key ring stays locked asks for its password once a launch, for
// what the app wants by itself. Whoever unlocks it afterwards and presses what
// needs it is heard (plan 6E): each case here is one no, an unlock that the app
// isn't told of, and a press. Every token and code is made up.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        LaneLimits,
        LaneScheduler,
        NuvioKeyUnreadable,
        NuvioSettingsVault;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider, secureStoreProvider;
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProvider;
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerAccount;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettingsNotifier, playerSettingsProvider;

import '../../app/support/test_preferences.dart';
import '../tracking/support/session_rig.dart';

/// A key ring over [inner], as the plugin shows it: it fails with the plugin's
/// code while it is locked, and counts how often the person was asked.
final class _KeyRing implements SecureStore {
  _KeyRing(this.inner);

  final SecureStore inner;
  bool isLocked = true;
  int questions = 0;

  Future<T> _open<T>(Future<T> Function() act) async {
    if (!isLocked) return act();
    questions++;
    throw PlatformException(code: 'KeyringLocked');
  }

  @override
  Future<String?> read(String key) => _open(() => inner.read(key));

  @override
  Future<void> write(String key, String value) =>
      _open(() => inner.write(key, value));

  @override
  Future<void> delete(String key) => _open(() => inner.delete(key));
}

void main() {
  late DeviceStore held;
  late _KeyRing ring;
  late Preferences prefs;
  late AppSecrets secrets;

  /// The app's secrets over [ring], as a launch on Linux makes them.
  AppSecrets launched() => secrets = AppSecrets(
    store: KeyRingStore(ring),
    copies: SecretCopies.among(prefs),
  );

  /// The app wants something by itself, and the key ring stays locked.
  Future<void> refused() => expectLater(
    secrets.read(SecureKeys.anilistAccessToken),
    throwsA(isA<PlatformException>()),
  );

  /// The one no of this launch, for something else, and then the unlock.
  Future<void> refusedThenUnlocked() async {
    await refused();
    ring.isLocked = false;
  }

  /// The app as far as debrid's setup needs it.
  ProviderContainer withDebrid() {
    final app = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        secureStoreProvider.overrideWithValue(secrets),
        extensionSchedulerProvider.overrideWithValue(
          LaneScheduler(
            limits: const LaneLimits(js: 1, cloudstream: 1, http: 4),
          ),
        ),
      ],
    );
    addTearDown(app.dispose);
    return app;
  }

  setUp(() async {
    held = DeviceStore();
    ring = _KeyRing(held);
    prefs = await testPreferences();
    launched();
  });

  group('a tracker', () {
    late SessionRig rig;

    Future<void> open(SessionRig opened) async {
      rig = opened;
      ring = _KeyRing(rig.device);
      rig.secretsOver = launched;
      await rig.launch();
    }

    sessionTest(
      "a press on its row finds the sign-in, and nothing else asks",
      () async {
        await open(await SessionRig.signedIn(Tracker.trakt));
        final session = rig.of(Tracker.trakt);
        await failureOf(rig.ask(Tracker.trakt));
        expect(session.account, TrackerAccount.stuck);

        ring.isLocked = false;
        await rig.round();
        await failureOf(rig.ask(Tracker.trakt));
        expect(await session.look(), TrackerAccount.stuck);
        expect(await session.look(pressed: true), TrackerAccount.connected);
        expect(ring.questions, 1);
      },
    );

    sessionTest(
      'one from version 2 that nobody has looked at is found',
      () async {
        await open(await SessionRig.signedIn(Tracker.trakt, looked: false));
        final session = rig.of(Tracker.trakt);
        expect(await session.look(), TrackerAccount.unknown);
        ring.isLocked = false;
        expect(await session.look(), TrackerAccount.unknown);
        expect(await session.look(pressed: true), TrackerAccount.connected);
      },
    );

    sessionTest(
      'a sign-in goes into the key ring, not into the open',
      () async {
        await open(await SessionRig.open());
        await refusedThenUnlocked();
        await rig
            .of(Tracker.simkl)
            .connected(rig.services[Tracker.simkl]!.issue());
        expect(rig.device.of(Tracker.simkl).$1, 'token 1');
        expect(secrets.unprotected, isFalse);
      },
    );

    sessionTest('a sign-out takes the sign-in out of the key ring', () async {
      await open(await SessionRig.signedIn(Tracker.trakt));
      await refusedThenUnlocked();
      await rig.of(Tracker.trakt).signOut();
      expect(rig.device.of(Tracker.trakt), (null, null, null));
      expect(secrets.owesDeletion, isFalse);
    });
  });

  test("debrid's setup is saved in the key ring, and deleted there", () async {
    final app = withDebrid();
    await refusedThenUnlocked();
    final settings = app.read(debridSettingsProvider.notifier);
    final saved = await settings.save(
      DebridProvider.realDebrid,
      'made-up-' * 3,
      unchecked: true,
      scope: CallScope(),
    );
    expect(saved, isA<DebridKept>());
    expect(held.entries.keys, contains(SecureKeys.debridApiKey));
    expect(secrets.unprotected, isFalse);

    ring.isLocked = true;
    await refusedThenUnlocked();
    expect(await settings.clear(), isA<DebridKept>());
    expect(held.entries, isEmpty);
    expect(secrets.owesDeletion, isFalse);
  });

  test("a save of debrid's that ends before it needs the key ring leaves the "
      'question unasked', () async {
    final app = withDebrid();
    await prefs.set(PrefKeys.debridMark, const DebridMark.off().text);
    await refused();
    final settings = app.read(debridSettingsProvider.notifier);
    Future<DebridSaved> save(String code, [CallScope? scope]) => settings.save(
      DebridProvider.realDebrid,
      code,
      unchecked: true,
      scope: scope ?? CallScope(),
    );
    expect(await save(''), isA<DebridNotKept>());
    expect(await settings.clear(), isA<DebridKept>());
    final closed = CallScope()..cancel();
    expect(await save('made-up-' * 3, closed), isA<DebridSaveStopped>());
    await refused();
    expect(ring.questions, 1);

    ring.isLocked = false;
    expect(await save('made-up-' * 3), isA<DebridKept>());
    expect(held.entries.keys, contains(SecureKeys.debridApiKey));
    expect(secrets.unprotected, isFalse);
  });

  for (final marked in [true, false]) {
    test("what stands of debrid is right again after a press for something else"
        '${marked ? '' : ', also where no mark says that there is a setup'}, and '
        'nobody is asked for it', () async {
      held.entries.addAll({
        SecureKeys.debridProvider: DebridProvider.realDebrid.id,
        SecureKeys.debridApiKey: 'made-up-' * 3,
      });
      if (marked) {
        await prefs.set(PrefKeys.debridMark, const DebridMark.setUp().text);
      }
      final app = withDebrid();
      app.listen(debridLookProvider, (_, _) {});
      await pumpEventQueue();
      DebridStanding standing() => app.read(debridStandingProvider);
      expect(standing(), DebridUnreadable(wasSetUp: marked));
      ring.isLocked = false;
      await refused();
      await pumpEventQueue();
      expect(standing(), isA<DebridUnreadable>(), reason: 'nobody has pressed');

      secrets.askAgain();
      await secrets.write(SecureKeys.simklAccessToken, 'made-up-one');
      await pumpEventQueue();
      expect(standing(), const DebridConnected(DebridProvider.realDebrid));
      final setup = await app.read(debridSettingsProvider.future);
      expect(setup.isConfigured, isTrue);
      expect(ring.questions, 1);
    });
  }

  group("OpenSubtitles' password", () {
    ({PlayerSettingsNotifier settings, String Function() found}) open() {
      final app = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          secureStoreProvider.overrideWithValue(secrets),
        ],
      );
      addTearDown(app.dispose);
      return (
        settings: app.read(playerSettingsProvider.notifier),
        found: () => app.read(playerSettingsProvider).requireValue.osPassword,
      );
    }

    test('is found by a press on its row, and saved in the key ring', () async {
      await prefs.set(PrefKeys.playerOsUser, 'somebody');
      held.entries[SecureKeys.playerOsPass] = 'made-up-word';
      final (:settings, :found) = open();
      await pumpEventQueue();
      expect((found(), ring.questions), ('', 1));
      ring.isLocked = false;
      await settings.findOpenSubtitlesPassword();
      expect(found() == 'made-up-word', isTrue);

      ring.isLocked = true;
      await refusedThenUnlocked();
      await settings.setOpenSubtitlesCredentials('somebody', 'made-up-other');
      expect(
        held.entries[SecureKeys.playerOsPass] == 'made-up-other',
        isTrue,
        reason: 'the new one is kept there',
      );
      ring.isLocked = true;
      await refusedThenUnlocked();
      await settings.setOpenSubtitlesCredentials('', '');
      expect(held.entries, isEmpty);
      expect((secrets.unprotected, secrets.owesDeletion), (false, false));
    });

    test("isn't asked for when only the person's own key is saved", () async {
      final (:settings, found: _) = open();
      await refused();
      await settings.setOpenSubtitlesCredentials('', '', 'made-up-own');
      await refused();
      expect(ring.questions, 1);
    });
  });

  test(
    "a scraper's passwords are saved with the key of the key ring",
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final db = AppDatabase.memory();
      addTearDown(db.close);
      await refusedThenUnlocked();
      final vault = NuvioSettingsVault(
        secrets: secrets,
        rows: NuvioSettingsStore(db),
        log: (_, {bool warning = false}) {},
      );
      await vault.save(
        ExtensionIds.nuvio('https://repo.example.test/manifest.json', 'one'),
        {'apiKey': 'made-up-' * 2},
        form: {'apiKey'},
      );
      expect(held.entries.keys, [SecureKeys.extensionValuesKey]);
      expect(secrets.unprotected, isFalse);
    },
  );

  test(
    "one Save of a scraper's asks once, also when it needs the key for an old "
    'password and for a new one',
    () async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final scraper = ExtensionIds.nuvio(
        'https://repo.example.test/manifest.json',
        'one',
      );
      NuvioSettingsVault vault() => NuvioSettingsVault(
        secrets: secrets,
        rows: NuvioSettingsStore(db),
        log: (_, {bool warning = false}) {},
      );
      ring.isLocked = false;
      await vault().save(scraper, {'token': 'made-up-gone'}, form: {'token'});

      ring.isLocked = true;
      launched();
      final next = vault();
      for (final questions in [1, 2]) {
        await expectLater(
          next.save(scraper, {'apiKey': 'made-up-new'}, form: {'apiKey'}),
          throwsA(isA<NuvioKeyUnreadable>()),
        );
        expect(ring.questions, questions, reason: 'one for each press');
      }
    },
  );
}
