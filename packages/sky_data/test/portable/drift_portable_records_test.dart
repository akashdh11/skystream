import 'dart:async' show scheduleMicrotask;
import 'dart:io';
import 'dart:math' show Random;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/db/app_database.dart' show ExtensionDataCompanion;
import 'package:sky_data/src/portable/shared_records.dart';
import 'package:sky_data/src/stores/nuvio_shares.dart'
    show dropUnsharedNuvioRows;

import '../support/one_device.dart';

const _first = Profile.firstId;
const _maya = '00000000000000000000000000000001';

Bookmark _kept(String url) => Bookmark(
  url: url,
  title: 'Film',
  posterUrl: '',
  contentType: 'movie',
  addedAtMs: 1,
  madeFrom: 'card',
);

void main() {
  var now = DateTime.utc(2026, 12, 28, 12);
  void later([int minutes = 1]) => now = now.add(Duration(minutes: minutes));
  // Every look at the clock is a moment later, as in life.
  DateTime clock() => now = now.add(const Duration(milliseconds: 1));

  late OneDevice phone;
  late OneDevice tv;

  setUp(() async {
    now = DateTime.utc(2026, 12, 28, 12);
    phone = await OneDevice.open(clock: clock);
    tv = await OneDevice.open(clock: clock);
  });

  Future<OneDevice> reopened(OneDevice device, String id) =>
      OneDevice.open(clock: clock, openId: id, again: device);

  /// A profile with one bookmark on [device], under the id [_maya].
  Future<void> addMaya(OneDevice device, {String bookmark = 'm'}) async {
    await device.take([
      PortableRecord(
        kind: PortableKind.profile,
        key: _maya,
        changedAtMs: clock().millisecondsSinceEpoch,
        body: const {PortableFields.name: 'Maya'},
      ),
    ]);
    await device.files.on(_maya, (data) => device.bookmark(bookmark, on: data));
  }

  /// The sound and the subtitle that are chosen in the title at [url].
  Future<(String?, String?)> tracksOf(OneDevice device, String url) async {
    await device.data.history.warm();
    final kept = device.data.history.peekTracks(url);
    return (kept?.audio, kept?.subtitle);
  }

  group('a sync', () {
    test('brings everything of a person, whole, but for the link that was '
        'played', () async {
      await phone.data.history.saveProgress(
        HistoryEntry(
          titleUrl: 'show',
          title: 'Show',
          posterUrl: 'poster',
          bannerUrl: 'banner',
          description: 'About',
          contentType: 'series',
          provider: 'Provider',
          tmdbId: 42,
          imdbId: 'tt0042',
          source: 'stremio',
          addonUrl: 'https://addon.test/manifest.json',
          addonType: 'series',
          positionMs: 60000,
          durationMs: 1440000,
          lastStreamUrl: 'https://p.test/stream.m3u8',
          lastEpisodeUrl: 'show/e2',
          season: 1,
          episode: 2,
          episodeTitle: 'Two',
          episodePosterUrl: 'e2',
          updatedAtMs: clock().millisecondsSinceEpoch,
        ),
        episode: EpisodeProgressEntry(
          episodeUrl: 'show/e2',
          titleUrl: 'show',
          season: 1,
          episode: 2,
          episodeTitle: 'Two',
          episodePosterUrl: 'e2',
          lastStreamUrl: 'https://p.test/stream.m3u8',
          positionMs: 60000,
          durationMs: 1440000,
          updatedAtMs: clock().millisecondsSinceEpoch,
        ),
      );
      await phone.bookmark('film', title: 'फ़िल्म');
      await phone.data.episodeWatch.change({
        'show|1|1': true,
        'show|1|3': false,
      });
      await phone.data.searches.add('lighthouse');
      await tv.tell(phone);
      final told = await phone.tell(tv);
      expect(told.refused, 0);
      expect(await tv.state(), await phone.state());

      final title = (await tv.data.history.title('show'))!;
      expect(title.lastStreamUrl, isNull);
      expect(
        (title.title, title.tmdbId, title.addonUrl, title.episodeTitle),
        ('Show', 42, 'https://addon.test/manifest.json', 'Two'),
      );
      final episode = (await tv.data.history.episode('show/e2'))!;
      expect((episode.positionMs, episode.titleUrl), (60000, 'show'));
      expect((await tv.data.bookmarks.all()).single.title, 'फ़िल्म');
      expect(await tv.data.episodeWatch.get('show|1|1'), isTrue);
      expect(await tv.data.episodeWatch.get('show|1|3'), isFalse);
      // What somebody has searched for stays on the device.
      expect(await tv.data.searches.recent(), isEmpty);
    });

    test(
      'keeps the link that was played here until another episode was watched '
      'elsewhere',
      () async {
        await phone.watch('film', 5);
        await phone.tell(tv);
        expect((await tv.data.history.title('film'))!.lastStreamUrl, isNull);
        later();
        await tv.watch('film', 9);
        await tv.tell(phone);
        expect(await phone.minutesOf('film'), 9);
        expect(
          (await phone.data.history.title('film'))!.lastStreamUrl,
          'https://this.device/film',
        );
      },
    );

    test(
      'brings the tracks that were chosen in a title, and that one was taken '
      'back',
      () async {
        await phone.watch('film', 5);
        await phone.tell(tv);
        await phone.data.history.keepTracks('film', (
          audio: 'ja',
          subtitle: 'es-419 forced',
        ));
        later();
        await phone.tell(tv);
        expect(await tracksOf(tv, 'film'), ('ja', 'es-419 forced'));
        later();
        await tv.data.history.keepTracks('film', (audio: '', subtitle: 'none'));
        await tv.tell(phone);
        expect(await tracksOf(phone, 'film'), (null, 'none'));
        expect(await tv.state(), await phone.state());
      },
    );

    test('takes the place of a title along whatever its tracks are called, and '
        'leaves them alone where it says nothing of them', () async {
      await phone.watch('film', 5);
      final record = (await phone.read()).records.singleWhere(
        (it) => it.kind == PortableKind.title,
      );
      Future<MergeOutcome> take(Map<String, Object?> body) {
        later();
        return tv.take([
          PortableRecord(
            kind: record.kind,
            key: record.key,
            profile: record.profile,
            changedAtMs: clock().millisecondsSinceEpoch,
            body: body,
          ),
        ]);
      }

      // As a later version may write it.
      final told = await take({
        ...record.body!,
        'chosenAudio': 'ja {"channels": 6}',
      });
      expect(told.refused, 0);
      expect(await tv.minutesOf('film'), 5);
      expect(await tracksOf(tv, 'film'), ('ja {"channels": 6}', null));
      // As a version before it did.
      await take(
        {...record.body!, 'at': 7 * 60000}
          ..remove('chosenAudio')
          ..remove('chosenSubtitle'),
      );
      expect(await tv.minutesOf('film'), 7);
      expect(await tracksOf(tv, 'film'), ('ja {"channels": 6}', null));
    });

    test('lets the newer one stand on both, in either order', () async {
      await phone.watch('film', 5);
      later();
      await tv.watch('film', 9);
      final ofTv = (await tv.read()).records;
      final ofPhone = (await phone.read()).records;
      expect((await tv.take(ofPhone)).kept, greaterThan(0));
      await phone.take(ofTv);
      expect(
        [await phone.minutesOf('film'), await tv.minutesOf('film')],
        [9, 9],
      );
    });

    group('of a bookmark that gets its key on one device', () {
      late String id;

      /// Both have it under its card, and in a collection; the phone's gets its key.
      setUp(() async {
        await phone.data.bookmarks.addOrKeep(_kept('card'));
        id = await CollectionStore(phone.shared).make('Later', url: 'card');
        await phone.tell(tv);
        expect(await tv.bookmarks(), {'card'});
        later();
      });
      Future<void> settle(OneDevice device) =>
          device.data.bookmarks.settle('card', _kept('key'));
      Future<void> talk() async {
        for (var i = 0; i < 2; i++) {
          await phone.tell(tv);
          await tv.tell(phone);
        }
        expect(await tv.bookmarks(), await phone.bookmarks());
      }

      Future<Set<String>> having(OneDevice device) =>
          CollectionStore(device.shared).having('key');

      test('moves the other one, with its collection', () async {
        await settle(phone);
        await talk();
        expect(await tv.bookmarks(), {'key'});
        expect(await having(tv), {id});
      });

      test('makes one of the two where the other did the same', () async {
        await settle(phone);
        later();
        await settle(tv);
        await talk();
        expect(await tv.bookmarks(), {'key'});
        expect(await having(phone), {id});
      });

      test('keeps both where the other sorted it in since, until its page is '
          'opened', () async {
        await settle(phone);
        later();
        await CollectionStore(tv.shared).make('Other', url: 'card');
        await talk();
        expect(await phone.bookmarks(), {'card', 'key'});
        later();
        await settle(tv);
        await talk();
        expect(await phone.bookmarks(), {'key'});
        expect(await having(phone), hasLength(2));
      });

      test(
        'has it in the collection that the other sorted it into before, once '
        'its page is opened',
        () async {
          final other = await CollectionStore(tv.shared)
              .make('Other', url: 'card');
          later();
          await settle(phone);
          await talk();
          expect(await phone.bookmarks(), {'key'});
          later();
          await settle(phone);
          await talk();
          expect(await having(phone), {id, other});
          expect(await having(tv), {id, other});
        },
      );

      test(
        'leaves it under its key where the other took it out since',
        () async {
          await settle(phone);
          later();
          await tv.data.bookmarks.remove('card');
          await talk();
          expect(await phone.bookmarks(), {'key'});
        },
      );
    });

    test(
      'takes a deletion along, which an older change does not undo',
      () async {
        await phone.bookmark('film');
        final before = (await phone.read()).records;
        await phone.tell(tv);
        expect(await tv.bookmarks(), {'film'});
        later();
        await tv.data.bookmarks.remove('film');
        await tv.tell(phone);
        expect(await phone.bookmarks(), isEmpty);
        await phone.take(before);
        expect(await phone.bookmarks(), isEmpty);
        later();
        await phone.bookmark('film');
        await phone.tell(tv);
        expect(await tv.bookmarks(), {'film'});
      },
    );

    test('goes on where it was, with the changes since and nothing that '
        'another device brought', () async {
      for (var i = 0; i < 5; i++) {
        await phone.bookmark('b$i');
      }
      final (records: all, :next) = await phone.read();
      expect(all.where((it) => it.kind == PortableKind.bookmark), hasLength(5));
      await tv.watch('film', 3);
      await tv.tell(phone);
      expect((await phone.read(after: next)).records, isEmpty);
      await phone.data.bookmarks.remove('b3');
      await phone.bookmark('b9');
      final since = await phone.read(after: next);
      expect(
        {for (final record in since.records) record.key: record.isDeleted},
        {'b3': true, 'b9': false},
      );
      expect((await phone.read(after: since.next)).records, isEmpty);
    });

    test(
      'begins from the start with a place that is not known any more',
      () async {
        await phone.bookmark('film');
        final all = (await phone.read()).records.length;
        for (final after in [
          '',
          'nonsense',
          '{"v":2}',
          '{"v":1,"at":{"first":[9999,99,0]}}',
        ]) {
          expect((await phone.read(after: after)).records, hasLength(all));
        }
      },
    );

    test('puts a clock right that is a year ahead', () async {
      await phone.bookmark('film');
      await phone.tell(tv);
      // The TV thinks it is next year.
      final clockOfTv = ChangeLog.of(tv.shared).clock;
      clockOfTv.told(now.add(const Duration(days: 400)));
      await tv.data.bookmarks.remove('film');
      await tv.bookmark('film', title: 'From next year');
      await tv.tell(phone);
      later();
      await phone.data.bookmarks.remove('film');
      await phone.tell(tv);
      expect(await tv.bookmarks(), isEmpty);
    });

    test(
      'says what a person changed, and nothing of what a merge did',
      () async {
        final heard = <PortableKind>{};
        final listening = tv.records.changes.listen(heard.addAll);
        addTearDown(listening.cancel);
        await phone.bookmark('film');
        await phone.settings.set(PrefKeys.themeMode, 'dark');
        await phone.addon('https://addon.test/manifest.json');
        await phone.tell(tv);
        await pumpEventQueue();
        expect(heard, isEmpty);
        await tv.data.bookmarks.remove('film');
        await tv.settings.set(PrefKeys.themeMode, 'light');
        await tv.settings.set(PrefKeys.sidebarExpanded, true);
        await tv.plugins.setEnabled(plugin('a'), false);
        await pumpEventQueue();
        expect(heard, {
          PortableKind.bookmark,
          PortableKind.setting,
          PortableKind.extension,
        });
      },
    );

    test('refuses a row that makes no sense, and takes the rest', () async {
      await phone.bookmark('film');
      final good = (await phone.read()).records.firstWhere(
        (it) => it.kind == PortableKind.bookmark,
      );
      PortableRecord bad(String key, Map<String, Object?> body) =>
          PortableRecord(
            kind: good.kind,
            key: key,
            profile: _first,
            changedAtMs: good.changedAtMs,
            body: body,
          );
      final told = await tv.take([
        bad('no-title', {...good.body!}..remove('title')),
        bad('a-number', {...good.body!, 'title': 7}),
        bad('a-list', {
          ...good.body!,
          'poster': const ['x'],
        }),
        good,
      ]);
      expect(told.refused, 3);
      expect(await tv.bookmarks(), {'film'});
    });
  });

  group('settings', () {
    test(
      'of a person and of everybody go along, those of a device do not',
      () async {
        await phone.settings.set(PrefKeys.themeMode, 'dark');
        await phone.settings.set(PrefKeys.playerSubtitleLanguage, 'hi');
        await phone.settings.set(PrefKeys.downloadConcurrency, 5);
        await phone.settings.set(PrefKeys.tmdbApiKey, 'made-up');
        await tv.settings.set(PrefKeys.downloadConcurrency, 1);
        await tv.take((await phone.read()).records);
        expect(tv.settings.get(PrefKeys.themeMode), 'dark');
        expect(tv.settings.get(PrefKeys.playerSubtitleLanguage), 'hi');
        expect(tv.settings.get(PrefKeys.downloadConcurrency), 1);
        expect(tv.settings.containsRaw(PrefKeys.tmdbApiKey.name), isFalse);

        // Back to how the app comes: that is a change too.
        final next = (await phone.read()).next;
        later();
        await phone.settings.setRaw(PrefKeys.themeMode.name, null);
        final since = (await phone.read(after: next)).records;
        expect(since.single.isDeleted, isTrue);
        await tv.take(since);
        expect(tv.settings.containsRaw(PrefKeys.themeMode.name), isFalse);
      },
    );

    test('of each profile stay its own', () async {
      await addMaya(phone);
      await phone.settings.of(_maya).set(PrefKeys.playerAudioLanguage, 'ja');
      await phone.settings.set(PrefKeys.playerAudioLanguage, 'ta');
      await phone.tell(tv);
      expect(tv.settings.get(PrefKeys.playerAudioLanguage), 'ta');
      expect(tv.settings.of(_maya).get(PrefKeys.playerAudioLanguage), 'ja');
    });

    test('with a value of another kind, of nobody we know or without a profile '
        'are refused', () async {
      PortableRecord setting(String key, Object value, [String? profile]) =>
          PortableRecord(
            kind: PortableKind.setting,
            key: key,
            profile: profile,
            changedAtMs: clock().millisecondsSinceEpoch,
            body: {'value': value},
          );
      final told = await tv.take([
        setting(PrefKeys.themeMode.name, 7),
        setting('nobody_knows_this', 'x'),
        setting(PrefKeys.playerAudioLanguage.name, 'hi'),
        setting(PrefKeys.themeMode.name, 'dark', _first),
        setting(PrefKeys.downloadDirectory.name, '/elsewhere'),
        setting(PrefKeys.v2SettingsBrought.name, const ['x']),
      ]);
      expect(told.refused, 6);
      expect(tv.settings.names, isEmpty);
    });
  });

  group('a device that comes in', () {
    /// Takes [records] in as the engine does: what the others have set stands over
    /// what was set here before.
    Future<void> comeIn(List<PortableRecord> records) => tv.records.mergeIn(
      records,
      now: clock(),
      setByOthers: {
        for (final one in records)
          if (SharedRecords.looked.contains(one.kind) && !one.isDeleted) one.id,
      },
    );

    for (final hasRead in [false, true]) {
      test(
        'takes their settings, but for what somebody changes on it '
        'meanwhile${hasRead ? ', also where a sync has read before' : ''}',
        () async {
          const address = 'https://addon.test/manifest.json';
          await phone.settings.set(PrefKeys.themeMode, 'light');
          await phone.settings.set(PrefKeys.playerSubtitleLanguage, 'hi');
          await phone.settings.set(PrefKeys.playerAudioLanguage, 'ta');
          await phone.addon(address);
          final theirs = (await phone.read()).records;
          later();
          await tv.settings.set(PrefKeys.themeMode, 'dark');
          await tv.settings.set(PrefKeys.playerSubtitleLanguage, 'en');
          await tv.settings.set(PrefKeys.playerAudioLanguage, 'ja');
          await tv.addon(address);
          if (hasRead) await tv.read();
          await tv.records.noteJoining();
          later();
          await tv.settings.set(PrefKeys.themeMode, 'black');
          await tv.settings.setRaw(
            ProfileNames.own(_first, PrefKeys.playerAudioLanguage.name),
            null,
          );
          await tv.repositories.setState(
            ExtensionSystem.stremio,
            address,
            ExtensionRepository.removedState,
          );
          for (var i = 0; i < 2; i++) {
            await comeIn(theirs);
            expect(tv.settings.get(PrefKeys.themeMode), 'black');
            expect(tv.settings.get(PrefKeys.playerSubtitleLanguage), 'hi');
            expect(tv.settings.get(PrefKeys.playerAudioLanguage), isNot('ta'));
          }

          // What comes later in the same round stands too.
          later();
          await phone.settings.set(PrefKeys.playerSubtitleLanguage, 'kn');
          await comeIn((await phone.read()).records);
          expect(tv.settings.get(PrefKeys.playerSubtitleLanguage), 'kn');

          await tv.tell(phone);
          expect(phone.settings.get(PrefKeys.themeMode), 'black');
          expect(phone.settings.get(PrefKeys.playerSubtitleLanguage), 'kn');
          expect(phone.settings.get(PrefKeys.playerAudioLanguage), isNot('ta'));
          expect(
            (await phone.repositories.list(ExtensionSystem.stremio))
                .single
                .state,
            ExtensionRepository.removedState,
          );
        },
      );
    }

    test('goes by the times alone once it has told what is here', () async {
      await phone.settings.set(PrefKeys.themeMode, 'light');
      await phone.settings.set(PrefKeys.playerSubtitleLanguage, 'hi');
      final theirs = (await phone.read()).records;
      later();
      await tv.settings.set(PrefKeys.themeMode, 'dark');
      await tv.records.noteJoining();
      await comeIn([
        for (final one in theirs)
          if (one.key != PrefKeys.themeMode.name) one,
      ]);
      later();
      await tv.read();
      await tv.take(theirs);
      expect(tv.settings.get(PrefKeys.themeMode), 'dark');
      await tv.tell(phone);
      expect(phone.settings.get(PrefKeys.themeMode), 'dark');
    });

    test(
      'whose clock is wrong keeps what somebody changes on it meanwhile, and '
      'takes what is changed later',
      () async {
        for (final off in const [Duration(days: -400), Duration(days: 400)]) {
          final wrong = await OneDevice.open(clock: () => clock().add(off));
          await wrong.settings.set(PrefKeys.playerSubtitleLanguage, 'en');
          await phone.settings.set(
            PrefKeys.themeMode,
            off.isNegative ? 'light' : 'dark',
          );
          await phone.settings.set(PrefKeys.playerSubtitleLanguage, 'hi');
          await phone.read();
          await wrong.records.noteJoining();
          later();
          await wrong.settings.set(PrefKeys.themeMode, 'black');
          await wrong.settings.set(PrefKeys.playerAudioLanguage, 'ja');
          addTearDown(wrong.records.changes.listen((_) {}).cancel);
          await wrong.settings.set(PrefKeys.playerAudioLanguage, 'ta');
          await Future<void>.delayed(const Duration(milliseconds: 2300));
          later();
          final audio = off.isNegative ? 'kn' : 'te';
          await phone.settings.set(PrefKeys.playerAudioLanguage, audio);
          final theirs = (await phone.read()).records;
          await wrong.records.mergeIn(
            theirs,
            now: clock(),
            setByOthers: {
              for (final one in theirs)
                if (SharedRecords.looked.contains(one.kind)) one.id,
            },
          );
          expect(wrong.settings.get(PrefKeys.themeMode), 'black');
          expect(wrong.settings.get(PrefKeys.playerAudioLanguage), audio);
          expect(wrong.settings.get(PrefKeys.playerSubtitleLanguage), 'hi');
        }
      },
    );

    test('whose clock is wrong moves such a change once, however often the app '
        'starts before it has come in', () async {
      for (final off in const [Duration(days: -1), Duration(days: 1)]) {
        var wrong = await OneDevice.open(clock: () => clock().add(off));
        await phone.settings.set(PrefKeys.themeMode, 'light');
        await phone.settings.set(PrefKeys.playerAudioLanguage, 'ta');
        final theirs = (await phone.read()).records;
        later();
        await wrong.records.noteJoining();
        await wrong.settings.set(PrefKeys.themeMode, 'black');
        final at = now.millisecondsSinceEpoch;
        Future<int> timeOf(PrefKey<Object?> key) async =>
            (await ChangeLog.of(wrong.shared).all(PortableKind.setting)).entries
                .singleWhere((mark) => mark.key.endsWith(key.name))
                .value
                .atMs;
        Future<void> comesIn() => wrong.records.mergeIn(
          theirs,
          now: clock(),
          setByOthers: {
            for (final one in theirs)
              if (SharedRecords.looked.contains(one.kind)) one.id,
          },
        );
        for (var i = 0; i < 3; i++) {
          await comesIn();
          expect(wrong.settings.get(PrefKeys.themeMode), 'black');
          expect(await timeOf(PrefKeys.themeMode), closeTo(at, 1000));
          wrong = await OneDevice.open(
            clock: () => clock().add(off),
            again: wrong,
          );
        }
        // What is changed after such a start is stamped by the wrong clock again.
        later(60);
        await wrong.settings.set(PrefKeys.playerAudioLanguage, 'ja');
        final then = now.millisecondsSinceEpoch;
        await comesIn();
        expect(wrong.settings.get(PrefKeys.playerAudioLanguage), 'ja');
        expect(await timeOf(PrefKeys.playerAudioLanguage), closeTo(then, 1000));
        expect(await timeOf(PrefKeys.themeMode), closeTo(at, 1000));
      }
    });

    test('keeps what somebody changes in the very moment that theirs is '
        'written', () async {
      await phone.settings.set(PrefKeys.themeMode, 'light');
      await phone.settings.set(PrefKeys.playerSubtitleLanguage, 'hi');
      final copy = (await phone.read()).records;
      later();
      await phone.settings.set(PrefKeys.themeMode, 'dark');
      final news = (await phone.read()).records;
      later();
      await tv.records.noteJoining();
      var isDone = false;
      final heard = tv.settings.changes.listen((name) {
        if (isDone || name != PrefKeys.themeMode.name) return;
        isDone = true;
        scheduleMicrotask(() => tv.settings.set(PrefKeys.themeMode, 'black'));
      });
      addTearDown(heard.cancel);
      await comeIn(copy);
      expect(tv.settings.get(PrefKeys.themeMode), 'black');
      await comeIn(news);
      expect(tv.settings.get(PrefKeys.themeMode), 'black');
      await tv.tell(phone);
      expect(phone.settings.get(PrefKeys.themeMode), 'black');
    });

    test("takes their choice for an extension that the app has installed "
        'meanwhile', () async {
      final id = plugin('com.example.one');
      await phone.plugins.setInstalled(id, version: '3', name: 'One');
      await tv.records.noteJoining();
      await comeIn((await phone.read()).records);
      await tv.plugins.setInstalled(id, version: '3', name: 'One');
      later();
      await phone.plugins.setEnabled(id, false);
      await comeIn((await phone.read()).records);
      expect((await tv.plugins.get(id))!.enabled, isFalse);
    });

    test(
      'gives what is changed while it waits the time of the change, and none '
      'where it has not joined after all',
      () async {
        final other = await OneDevice.open(clock: clock);
        await phone.settings.set(PrefKeys.themeMode, 'light');
        await phone.read();
        for (final device in [tv, other]) {
          await device.records.noteJoining();
          addTearDown(device.records.changes.listen((_) {}).cancel);
        }
        await other.records.noteNotJoined();
        later();
        await tv.settings.set(PrefKeys.themeMode, 'black');
        await other.settings.set(PrefKeys.themeMode, 'black');
        await Future<void>.delayed(const Duration(milliseconds: 2300));
        Future<int> marksOn(OneDevice device) async =>
            (await ChangeLog.of(device.shared).all(PortableKind.setting))
                .length;
        expect([await marksOn(tv), await marksOn(other)], [1, 0]);
        later();
        await phone.settings.set(PrefKeys.themeMode, 'dark');
        await comeIn((await phone.read()).records);
        expect(tv.settings.get(PrefKeys.themeMode), 'dark');
      },
    );
  });

  group('repositories and extensions', () {
    const plain = 'https://addon.test/manifest.json';
    const own = 'https://addon.test/my-key/manifest.json';

    Future<List<String>> addonsOf(OneDevice device) async => [
      for (final row in await device.repositories.list(ExtensionSystem.stremio))
        if (row.state == ExtensionRepository.activeState) row.url,
    ];

    test("an add-on comes by its plain address, and one with somebody's own by "
        'name alone', () async {
      await phone.addon(plain, name: 'Plain');
      await phone.addon(own, name: 'Mine');
      final records = (await phone.read()).records;
      expect('${records.map((it) => it.toJson())}', isNot(contains('my-key')));
      final told = await tv.take(records);
      expect(told.addonsWithoutAddress, {'Mine'});
      expect(told.haveRepositoriesChanged, isTrue);
      expect(await addonsOf(tv), [plain]);

      // Typed there by hand, it is the same one, and goes with it.
      await tv.addon(own, name: 'Mine');
      later();
      await phone.repositories.setState(
        ExtensionSystem.stremio,
        own,
        ExtensionRepository.removedState,
      );
      await phone.tell(tv);
      expect(await addonsOf(tv), [plain]);
    });

    test("one that is removed goes elsewhere too, and its own new name is no "
        "person's change", () async {
      const address = 'https://repository.test/repo.json';
      final added = now;
      ExtensionRepository row({String? name}) => ExtensionRepository(
        system: ExtensionSystem.cloudstream,
        url: address,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        name: name,
        addedAt: added,
      );
      await phone.repositories.upsert(row());
      await phone.tell(tv);
      final next = (await phone.read()).next;
      await phone.repositories.upsert(row(name: 'Its name'));
      expect((await phone.read(after: next)).records, isEmpty);
      later();
      await phone.repositories.remove(ExtensionSystem.cloudstream, address);
      final since = (await phone.read(after: next)).records;
      expect(since, hasLength(1));
      await tv.take(since);
      expect(
        (await tv.repositories.list(ExtensionSystem.cloudstream))
            .where((it) => it.state == ExtensionRepository.activeState),
        isEmpty,
      );
      later();
      await phone.repositories.upsert(row());
      await phone.tell(tv);
      expect(
        (await tv.repositories.list(ExtensionSystem.cloudstream)).single.state,
        ExtensionRepository.activeState,
      );
    });

    test(
      'an extension is wanted until it is there, and never again once it was '
      'uninstalled here',
      () async {
        final id = plugin('com.example.one');
        await phone.plugins.setInstalled(id, version: '3', name: 'One');
        await phone.plugins.setEnabled(id, false);
        final records = (await phone.read()).records;
        expect((await tv.take(records)).wantedExtensions, {id});
        expect((await tv.take(records)).wantedExtensions, {id});
        expect((await tv.plugins.get(id))!.enabled, isFalse);
        expect((await tv.plugins.get(id))!.installed, isFalse);
        await tv.plugins.setInstalled(id, version: '3');
        expect((await tv.take(records)).wantedExtensions, isEmpty);
        await tv.read();
        later();
        await tv.plugins.setUninstalled(id);
        await tv.read();
        later();
        await phone.plugins.setEnabled(id, true);
        expect((await phone.tell(tv)).wantedExtensions, isEmpty);
        // It is still there on the phone.
        await tv.tell(phone);
        expect((await phone.plugins.get(id))!.installed, isTrue);
      },
    );

    test('one that is wanted says what stands for the repository it came from, '
        'and never its address', () async {
      const address = 'https://repository.test/my-key/repo.json';
      final from = plugin('com.example.from'), bare = plugin('com.example.no');
      await phone.plugins.setInstalled(
        from,
        version: '1',
        repositoryUrl: address,
      );
      await phone.plugins.setInstalled(bare, version: '1');
      final read = await phone.read();
      expect(
        '${read.records.map((it) => it.toJson())}',
        isNot(contains('my-key')),
      );
      final told = await tv.take(read.records);
      expect(told.wantedExtensions, {from, bare});
      expect(told.wantedFrom, {from: removedKeyOf(address)});

      // An update that came from elsewhere is nobody's change.
      later();
      await phone.plugins.setInstalled(
        from,
        version: '1',
        repositoryUrl: 'https://elsewhere.test/repo.json',
      );
      expect((await phone.read(after: read.next)).records, isEmpty);

      final odd = read.records.firstWhere((it) => it.key.endsWith('.from'));
      expect(
        (await tv.take([
          odd.at(odd.changedAtMs, {...odd.body!, 'from': address}),
        ])).wantedFrom,
        isEmpty,
      );
    });
  });

  group('profiles', () {
    test(
      'come with what is theirs, whichever is open, and go on from there',
      () async {
        await addMaya(phone);
        await phone.bookmark('of-the-first');
        await phone.tell(tv);
        expect((await tv.profiles.list()).last.name, 'Maya');
        expect(await tv.bookmarks(_maya), {'m'});
        expect(await tv.bookmarks(), {'of-the-first'});

        final next = (await tv.read()).next;
        tv = await reopened(tv, _maya);
        await tv.bookmark('second');
        await tv.files.on(_first, (data) => tv.bookmark('third', on: data));
        final since = await tv.read(after: next);
        expect(
          {for (final record in since.records) (record.profile, record.key)},
          {(_maya, 'second'), (_first, 'third')},
        );
        tv = await reopened(tv, _first);
        expect((await tv.read(after: since.next)).records, isEmpty);
        await phone.take(since.records);
        expect(await phone.bookmarks(_maya), {'m', 'second'});
      },
    );

    test('that were deleted go with everything, and a late row of theirs does '
        'not bring them back', () async {
      await addMaya(phone);
      await phone.tell(tv);
      await tv.settings.of(_maya).set(PrefKeys.playerAudioLanguage, 'ja');
      final secret = ProfileNames.own(_maya, SecureKeys.traktAccessToken);
      tv.secrets.values[secret] = 'made-up';
      tv.secrets.values[SecureKeys.traktAccessToken] = 'of the first';
      final late = (await tv.read()).records;
      later();
      await phone.profiles.remove(_maya);
      final told = await phone.tell(tv);
      expect(told.isOpenProfileGone, isFalse);
      expect(await tv.profiles.list(), hasLength(1));
      expect(tv.files.has(_maya), isFalse);
      expect(tv.settings.names, isEmpty);
      expect(tv.secrets.values.keys, [SecureKeys.traktAccessToken]);
      expect((await phone.take(late)).refused, greaterThan(0));
      expect(await phone.profiles.list(), hasLength(1));
      expect(phone.files.has(_maya), isFalse);
    });

    test(
      'that are open while they are deleted elsewhere stay until their pages '
      'are gone',
      () async {
        await addMaya(phone);
        await phone.tell(tv);
        tv = await reopened(tv, _maya);
        later();
        await phone.profiles.remove(_maya);
        final told = await phone.tell(tv);
        expect(told.isOpenProfileGone, isTrue);
        expect(await tv.bookmarks(_maya), {'m'});
        expect(await tv.profiles.list(), hasLength(1));
        tv = await reopened(tv, _first);
        await tv.erase(_maya);
        expect(tv.files.has(_maya), isFalse);
      },
    );

    test('are made for rows that come before them', () async {
      await addMaya(phone);
      final records = (await phone.read()).records;
      final rows = [
        for (final record in records)
          if (record.profile == _maya) record,
      ];
      await tv.take(rows);
      expect((await tv.profiles.list()).last.name, isNull);
      expect(await tv.bookmarks(_maya), {'m'});
      await tv.take(records);
      expect((await tv.profiles.list()).last.name, 'Maya');
      // The other device had it first: nothing of this one's making wins.
      await tv.tell(phone);
      expect((await phone.profiles.list()).last.name, 'Maya');
    });

    test("a lock is on every device with its own time, whatever else is the "
        "profile's", () async {
      await addMaya(phone);
      await phone.tell(tv);
      later();
      await phone.profiles.setPin(_maya, '1234');
      later();
      await tv.profiles.rename(_maya, 'M');
      final ofPhone = (await phone.read()).records;
      await tv.tell(phone);
      await tv.take(ofPhone);
      for (final device in [phone, tv]) {
        final maya = (await device.profiles.list()).last;
        expect((maya.name, maya.hasPin), ('M', true));
        expect(await device.profiles.checkPin(_maya, '1234'), isA<PinRight>());
      }
      later();
      await tv.profiles.setPin(_maya, null);
      await tv.tell(phone);
      expect((await phone.profiles.list()).last.hasPin, isFalse);
    });
  });

  group('a backup', () {
    Stream<List<PortableRecord>> pages(List<PortableRecord> records) async* {
      for (var i = 0; i < records.length; i += 3) {
        yield records.sublist(
          i,
          i + 3 > records.length ? records.length : i + 3,
        );
      }
    }

    Future<MergeOutcome> restore(
      OneDevice on,
      List<PortableRecord> records, {
      bool replaces = false,
      bool isUndo = false,
      Set<PortableKind>? kinds,
      Set<String>? profiles,
    }) => on.records.restore(
      pages(records),
      kinds: kinds ?? PortableKind.values.toSet(),
      replaces: replaces,
      isUndo: isUndo,
      profiles: profiles,
      now: clock(),
    );

    Future<List<PortableRecord>> file(
      OneDevice of, {
      PortableScope scope = PortableScope.sealedFile,
      Set<String> unlocked = const {},
    }) async => (await of.read(scope: scope, unlocked: unlocked)).records;

    test('"Keep and add" keeps what is newer here, and brings back what was '
        'deleted, for the other devices too', () async {
      await phone.bookmark('film');
      await phone.watch('film', 5);
      final backup = await file(phone);
      await phone.tell(tv);
      final next = (await phone.read()).next;
      later();
      await phone.data.bookmarks.remove('film');
      await phone.watch('film', 9);
      await phone.bookmark('new');
      await phone.tell(tv);
      later();
      await restore(phone, backup);
      expect(await phone.bookmarks(), {'film', 'new'});
      expect(await phone.minutesOf('film'), 9);
      await tv.take((await phone.read(after: next)).records);
      expect(await tv.bookmarks(), {'film', 'new'});
    });

    // The bookmark of a title that hadn't loaded yet when it was pressed goes from
    // its card's address to the title's own key (`BookmarkStore.settle`).
    test(
      'from before a bookmark got its key brings it under its card again, and '
      'its page makes one of the two',
      () async {
        await phone.data.bookmarks.addOrKeep(_kept('card'));
        final backup = await file(phone);
        later();
        await phone.data.bookmarks.settle('card', _kept('key'));
        later();
        await restore(phone, backup);
        expect(await phone.bookmarks(), {'card', 'key'});
        await phone.data.bookmarks.settle('card', _kept('key'));
        expect(await phone.bookmarks(), {'key'});
        later();
        await restore(phone, backup, replaces: true);
        expect(await phone.bookmarks(), {'card'});
        await phone.data.bookmarks.settle('card', _kept('key'));
        expect(await phone.bookmarks(), {'key'});
      },
    );

    test('"Replace" leaves what the backup has, on the other devices too, and '
        'keeps to the kinds that were chosen', () async {
      for (var i = 0; i < 7; i++) {
        await phone.bookmark('b$i');
      }
      await phone.watch('film', 5);
      final backup = await file(phone);
      later();
      await phone.data.bookmarks.remove('b1');
      await phone.bookmark('new');
      await phone.watch('film', 9);
      await phone.watch('other', 1);
      await phone.tell(tv);
      later();
      final told = await restore(
        phone,
        backup,
        replaces: true,
        kinds: {PortableKind.bookmark},
      );
      expect(told.removed, 1);
      expect(await phone.bookmarks(), {for (var i = 0; i < 7; i++) 'b$i'});
      expect(await phone.minutesOf('film'), 9);
      expect(await phone.minutesOf('other'), 1);
      await phone.tell(tv);
      expect(await tv.bookmarks(), await phone.bookmarks());
    });

    test(
      '"Replace" deletes a profile that the backup lacks, unless it is locked '
      'or others were named',
      () async {
        await phone.bookmark('film');
        final backup = await file(phone);
        await addMaya(phone);
        await phone.profiles.setPin(_maya, '1234');
        await restore(phone, backup, replaces: true);
        expect(await phone.profiles.list(), hasLength(2));
        await phone.profiles.setPin(_maya, null);
        await restore(phone, backup, replaces: true, profiles: {_first});
        expect(await phone.profiles.list(), hasLength(2));
        await restore(phone, backup, replaces: true);
        expect(await phone.profiles.list(), hasLength(1));
        expect(phone.files.has(_maya), isFalse);
        expect(await phone.bookmarks(), {'film'});
      },
    );

    test(
      'has a locked profile only when it is named, and an open file no lock, '
      'no key, no sign-in and no address',
      () async {
        await addMaya(phone);
        await phone.profiles.setPin(_maya, '1234');
        await phone.addon('https://addon.test/manifest.json');
        await phone.settings.set(PrefKeys.tmdbApiKey, 'made-up-key');
        phone.secrets.values
          ..[SecureKeys.debridProvider] = 'service'
          ..[SecureKeys.debridApiKey] = 'made-up-key'
          ..[ProfileNames.own(_maya, SecureKeys.traktAccessToken)] =
              'made-up-key';
        bool isMayas(PortableRecord it) =>
            it.key == _maya || it.profile == _maya;

        // One record says that it isn't there, and nothing else.
        final left = (await file(phone)).where(isMayas).single;
        expect(left.isLeftOut, isTrue);
        expect(left.body, hasLength(1));
        final open = await file(
          phone,
          scope: PortableScope.openFile,
          unlocked: {_maya},
        );
        expect(open.where(isMayas), hasLength(2));
        final text = '${open.map((it) => it.toJson())}';
        for (final hidden in ['made-up-key', 'addon.test', 'lock', 'salt']) {
          expect(text, isNot(contains(hidden)));
        }

        final sealed = await file(phone, unlocked: {_maya});
        await restore(tv, sealed);
        expect((await tv.profiles.list()).last.hasPin, isTrue);
        expect(await tv.profiles.checkPin(_maya, '1234'), isA<PinRight>());
        expect(tv.settings.get(PrefKeys.tmdbApiKey), 'made-up-key');
        expect(tv.secrets.values, phone.secrets.values);
      },
    );

    test(
      'says that it is short of a sign-in that the store does not give',
      () async {
        phone.secrets.answers = false;
        final page = await phone.records.read(
          scope: PortableScope.sealedFile,
          now: clock(),
        );
        expect((page.isShort, page.isLast), (true, true));
        final open = await phone.records.read(
          scope: PortableScope.openFile,
          now: clock(),
        );
        expect(open.isShort, isFalse);
      },
    );

    test('keeps a sign-in that is here with "Keep and add", and takes its own '
        'whole with "Replace"', () async {
      phone.secrets.values
        ..[SecureKeys.traktAccessToken] = 'new'
        ..[SecureKeys.traktRefreshToken] = 'new too';
      final backup = await file(phone);
      tv.secrets.values
        ..[SecureKeys.traktAccessToken] = 'old'
        ..[SecureKeys.traktTokenExpiresAt] = '7';
      expect((await restore(tv, backup)).haveSecretsChanged, isFalse);
      expect(tv.secrets.values[SecureKeys.traktAccessToken], 'old');
      final told = await restore(tv, backup, replaces: true);
      expect(told.haveSecretsChanged, isTrue);
      expect(tv.secrets.values, phone.secrets.values);
    });

    test('goes on where the secure store does not answer, and says how many '
        'it refused', () async {
      await phone.bookmark('film');
      await phone.extensionData.set('one:key', 'value');
      phone.secrets.values
        ..[SecureKeys.traktAccessToken] = 'made-up'
        ..[SecureKeys.playerOsPass] = 'made-up'
        ..[SecureKeys.extensionValuesKey] = 'made-up';
      final backup = await file(phone);
      final before = await file(tv);
      tv.secrets.answers = false;
      for (final replaces in [false, true]) {
        final told = await restore(tv, backup, replaces: replaces);
        // The second time the extension has settings here, and nobody can tell
        // whether they are of the same one.
        expect(told.refused, replaces ? 4 : 3);
        expect(await tv.bookmarks(), {'film'});
        expect(await tv.extensionData.get('one:key'), 'value');
      }
      await restore(tv, before, replaces: true, isUndo: true);
      expect(await tv.bookmarks(), isEmpty);
      expect(tv.secrets.values, isEmpty);
    });

    test('leaves the sign-in that was here where the store fails halfway '
        'through the new one', () async {
      phone.secrets.values
        ..[SecureKeys.debridProvider] = 'new'
        ..[SecureKeys.debridApiKey] = 'new'
        ..[SecureKeys.debridUsername] = 'new';
      await phone.settings.set(PrefKeys.debridMark, 'new');
      final backup = await file(phone);
      final own = {
        SecureKeys.debridProvider: 'old',
        SecureKeys.debridUsername: 'old',
      };
      tv.secrets.values.addAll(own);
      tv.secrets.closed.add(SecureKeys.debridApiKey);
      await tv.settings.set(PrefKeys.debridMark, 'old');
      final told = await restore(tv, backup, replaces: true);
      expect(told.refused, 1);
      expect(tv.secrets.values, own);
      expect(tv.settings.peek(PrefKeys.debridMark), 'old');

      // Nor can the old one be put back: then there is none.
      tv.secrets.closed.add(SecureKeys.debridProvider);
      await restore(tv, backup, replaces: true);
      expect(tv.secrets.values, isEmpty);
      expect(tv.settings.peek(PrefKeys.debridMark), isNull);
    });

    test('that is undone leaves everything as it was, a sign-in, a lock and a '
        'profile that it had brought too', () async {
      await addMaya(phone);
      await phone.profiles.setPin(_maya, '1234');
      await phone.profiles.setPin(_first, '4321');
      await phone.bookmark('film');
      await phone.settings.set(PrefKeys.themeMode, 'dark');
      await phone.settings.set(PrefKeys.tmdbApiKey, 'made-up');
      await phone.plugins.setInstalled(plugin('one'), version: '1');
      await phone.plugins.setPinned(plugin('one'), true);
      await phone.extensionData.set('one:key', 'value');
      phone.secrets.values
        ..[SecureKeys.traktAccessToken] = 'made-up'
        ..[SecureKeys.playerOsPass] = 'made-up';
      final backup = await file(phone, unlocked: {_maya, _first});

      await tv.bookmark('own');
      await tv.settings.set(PrefKeys.language, 'hi');
      final before = await file(tv);
      await restore(tv, backup, replaces: true);
      expect(await tv.bookmarks(), {'film'});
      expect(await tv.profiles.list(), hasLength(2));
      expect((await tv.profiles.list()).first.hasPin, isTrue);
      expect(tv.secrets.values, hasLength(2));
      expect(await tv.extensionData.get('one:key'), 'value');

      await restore(tv, before, replaces: true, isUndo: true);
      expect(await tv.bookmarks(), {'own'});
      expect((await tv.profiles.list()).single.hasPin, isFalse);
      expect(tv.files.has(_maya), isFalse);
      expect(tv.secrets.values, isEmpty);
      expect(tv.settings.names, {PrefKeys.language.name});
      expect((await tv.plugins.get(plugin('one')))?.pinned ?? false, isFalse);
      expect(await tv.extensionData.get('one:key'), isNull);
    });

    test('that is undone gives a Nuvio repository back its settings, and what '
        'v2 had left for it, but for what somebody has set since', () async {
      const address = 'https://nuvio.test/manifest.json';
      final slug = ExtensionIds.nuvioSlug(address);
      Future<Map<String, String>> rows() async => {
        for (final row in await tv.shared.select(tv.shared.extensionData).get())
          if (row.key.contains('nuvio/') || row.key.length > '/shared/'.length)
            row.key: row.value,
      };
      // Past the store, which refuses the app's own keys.
      var at = 0;
      Future<void> set(String key, String value, {String? owner}) => tv.shared
          .into(tv.shared.extensionData)
          .insertOnConflictUpdate(
            ExtensionDataCompanion.insert(
              key: key,
              value: value,
              owner: Value(owner ?? key),
              updatedAtMs: ++at,
            ),
          );
      ExtensionRepository repository() => ExtensionRepository(
        system: ExtensionSystem.nuvio,
        url: address,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: clock(),
      );

      await phone.bookmark('film');
      final backup = await file(phone);
      await tv.repositories.upsert(repository());
      await set('/shared/', '');
      await set('/shared/$slug', '\n"old"\n', owner: '/shared/');
      await set('nuvio/old', 'left by v2');
      for (final id in ['one', 'two']) {
        await set('/nuvio/$slug/$id', id, owner: '/nuvio/$slug');
      }
      final all = await rows();
      expect(all, hasLength(4));
      final before = await file(tv);

      for (final isLate in [false, true]) {
        later();
        await restore(tv, backup, replaces: true);
        expect(
          (await tv.repositories.list(ExtensionSystem.nuvio)).single.state,
          ExtensionRepository.removedState,
        );
        if (isLate) await dropUnsharedNuvioRows(tv.shared);
        expect(await rows(), isLate ? isEmpty : {'nuvio/old': 'left by v2'});
        later();
        if (isLate) {
          // Somebody has added it again meanwhile.
          await tv.repositories.upsert(repository());
          await set('/nuvio/$slug/two', 'own', owner: '/nuvio/$slug');
        }
        await restore(tv, before, replaces: true, isUndo: true);
        expect(
          (await tv.repositories.list(ExtensionSystem.nuvio)).single.state,
          ExtensionRepository.activeState,
        );
        expect(await rows(), {...all, if (isLate) '/nuvio/$slug/two': 'own'});
      }
    });

    test('that is undone leaves what somebody has set, typed or signed in to '
        'since, also where the backup had something of it', () async {
      const deviceOwn = PrefKeys.playerNightMode;
      await phone.bookmark('film');
      final small = await file(phone);
      await phone.settings.set(PrefKeys.tmdbApiKey, 'of the backup');
      await phone.extensionData.set('one:key', 'of the backup');
      await phone.extensionData.set('one:other', 'of the backup');
      phone.secrets.values[SecureKeys.playerOsPass] = 'made-up';
      final large = await file(phone);

      await tv.extensionData.set('two:key', 'before');
      await tv.settings.set(PrefKeys.tmdbApiKey, 'before');
      tv.secrets.values[SecureKeys.traktAccessToken] = 'before';
      for (final backup in [small, large]) {
        for (final replaces in [false, true]) {
          final before = await file(tv);
          later();
          await restore(tv, backup, replaces: replaces);
          later();
          final own = '$replaces ${backup.length}';
          await tv.settings.set(deviceOwn, replaces);
          await tv.settings.set(PrefKeys.tmdbApiKey, own);
          await tv.extensionData.set('one:key', own);
          await tv.extensionData.set('two:key', own);
          tv.secrets.values
            ..[SecureKeys.traktAccessToken] = own
            ..[SecureKeys.simklAccessToken] = own;
          later();
          await restore(tv, before, replaces: true, isUndo: true);
          expect(await tv.bookmarks(), isEmpty);
          expect(tv.settings.get(deviceOwn), replaces);
          expect(tv.settings.get(PrefKeys.tmdbApiKey), own);
          expect(await tv.extensionData.get('one:key'), own);
          expect(await tv.extensionData.get('one:other'), isNull);
          expect(await tv.extensionData.get('two:key'), own);
          expect(tv.secrets.values, {
            SecureKeys.traktAccessToken: own,
            SecureKeys.simklAccessToken: own,
          });
        }
      }
    });
  });

  test(
    'three devices that tell each other everything in any order end with the '
    'same',
    () async {
      for (final seed in [1, 2, 3, 4]) {
        final random = Random(seed);
        final devices = [
          for (var i = 0; i < 3; i++) await OneDevice.open(clock: clock),
        ];
        final after = <(int, int), String?>{};
        T oneOf<T>(List<T> all) => all[random.nextInt(all.length)];
        Future<void> tell(int from, int to) async {
          final (:records, :next) = await devices[from].read(
            after: after[(from, to)],
            most: 1 + random.nextInt(20),
          );
          records.shuffle(random);
          expect((await devices[to].take(records)).refused, 0);
          after[(from, to)] = next;
        }

        for (var step = 0; step < 120; step++) {
          final device = oneOf(devices);
          final title = 't${random.nextInt(5)}';
          switch (random.nextInt(10)) {
            case 0 || 1:
              await device.watch(title, 1 + random.nextInt(90));
            case 2:
              await device.data.history.remove(title);
            case 3:
              await device.bookmark(title, title: 'Step $step');
            case 4:
              await device.data.bookmarks.remove(title);
            case 5:
              await device.data.episodeWatch.change({title: random.nextBool()});
            case 6:
              await device.settings.set(
                PrefKeys.themeMode,
                oneOf(['dark', 'light', 'system']),
              );
            case 7:
              await device.profiles.rename(_first, 'Step $step');
            case 8:
              await device.plugins.setEnabled(plugin(title), random.nextBool());
            case _:
              final from = random.nextInt(3);
              await tell(from, (from + 1 + random.nextInt(2)) % 3);
          }
        }
        // What each one brought is told on by nobody else, so all tell all.
        for (var from = 0; from < 3; from++) {
          for (var to = 0; to < 3; to++) {
            if (from != to) await tell(from, to);
          }
        }
        final first = await devices.first.state();
        expect(first, isNotEmpty);
        for (final device in devices.skip(1)) {
          expect(await device.state(), first, reason: 'seed $seed');
        }
      }
    },
  );

  test(
    'no record, page or outcome says in its text what somebody watches',
    () async {
      await phone.bookmark(
        'https://p.test/secret-title',
        title: 'Secret title',
      );
      final page = await phone.records.read(
        scope: PortableScope.sync,
        now: clock(),
      );
      expect('${page.records}', isNot(contains('ecret')));
      expect(page.next, isNot(contains('ecret')));
    },
  );

  test('with one profile there is one file', () async {
    await phone.bookmark('film');
    await phone.read();
    await phone.read(scope: PortableScope.sealedFile);
    expect(
      [
        for (final file in phone.directory.listSync().whereType<File>())
          file.uri.pathSegments.last,
      ].where((name) => name.endsWith('.db')),
      ['skystream.db'],
    );
  });
}
