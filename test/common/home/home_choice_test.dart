// Plan 3D (Task 3D-3; Ruling 3D-8, R3-20): Home's choice, the provider a
// person chose, kept in `activeProviderId` in the Home-providers view's form.
// Its first read moves v2's forms into the view's: a package name and a
// sub-provider id gain `skystream:`, a CloudStream id is already the view's,
// and v2's CloudStream note becomes the choice when there is none, or v2's
// `'__NONE__'`, and retires.
//
// Every test runs over preferences in memory (testPreferences). Every
// package, plugin and provider is made up.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart' show HomeProvider;

import '../../app/support/test_preferences.dart';
import 'support/home_fakes.dart';

const _id = 'active_provider_id';
const _name = 'active_provider_name';
const _note = 'cloudstream_home_provider';

/// A CloudStream provider's id, as v2 noted it.
const _csNote = 'cs3:a1b2c3d4e5/HomePlugin/Home Provider';

/// Each write made through [Preferences] to the choice's three keys, in order:
/// each as `(name, value)`. A write of the value already there counts too.
final class _Writes {
  _Writes(Preferences prefs) {
    for (final key in [
      PrefKeys.activeProviderId,
      PrefKeys.activeProviderName,
      PrefKeys.cloudStreamHomeProvider,
    ]) {
      // `watch` gives the value as it stands first, then one per write.
      var first = true;
      final writes = prefs.watch(key).listen((value) {
        if (first) {
          first = false;
        } else {
          log.add((key.name, value));
        }
      });
      addTearDown(writes.cancel);
    }
  }

  final log = <(String, String?)>[];
}

/// One test's choice: the container over preferences holding [stored], the
/// preferences, and the writes made through them, noted from before the
/// choice is first read. Disposed after the test.
final class _Choice {
  _Choice._(this.container, this.prefs, this.writes);

  final ProviderContainer container;
  final Preferences prefs;
  final _Writes writes;

  static Future<_Choice> over(Map<String, Object> stored) async =>
      _over(await testPreferences(stored));

  static _Choice _over(Preferences prefs) {
    final writes = _Writes(prefs);
    final container = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    return _Choice._(container, prefs, writes);
  }

  /// The choice as it stands, read first here.
  HomeChoiceState get state => container.read(homeChoiceProvider);

  HomeChoice get notifier => container.read(homeChoiceProvider.notifier);

  /// What is stored under [name] in these preferences.
  Object? stored(String name) => prefs.peekRaw(name);
}

/// Lets the writes a read started land.
Future<void> _landed() => pumpEventQueue();

void main() {
  test("homeChoiceIdOf reads the view's form as it is, and v2's into it", () {
    for (final id in [
      'skystream:pkg',
      'skystream:pkg::sub',
      'cs3:a1b2c3d4e5/P/N',
      'skystream:com.example.plugin::sub1',
      // Split at the first `::`: the rest is the sub-provider's.
      'skystream:pkg::a::b',
    ]) {
      expect(homeChoiceIdOf(id), id, reason: id);
    }
    expect(homeChoiceIdOf('pkg'), 'skystream:pkg');
    expect(
      homeChoiceIdOf('com.example.plugin::sub1'),
      'skystream:com.example.plugin::sub1',
    );
    expect(
      homeChoiceIdOf('sample.provider.alpha'),
      'skystream:sample.provider.alpha',
    );
    for (final stored in [
      'cs3:bad',
      '::sub',
      'pkg::',
      '',
      'stremio:abc',
      'skystream:',
      'skystream:pkg::',
      'cloudstream:a1b2c3d4e5/HomePlugin',
      'cs3:a1b2c3d4e5/HomePlugin/',
      // v2's "none", though it has a package name's shape.
      PrefKeys.noActiveProvider,
    ]) {
      expect(homeChoiceIdOf(stored), isNull, reason: stored);
    }
  });

  test("a choice in the view's form reads as it is, and nothing is "
      'written', () async {
    for (final id in [
      'skystream:dev.skystream.home.alpha',
      'skystream:dev.skystream.home.alpha::sub1',
      _csNote,
    ]) {
      final choice = await _Choice.over({_id: id});
      expect(choice.state, HomeChosen(id), reason: id);
      await _landed();
      expect(choice.writes.log, isEmpty, reason: id);
      expect(choice.stored(_id), id, reason: id);
    }
  });

  test("v2's package name and sub-provider id move to the view's form on "
      'the first read, and the stored value follows', () async {
    for (final (v2, view) in [
      ('sample.provider.alpha::sub1', 'skystream:sample.provider.alpha::sub1'),
      ('sample.provider.alpha', 'skystream:sample.provider.alpha'),
    ]) {
      final choice = await _Choice.over({_id: v2});
      expect(choice.state, HomeChosen(view), reason: v2);
      await _landed();
      expect(choice.stored(_id), view, reason: v2);
      expect(choice.writes.log, [(_id, view)], reason: v2);
      // In the store itself, as the next launch reads it.
      expect(
        (await Preferences.open()).peek(PrefKeys.activeProviderId),
        view,
        reason: v2,
      );
    }
  });

  test("v2's CloudStream id is already the view's", () async {
    // The v2 fixture's note, a CloudStream id in v2's form.
    const v2 = 'cs3:0123456789/SamplePlugin/Sample Provider';
    final choice = await _Choice.over({_id: v2});
    expect(choice.state, const HomeChosen(v2));
    await _landed();
    expect(choice.writes.log, isEmpty);
    expect(choice.stored(_id), v2);
  });

  test("'__NONE__' shows nothing", () async {
    final choice = await _Choice.over({_id: PrefKeys.noActiveProvider});
    expect(choice.state, const HomeShowsNothing());
    await _landed();
    expect(choice.writes.log, isEmpty);
    expect(choice.stored(_id), '__NONE__');
  });

  test('with no choice, a CloudStream note becomes the choice, and '
      'retires', () async {
    final choice = await _Choice.over({_note: _csNote});
    expect(choice.state, const HomeChosen(_csNote));
    await _landed();
    expect(choice.stored(_id), _csNote);
    expect(choice.prefs.containsRaw(_note), isFalse);
    // The choice is written before the note goes, so a launch cut between
    // the two reads the note again.
    expect(choice.writes.log, [(_id, _csNote), (_note, null)]);
  });

  test("with v2's '__NONE__', a CloudStream note wins, since v2 wrote "
      "'__NONE__' when it cleared that provider", () async {
    final choice = await _Choice.over({
      _id: PrefKeys.noActiveProvider,
      _note: _csNote,
    });
    expect(choice.state, const HomeChosen(_csNote));
    await _landed();
    expect(choice.stored(_id), _csNote);
    expect(choice.prefs.containsRaw(_note), isFalse);
    expect(choice.writes.log, [(_id, _csNote), (_note, null)]);
  });

  test('a choice and a note: the choice stands, and the note '
      'retires', () async {
    final inViewForm = await _Choice.over({
      _id: 'skystream:dev.skystream.home.alpha',
      _note: _csNote,
    });
    expect(
      inViewForm.state,
      const HomeChosen('skystream:dev.skystream.home.alpha'),
    );
    await _landed();
    expect(inViewForm.stored(_id), 'skystream:dev.skystream.home.alpha');
    expect(inViewForm.prefs.containsRaw(_note), isFalse);
    expect(inViewForm.writes.log, [(_note, null)]);

    // v2's form moves, and the note retires after it.
    final v2 = await _Choice.over({
      _id: 'sample.provider.alpha',
      _note: _csNote,
    });
    expect(v2.state, const HomeChosen('skystream:sample.provider.alpha'));
    await _landed();
    expect(v2.prefs.containsRaw(_note), isFalse);
    expect(v2.writes.log, [
      (_id, 'skystream:sample.provider.alpha'),
      (_note, null),
    ]);
  });

  test('a value that names no provider reads as no choice, and is '
      'removed', () async {
    final broken = await _Choice.over({_id: '::broken'});
    expect(broken.state, const HomeUnchosen());
    await _landed();
    expect(broken.prefs.containsRaw(_id), isFalse);
    expect(broken.writes.log, [(_id, null)]);
    expect(
      (await Preferences.open()).containsRaw(_id),
      isFalse,
      reason: 'the store itself',
    );

    // A value that is no text at all names nothing either.
    final notText = await _Choice.over({_id: true});
    expect(notText.state, const HomeUnchosen());
    await _landed();
    expect(notText.prefs.containsRaw(_id), isFalse);
  });

  test('a note that names no CloudStream provider is dropped', () async {
    final choice = await _Choice.over({_note: 'Sample Provider'});
    expect(choice.state, const HomeUnchosen());
    await _landed();
    expect(choice.prefs.containsRaw(_note), isFalse);
    expect(choice.prefs.containsRaw(_id), isFalse);
    expect(choice.writes.log, [(_note, null)]);
  });

  test('the migration runs once: a second container reads the written '
      'value as it is', () async {
    final first = await _Choice.over({
      _id: 'sample.provider.alpha',
      _note: _csNote,
    });
    expect(first.state, const HomeChosen('skystream:sample.provider.alpha'));
    await _landed();
    first.container.dispose();

    // The next launch: the preferences opened again over the same store.
    final second = _Choice._over(await Preferences.open());
    expect(second.state, const HomeChosen('skystream:sample.provider.alpha'));
    await _landed();
    expect(second.writes.log, isEmpty);
    expect(second.stored(_id), 'skystream:sample.provider.alpha');
    expect(second.prefs.containsRaw(_note), isFalse);
  });

  test('a value that the sync stores later is the choice, read as at a start, '
      'and nothing is written for it', () async {
    final choice = await _Choice.over({_id: 'skystream:pkg'});
    expect(choice.state, const HomeChosen('skystream:pkg'));
    for (final (stored, state) in [
      ('skystream:other', const HomeChosen('skystream:other')),
      // What a start would write in the view's form.
      ('dev.sample::sub', const HomeChosen('skystream:dev.sample::sub')),
      (PrefKeys.noActiveProvider, const HomeShowsNothing()),
      // What a start would remove.
      ('cs3:bad', const HomeUnchosen()),
      (_csNote, const HomeChosen(_csNote)),
      (null, const HomeUnchosen()),
    ]) {
      choice.writes.log.clear();
      await choice.prefs.setRaw(_id, stored);
      await _landed();
      expect(choice.state, state, reason: '$stored');
      expect(choice.writes.log, [(_id, stored)], reason: '$stored');
      expect(choice.stored(_id), stored);
    }
  });

  test("choose writes the view's id and the provider's name; chooseNothing "
      "writes '__NONE__' and drops the name", () async {
    final choice = await _Choice.over({});
    expect(choice.state, const HomeUnchosen());

    // The state first, then the writes.
    final chose = choice.notifier.choose(alphaSub);
    expect(choice.state, HomeChosen(alphaSub.id));
    await chose;
    expect(choice.stored(_id), 'skystream:dev.skystream.home.alpha::sub1');
    expect(choice.stored(_name), 'Alpha One');

    await choice.notifier.choose(homeCs);
    expect(choice.state, HomeChosen(homeCs.id));
    expect(choice.stored(_id), 'cs3:a1b2c3d4e5/HomePlugin/Home Provider');
    expect(choice.stored(_name), 'Home Provider');
    final reopened = await Preferences.open();
    expect(reopened.peek(PrefKeys.activeProviderId), homeCs.id);
    expect(reopened.peek(PrefKeys.activeProviderName), 'Home Provider');

    final choseNothing = choice.notifier.chooseNothing();
    expect(choice.state, const HomeShowsNothing());
    await choseNothing;
    expect(choice.stored(_id), '__NONE__');
    expect(choice.prefs.containsRaw(_name), isFalse);
    expect((await Preferences.open()).containsRaw(_name), isFalse);
  });

  test('choose refuses an entry that is not ready: a pending SkyStream entry, '
      "a failed one and CloudStream's plugin-wide entry each throw at the "
      'call, the state and both stored keys left as they were; a ready one is '
      'chosen as before', () async {
    final choice = await _Choice.over({_id: alphaBase.id, _name: 'Alpha'});
    expect(choice.state, HomeChosen(alphaBase.id));
    const delta = ExtensionId(
      ExtensionSystem.skystream,
      'dev.skystream.home.delta',
    );
    for (final entry in [
      // A SkyStream plugin's one plugin-wide entry while it loads, as the
      // view lists it at start-up: shown only if the plugin turns out to
      // have a base provider.
      const HomeProvider(
        id: 'skystream:dev.skystream.home.delta',
        plugin: delta,
        name: 'Delta',
        state: SearchableState.pending,
      ),
      // The same once its load failed.
      const HomeProvider(
        id: 'skystream:dev.skystream.home.delta',
        plugin: delta,
        name: 'Delta',
        state: SearchableState.failed,
      ),
      // CloudStream's plugin-wide entry while its plugin loads: no entry is
      // ever ready by its id, and no stored form reads it.
      HomeProvider(
        id: 'cloudstream:${homeCs.plugin.id}',
        plugin: homeCs.plugin,
        name: 'HomePlugin',
        state: SearchableState.pending,
      ),
    ]) {
      final what = '${entry.id}, ${entry.state.name}';
      Object? thrown;
      try {
        // A future given back means it didn't throw at the call.
        choice.notifier.choose(entry).ignore();
      } on ArgumentError catch (error) {
        thrown = error;
      }
      expect(thrown, isA<ArgumentError>(), reason: '$what: at the call');
      await _landed();
      expect(choice.state, HomeChosen(alphaBase.id), reason: what);
      expect(choice.stored(_id), alphaBase.id, reason: what);
      expect(choice.stored(_name), 'Alpha', reason: what);
      expect(choice.writes.log, isEmpty, reason: '$what: no write');
    }

    // A ready entry is chosen as before: the state, then both writes.
    await choice.notifier.choose(homeCs);
    expect(choice.state, HomeChosen(homeCs.id));
    expect(choice.stored(_id), homeCs.id);
    expect(choice.stored(_name), 'Home Provider');
    expect(choice.writes.log, [(_id, homeCs.id), (_name, 'Home Provider')]);
  });

  test('a choice equal to the one held notifies nobody', () async {
    final choice = await _Choice.over({_id: alphaBase.id});
    final heard = <HomeChoiceState>[];
    choice.container.listen(
      homeChoiceProvider,
      (_, next) => heard.add(next),
      fireImmediately: true,
    );
    await choice.notifier.choose(alphaBase);
    await choice.notifier.choose(alphaSub);
    await choice.notifier.chooseNothing();
    await choice.notifier.chooseNothing();
    expect(heard, [
      HomeChosen(alphaBase.id),
      HomeChosen(alphaSub.id),
      const HomeShowsNothing(),
    ]);
  });

  test('each state is equal by its kind and its id, and prints its id', () {
    // New objects, not the canonical const ones, so that == alone makes
    // each equal to its own kind.
    final made = <HomeChoiceState>[
      // ignore: prefer_const_constructors
      HomeUnchosen(),
      // ignore: prefer_const_constructors
      HomeShowsNothing(),
      HomeChosen(['skystream:', 'pkg'].join()),
    ];
    expect(made, const [
      HomeUnchosen(),
      HomeShowsNothing(),
      HomeChosen('skystream:pkg'),
    ]);
    expect(made.toSet(), hasLength(3));
    expect(made.last.hashCode, const HomeChosen('skystream:pkg').hashCode);
    expect(
      const HomeChosen('skystream:pkg'),
      isNot(const HomeChosen('skystream:other')),
    );
    expect(
      const HomeChosen(_csNote).toString(),
      'HomeChosen(cs3:a1b2c3d4e5/HomePlugin/Home Provider)',
    );
    expect(const HomeUnchosen().toString(), 'HomeUnchosen()');
    expect(const HomeShowsNothing().toString(), 'HomeShowsNothing()');
  });

  test("a chosen id's toString cuts an address in it to its host: a "
      "CloudStream id carries its provider's own name", () {
    const id = 'cs3:a1b2c3d4e5/HomePlugin/https://evil.test/k?x=1';
    final printed = const HomeChosen(id).toString();
    expect(printed, contains('evil.test'));
    expect(printed, isNot(contains('/k')));
    expect(printed, isNot(contains('x=1')));
    expect(
      printed,
      'HomeChosen(cs3:a1b2c3d4e5/HomePlugin/https://evil.test/…)',
    );
  });
}
