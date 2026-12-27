// What the player says before its first picture, and what a press may be: the
// phases, their one line, the rows, and where a TV's focus is.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show UnplayableReason;
import 'package:skystream/common/sources/source_row.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show StreamResolutionException, StreamResolutionFailure;
import 'package:skystream/features/player/domain/torrent_files.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:skystream/l10n/generated/app_localizations_ja.dart';

final _l10n = AppLocalizationsEn();

const _rows = [
  StartupRow(
    label: 'Orbit · 1080p',
    reachability: SourceReachability.notVideo,
    playState: SourcePlayState.failed,
  ),
  StartupRow(
    label: 'Nimbus · 2160p',
    reachability: SourceReachability.reachable,
    playState: SourcePlayState.opening,
  ),
  StartupRow(label: 'Lumen · 1080p', reachability: SourceReachability.checking),
];

const _videos = [
  TorrentFile(index: 4, name: 'Show.S01E01.mkv', sizeBytes: 1288490189),
  TorrentFile(index: 7, name: 'Show.S01E02.mkv'),
];

const _needsYou = StartupCheck(
  'nimbus.example needs a quick check',
  needsPerson: true,
);

StartupModel _model(
  StartupFacts facts, {
  DeviceClass device = DeviceClass.phone,
}) => StartupModel.of(facts, _l10n, device: device);

List<StartupAction> _actionsOf(StartupModel model) => [
  for (final (:action, label: _) in model.buttons) action,
];

const _vlc = StartupPlayer(id: 'vlc', name: 'VLC');
const _mx = StartupPlayer(id: 'mx', name: 'MX Player');

/// `rtmp` on Android, whose player has only `http`.
const _rtmp = UnsupportedSourceFailure('no extractor');

StartupModel _failed(
  List<StartupPlayer> players, {
  PlayerFailure? failure = _rtmp,
  bool failed = true,
  StartupRefused? refused,
}) => _model(
  StartupFacts(
    failed: failed,
    failure: failure,
    canRetry: true,
    players: players,
    refused: refused,
  ),
);

/// The same with a remote.
StartupModel _tv(StartupFacts facts) => _model(facts, device: DeviceClass.tv);

void main() {
  group('the phase, and its line', () {
    for (final (name, facts, phase, line) in [
      (
        'nothing is known yet',
        const StartupFacts(),
        StartupPhase.waiting,
        'Loading…',
      ),
      (
        'a plugin is asked',
        const StartupFacts(status: 'Getting sources from Nimbus…'),
        StartupPhase.waiting,
        'Getting sources from Nimbus…',
      ),
      (
        'a hidden page tries the check of a site',
        const StartupFacts(
          status: 'Getting sources from Nimbus…',
          check: StartupCheck('Checking nimbus.example automatically… 7 s'),
        ),
        StartupPhase.waiting,
        'Checking nimbus.example automatically… 7 s',
      ),
      (
        'the check needs a person',
        const StartupFacts(
          status: 'Getting sources from Nimbus…',
          check: _needsYou,
        ),
        StartupPhase.needsYou,
        'nimbus.example needs a quick check',
      ),
      (
        'one site needs a person, and another one has given links',
        const StartupFacts(
          rows: _rows,
          currentIndex: 1,
          sourceName: 'Nimbus · 2160p',
          check: _needsYou,
        ),
        StartupPhase.trying,
        'Trying Nimbus · 2160p',
      ),
      (
        'the links are checked',
        const StartupFacts(rows: _rows),
        StartupPhase.trying,
        'Checking the sources…',
      ),
      (
        'a link is opened',
        const StartupFacts(
          rows: _rows,
          currentIndex: 1,
          sourceName: 'Nimbus · 2160p',
        ),
        StartupPhase.trying,
        'Trying Nimbus · 2160p',
      ),
      (
        'a torrent is prepared',
        const StartupFacts(
          rows: _rows,
          sourceName: 'Nimbus · 2160p',
          notice: PreparingTorrentNotice(),
        ),
        StartupPhase.trying,
        'Preparing torrent…',
      ),
      (
        'the same from a caller who has words',
        const StartupFacts(
          rows: _rows,
          sourceName: 'Nimbus · 2160p',
          status: 'Preparing torrent…',
        ),
        StartupPhase.trying,
        'Preparing torrent…',
      ),
      (
        'a torrent has peers',
        const StartupFacts(
          rows: _rows,
          sourceName: 'Nimbus · 2160p',
          notice: PreparingTorrentNotice(),
          detail: '12/40 peers · 1.4 MB/s · 24 MB loaded',
        ),
        StartupPhase.trying,
        '12/40 peers · 1.4 MB/s · 24 MB loaded',
      ),
      (
        'the network is away, for a torrent too',
        const StartupFacts(
          rows: _rows,
          sourceName: 'Nimbus · 2160p',
          notice: WaitingForNetworkNotice(),
          detail: '0/40 peers · 0 B/s · 24 MB loaded',
        ),
        StartupPhase.trying,
        'Waiting for network…',
      ),
      (
        'somebody is choosing, and nothing is opened',
        const StartupFacts(rows: _rows, held: true),
        StartupPhase.trying,
        'Choose a source',
      ),
      (
        'somebody is choosing while a link is opened',
        const StartupFacts(
          rows: _rows,
          currentIndex: 1,
          sourceName: 'Nimbus · 2160p',
          held: true,
        ),
        StartupPhase.trying,
        'Trying Nimbus · 2160p',
      ),
      (
        'a torrent asks which video',
        const StartupFacts(rows: _rows, files: _videos),
        StartupPhase.choosing,
        'Choose a file',
      ),
      (
        'nothing plays, and why',
        const StartupFacts(
          rows: _rows,
          failed: true,
          status: 'None of the 3 sources would play - no answer from the link',
        ),
        StartupPhase.failed,
        'None of the 3 sources would play - no answer from the link',
      ),
      (
        'nothing plays, and nobody knows why',
        const StartupFacts(rows: _rows, failed: true),
        StartupPhase.failed,
        'None of the 3 sources would play.',
      ),
      (
        'there are no links at all',
        const StartupFacts(failed: true, status: 'No sources found.'),
        StartupPhase.failed,
        'No sources found.',
      ),
      (
        'there are none because of a check',
        const StartupFacts(
          failed: true,
          status: 'No sources found.',
          check: _needsYou,
        ),
        StartupPhase.failed,
        'nimbus.example needs a quick check',
      ),
      (
        'nor a reason for that',
        const StartupFacts(failed: true, status: ' '),
        StartupPhase.failed,
        'Nothing to play.',
      ),
    ]) {
      test(name, () {
        for (final device in DeviceClass.values) {
          final model = _model(facts, device: device);
          expect((model.phase, model.line), (phase, line), reason: device.name);
        }
      });
    }

    test('only a line with running numbers says so', () {
      expect(_model(const StartupFacts()).counts, isFalse);
      expect(_model(const StartupFacts(check: _needsYou)).counts, isFalse);
      expect(
        _model(
          const StartupFacts(
            check: StartupCheck('Checking… 7 s', counts: true),
          ),
        ).counts,
        isTrue,
      );
      expect(
        _model(const StartupFacts(check: StartupCheck('Update WebView')))
            .counts,
        isFalse,
        reason: 'what has to be done is read out',
      );
      expect(
        _model(const StartupFacts(rows: _rows, detail: '1/2 peers')).counts,
        isTrue,
      );
    });
  });

  test('which source is tried stands over the name, whatever else there is to '
      'say', () {
    String? tried(StartupFacts facts) => _model(facts).tried;

    for (final facts in const [
      StartupFacts(rows: _rows, sourceName: 'Nimbus · 2160p'),
      StartupFacts(
        rows: _rows,
        sourceName: 'Nimbus · 2160p',
        detail: '12/40 peers',
      ),
      StartupFacts(
        rows: _rows,
        sourceName: 'Nimbus · 2160p',
        notice: WaitingForNetworkNotice(),
      ),
    ]) {
      expect(tried(facts), 'Trying Nimbus · 2160p');
    }
    expect(tried(const StartupFacts(rows: _rows)), 'Checking the sources…');
    expect(
      tried(const StartupFacts(rows: _rows, held: true)),
      'Choose a source',
    );
    expect(tried(const StartupFacts()), isNull);
    expect(tried(const StartupFacts(rows: _rows, failed: true)), isNull);
  });

  group('what one can press', () {
    test('Verify for as long as the check needs a person', () {
      for (final device in DeviceClass.values) {
        List<StartupAction> actions(StartupCheck? check) =>
            _actionsOf(_model(StartupFacts(check: check), device: device));

        expect(actions(null), isEmpty);
        expect(actions(const StartupCheck('Checking…')), isEmpty);
        expect(actions(_needsYou), [StartupAction.verify]);
        // The page of the site is up, and then somebody closes it.
        expect(actions(const StartupCheck('Opening…')), isEmpty);
        expect(actions(_needsYou), [StartupAction.verify]);
      }
    });

    test('Try again once nothing plays, where that can be', () {
      List<StartupAction> actions(StartupFacts facts) =>
          _actionsOf(_model(facts));

      expect(actions(const StartupFacts(failed: true, canRetry: true)), [
        StartupAction.tryAgain,
      ]);
      expect(actions(const StartupFacts(failed: true)), isEmpty);
      expect(actions(const StartupFacts(rows: _rows, canRetry: true)), isEmpty);
      expect(
        actions(
          const StartupFacts(failed: true, canRetry: true, check: _needsYou),
        ),
        [StartupAction.verify, StartupAction.tryAgain],
        reason: 'the check may be why nothing plays',
      );
    });

    test('the way to the extensions where the title\'s own is missing, before '
        'Try again', () {
      const missing = ResolutionFailure(
        StreamResolutionException(StreamResolutionFailure.noProvider),
      );
      final model = _model(
        const StartupFacts(failed: true, canRetry: true, failure: missing),
      );
      expect(_actionsOf(model), [
        StartupAction.extensions,
        StartupAction.tryAgain,
      ]);
      expect(model.line, _l10n.titleMissing);
      expect(model.buttons.first.label, _l10n.goToExtensions);
      const noLinks = ResolutionFailure(
        StreamResolutionException(StreamResolutionFailure.noStreams),
      );
      expect(
        _actionsOf(
          _model(
            const StartupFacts(failed: true, canRetry: true, failure: noLinks),
          ),
        ),
        [StartupAction.tryAgain],
      );
    });

    test('Verify says what for, also where links have failed', () {
      final model = _model(
        const StartupFacts(rows: _rows, failed: true, check: _needsYou),
      );
      expect(_actionsOf(model), [StartupAction.verify]);
      expect(model.line, 'None of the 3 sources would play.');
      expect(model.note, 'nimbus.example needs a quick check');
      expect(
        _model(const StartupFacts(failed: true, check: _needsYou)).note,
        isNull,
        reason: 'the line says it',
      );
    });

    test('the sign-in of the Wi-Fi before all else', () {
      for (final device in DeviceClass.values) {
        final waits = _model(
          const StartupFacts(rows: _rows, check: _needsYou, signInWanted: true),
          device: device,
        );
        expect(_actionsOf(waits), [StartupAction.signIn]);
        expect(waits.phase, StartupPhase.needsYou);
        expect(waits.line, _l10n.wifiSignInTitle);
        expect(waits.note, _l10n.wifiSignInBody);
        expect(waits.buttons.single.label, _l10n.wifiSignInOpen);
        expect(waits.full, isTrue);
      }
      final failed = _model(
        const StartupFacts(
          rows: _rows,
          failed: true,
          canRetry: true,
          failure: _rtmp,
          players: [_vlc],
          check: _needsYou,
          signInWanted: true,
        ),
      );
      expect(_actionsOf(failed), [
        StartupAction.signIn,
        StartupAction.tryAgain,
      ], reason: 'no other player gets the film either');
      expect(failed.line, _l10n.wifiSignInTitle);
      expect(failed.note, _l10n.wifiSignInBody);
      expect(
        _model(
          const StartupFacts(
            overPicture: true,
            rows: _rows,
            signInWanted: true,
          ),
        ).full,
        isTrue,
        reason: 'a button needs the whole view',
      );
    });

    test('a row is told by its place', () {
      final model = _model(const StartupFacts(rows: _rows));
      for (final (place, row) in model.rows.indexed) {
        expect(model.placeOf(row.id), place);
      }
      expect(model.placeOf(-1), isNull);
    });
  });

  group('another player', () {
    for (final (name, failure, offered) in [
      ('a kind of link this one has no reader for', _rtmp, true),
      (
        'the same, as the last of several',
        const NoSourcesPlayableFailure(3, reason: _rtmp),
        true,
      ),
      for (final reason in UnplayableReason.values)
        for (final failure in <PlayerFailure>[
          UnsupportedByEngineFailure(reason),
          NoSourcesPlayableFailure(
            2,
            reason: UnsupportedByEngineFailure(reason),
          ),
        ])
          (
            '${reason.name}, ${failure.runtimeType}',
            failure,
            // The keys of a protected film don't go along.
            switch (reason) {
              UnplayableReason.clearKey ||
              UnplayableReason.clearKeyMultiKey ||
              UnplayableReason.widevine => false,
              _ => true,
            },
          ),
      ('a dead link', const NoAnswerFailure(), false),
      ('a link that stopped', const StoppedRespondingFailure(), false),
      (
        'nothing but dead links',
        const NoSourcesPlayableFailure(3, reason: NoAnswerFailure()),
        false,
      ),
      ('nobody knows why', const NoSourcesPlayableFailure(3), false),
      ('nobody says why', null, false),
    ]) {
      test('$name: ${offered ? 'may play there' : 'plays nowhere'}', () {
        expect(StartupModel.othersMayPlay(failure), offered);
      });
    }

    test('offered once nothing plays', () {
      final model = _failed(const [_vlc]);
      expect(_actionsOf(model), [
        StartupAction.elsewhere,
        StartupAction.tryAgain,
      ]);
      expect(model.players, hasLength(1));
    });

    test('without one the reason stands alone', () {
      final model = _failed(const []);
      expect(_actionsOf(model), [StartupAction.tryAgain]);
      expect(model.line, "This kind of source doesn't play on this device");
      expect(model.note, isNull);
      expect(model.asksWhich, isFalse);
    });

    test('not as long as something is being tried', () {
      expect(_actionsOf(_failed(const [_vlc], failed: false)), isEmpty);
    });

    for (final (name, players, refused, label, asked, note) in [
      (
        'a single one opens at once',
        [_vlc],
        null,
        'Open in VLC',
        <String>[],
        null,
      ),
      (
        'of several somebody has to choose',
        [_mx, _vlc],
        null,
        'Open in another player',
        ['MX Player', 'VLC'],
        null,
      ),
      (
        'the preferred one opens at once',
        [
          const StartupPlayer(id: 'mx', name: 'MX Player', preferred: true),
          _vlc,
        ],
        null,
        'Open in MX Player',
        <String>[],
        null,
      ),
      (
        'what gets lost is said before',
        [
          const StartupPlayer(
            id: 'vlc',
            name: 'VLC',
            goesOn: false,
            lostHeaders: ['Referer', 'Origin'],
          ),
        ],
        null,
        'Open in VLC',
        <String>[],
        "VLC can't send Referer, Origin, which this source may need. "
            'VLC starts it from the beginning.',
      ),
      (
        'one that is not installed is gone, and the other one speaks for itself',
        [
          const StartupPlayer(
            id: 'mx',
            name: 'MX Player',
            preferred: true,
            refused: StartupRefusal.notInstalled,
          ),
          const StartupPlayer(id: 'vlc', name: 'VLC', lostHeaders: ['Referer']),
        ],
        (name: 'MX Player', why: StartupRefusal.notInstalled),
        'Open in VLC',
        <String>[],
        "MX Player isn't on this device. "
            "VLC can't send Referer, which this source may need.",
      ),
      (
        'the preferred one that did not open leaves the choice',
        [
          const StartupPlayer(
            id: 'mx',
            name: 'MX Player',
            preferred: true,
            refused: StartupRefusal.failed,
          ),
          _vlc,
        ],
        (name: 'MX Player', why: StartupRefusal.failed),
        'Open in another player',
        ['MX Player', 'VLC'],
        "MX Player didn't open the link.",
      ),
      (
        'the only one is not installed',
        [
          const StartupPlayer(
            id: 'vlc',
            name: 'VLC',
            refused: StartupRefusal.notInstalled,
          ),
        ],
        (name: 'VLC', why: StartupRefusal.notInstalled),
        null,
        <String>[],
        "VLC isn't on this device.",
      ),
      (
        'of two that are not there, the one that was pressed last is named',
        [
          const StartupPlayer(
            id: 'vlc',
            name: 'VLC',
            refused: StartupRefusal.notInstalled,
          ),
          const StartupPlayer(
            id: 'mx',
            name: 'MX Player',
            refused: StartupRefusal.notInstalled,
          ),
        ],
        (name: 'MX Player', why: StartupRefusal.notInstalled),
        null,
        <String>[],
        "MX Player isn't on this device.",
      ),
    ]) {
      test(name, () {
        final model = _failed(players, refused: refused);
        final button = model.buttons
            .where((button) => button.action == StartupAction.elsewhere)
            .firstOrNull;
        expect(button?.label, label);
        expect(model.asksWhich, asked.isNotEmpty);
        if (asked.isNotEmpty) {
          expect(model.players.map((player) => player.name), asked);
        }
        expect(model.note, note);
      });
    }

    test('what gets lost is named with the comma of the language', () {
      final model = StartupModel.of(
        const StartupFacts(
          failed: true,
          failure: _rtmp,
          players: [
            StartupPlayer(
              id: 'vlc',
              name: 'VLC',
              lostHeaders: ['Referer', 'Origin'],
            ),
          ],
        ),
        AppLocalizationsJa(),
        device: DeviceClass.phone,
      );
      expect(model.note, contains('Referer、Origin'));
    });

    test('each says in the choice what gets lost in it', () {
      final model = _failed(const [
        _mx,
        StartupPlayer(id: 'vlc', name: 'VLC', lostHeaders: ['Referer']),
      ]);
      expect(model.players.map((player) => player.line), [
        null,
        "VLC can't send Referer, which this source may need.",
      ]);
      expect(model.note, isNull, reason: 'nobody has chosen VLC yet');
    });

    test('a TV begins on it, and without one on Try again', () {
      expect(_failed(const [_vlc]).entry, (
        action: StartupAction.elsewhere,
        row: null,
      ));
      expect(_failed(const []).entry, (
        action: StartupAction.tryAgain,
        row: null,
      ));
    });
  });

  group('the rows', () {
    test('what the check found, and how playing went', () {
      final rows = _model(const StartupFacts(rows: _rows, currentIndex: 1))
          .rows;
      expect(
        [for (final row in rows) row.title],
        ['Orbit · 1080p', 'Nimbus · 2160p', 'Lumen · 1080p'],
      );
      expect(
        [for (final row in rows) row.reach],
        [SourceReach.notVideo, SourceReach.reachable, SourceReach.checking],
      );
      expect([for (final row in rows) row.unplayable], [true, false, false]);
      expect([for (final row in rows) row.note], [null, 'Opening…', null]);
    });

    test('every answer of a check has its own', () {
      final rows = _model(
        StartupFacts(
          rows: [
            for (final found in SourceReachability.values)
              StartupRow(label: found.name, reachability: found),
          ],
        ),
      ).rows;
      for (final row in rows) {
        final gone = row.title == SourceReachability.gone.name;
        expect(row.reach.name, gone ? 'unreachable' : row.title);
        // In the words that a download has for it.
        expect(row.reason, gone ? _l10n.libraryReasonLink : isNull);
      }
    });

    test('a link that is gone says what went wrong with it where that is '
        'known', () {
      final rows = _model(
        const StartupFacts(
          rows: [
            StartupRow(
              label: 'Orbit',
              reachability: SourceReachability.gone,
              playState: SourcePlayState.failed,
              wrong: 'no answer from the link',
            ),
            StartupRow(
              label: 'Nimbus',
              reachability: SourceReachability.gone,
              playState: SourcePlayState.failed,
            ),
            // Picked by hand: "Opening…" and why it can't play don't go
            // together.
            StartupRow(
              label: 'Paper',
              reachability: SourceReachability.gone,
              playState: SourcePlayState.opening,
            ),
          ],
        ),
      ).rows;
      expect(
        [for (final row in rows) row.reason],
        ['No answer from the link', _l10n.libraryReasonLink, null],
      );
    });

    test('two links with one name of two providers are told apart', () {
      List<StartupRow> links(List<String> from) => [
        for (final provider in from)
          StartupRow(
            label: '1080p',
            provider: provider,
            reachability: SourceReachability.notChecked,
          ),
      ];
      final both = _model(StartupFacts(rows: links(['Orbit', 'Nimbus']))).rows;
      expect([for (final row in both) row.provider], ['Orbit', 'Nimbus']);
      final last = _model(StartupFacts(rows: links(['Nimbus']))).rows.single;
      expect(last.id, both.last.id);
    });

    test('what was wrong stands on the row that failed, and only there', () {
      const facts = StartupFacts(
        rows: [
          StartupRow(
            label: 'Orbit',
            reachability: SourceReachability.reachable,
            playState: SourcePlayState.failed,
            wrong: 'the source never started',
          ),
          StartupRow(
            label: 'Nimbus',
            reachability: SourceReachability.reachable,
            playState: SourcePlayState.opening,
            wrong: 'the source never started',
          ),
        ],
        reason: 'Orbit · the source never started',
      );
      final model = _model(facts);
      expect(model.rows.first.reason, 'The source never started');
      expect(
        model.rows.last.reason,
        isNull,
        reason: 'it is being tried once more',
      );
      expect(model.before, isNull, reason: 'the row says it already');
    });

    test('why the only link failed is said once, by the line', () {
      StartupModel failed(List<StartupRow> rows) => _model(
        StartupFacts(
          rows: rows,
          failed: true,
          failure: NoSourcesPlayableFailure(
            rows.length,
            reason: const NoAnswerFailure(),
          ),
        ),
      );
      const row = StartupRow(
        label: 'Orbit',
        reachability: SourceReachability.reachable,
        playState: SourcePlayState.failed,
        wrong: 'no answer from the link',
      );
      final alone = failed(const [row]);
      expect(alone.line, contains('no answer from the link'));
      expect(alone.rows.single.reason, isNull);
      expect(alone.rows.single.unplayable, isTrue);
      expect(
        failed(const [row, row]).rows.map((row) => row.reason),
        everyElement('No answer from the link'),
        reason: 'of several each says its own',
      );
    });

    test('without that a line tells of the link before', () {
      const reason = 'Orbit · 1080p · no answer from the link';
      expect(
        _model(const StartupFacts(rows: _rows, reason: reason)).before,
        reason,
      );
      expect(
        _model(const StartupFacts(rows: _rows, reason: reason, failed: true))
            .before,
        isNull,
      );
    });

    test('each is known by its name, and by a number of its own', () {
      const twice = StartupRow(
        label: 'Nimbus',
        reachability: SourceReachability.notChecked,
      );
      final all = _model(
        const StartupFacts(rows: [..._rows, twice, twice, twice]),
      ).rows;
      expect({for (final row in all) row.id}, hasLength(6));

      final fewer = _model(StartupFacts(rows: [..._rows.skip(1), twice, twice]))
          .rows;
      expect(
        [for (final row in fewer) row.id],
        [for (final row in all.skip(1).take(4)) row.id],
      );
    });

    test('how many, or which of them', () {
      String? count(StartupFacts facts) => _model(facts).count;
      expect(count(const StartupFacts(rows: _rows)), '3 sources');
      expect(
        count(const StartupFacts(rows: _rows, attempt: (index: 2, total: 3))),
        '2 of 3',
      );
      expect(
        count(
          const StartupFacts(
            rows: _rows,
            attempt: (index: 3, total: 3),
            failed: true,
          ),
        ),
        '3 sources',
      );
    });

    test('of a single link nothing says how many', () {
      final model = _model(
        StartupFacts(rows: [_rows.last], attempt: (index: 1, total: 1)),
      );
      expect(model.count, isNull);
    });

    test('the videos of a torrent: names, sizes, and how many', () {
      final model = _model(const StartupFacts(files: _videos));
      expect(model.heading, 'Files');
      expect(model.count, '2 files');
      expect(
        [for (final row in model.rows) (row.id, row.title, row.detail)],
        [(4, 'Show.S01E01.mkv', '1.3 GB'), (7, 'Show.S01E02.mkv', null)],
      );
    });
  });

  group('with a remote', () {
    test('where the focus is by itself', () {
      final first = _tv(const StartupFacts(rows: _rows)).rows.first.id;
      final second = _tv(const StartupFacts(rows: _rows)).rows[1].id;
      for (final (name, facts, action, row) in [
        ('waiting', const StartupFacts(), null, null),
        (
          'a hidden page tries',
          const StartupFacts(check: StartupCheck('Checking…')),
          null,
          null,
        ),
        (
          'needs a person',
          const StartupFacts(check: _needsYou),
          StartupAction.verify,
          null,
        ),
        ('checking', const StartupFacts(rows: _rows), null, first),
        (
          'opening',
          const StartupFacts(rows: _rows, currentIndex: 1),
          null,
          second,
        ),
        ('which video', const StartupFacts(files: _videos), null, 4),
        (
          'nothing plays',
          const StartupFacts(rows: _rows, failed: true, canRetry: true),
          StartupAction.tryAgain,
          null,
        ),
        (
          'nothing plays, and nothing to begin again',
          const StartupFacts(rows: _rows, currentIndex: 2, failed: true),
          null,
          first,
        ),
      ]) {
        expect(_tv(facts).entry, (action: action, row: row), reason: name);
      }
    });

    test('an arrow holds the pick where links are tried, once', () {
      for (final (facts, holds) in [
        (const StartupFacts(), false),
        (const StartupFacts(check: _needsYou), false),
        (const StartupFacts(check: _needsYou, rows: _rows), true),
        (const StartupFacts(files: _videos), false),
        (const StartupFacts(rows: _rows, failed: true), false),
        (const StartupFacts(rows: _rows), true),
        (const StartupFacts(rows: _rows, held: true), false),
      ]) {
        expect(_tv(facts).arrowHolds, holds);
        for (final device in [
          DeviceClass.phone,
          DeviceClass.tablet,
          DeviceClass.desktop,
        ]) {
          expect(_model(facts, device: device).arrowHolds, isFalse);
        }
      }
    });

    test('a hold is over once nothing is tried', () {
      bool held(StartupFacts facts) => _tv(facts).held;
      expect(held(const StartupFacts(rows: _rows, held: true)), isTrue);
      expect(
        held(const StartupFacts(rows: _rows, held: true, failed: true)),
        isFalse,
      );
      expect(held(const StartupFacts(held: true)), isFalse);
    });
  });

  test('between two videos the whole view is there only for a person', () {
    for (final (name, facts, full) in [
      ('waiting', const StartupFacts(overPicture: true), false),
      ('trying', const StartupFacts(rows: _rows, overPicture: true), false),
      (
        'a check tried by itself',
        const StartupFacts(check: StartupCheck('Checking…'), overPicture: true),
        false,
      ),
      ('Verify', const StartupFacts(check: _needsYou, overPicture: true), true),
      (
        'a check of a site, with links of another one',
        const StartupFacts(rows: _rows, check: _needsYou, overPicture: true),
        false,
      ),
      (
        'Choose a file',
        const StartupFacts(files: _videos, overPicture: true),
        true,
      ),
      (
        'Nothing plays',
        const StartupFacts(failed: true, overPicture: true),
        true,
      ),
    ]) {
      expect(_model(facts).full, full, reason: name);
    }
    expect(_model(const StartupFacts()).full, isTrue);
  });

  test('equal by value', () {
    StartupModel model({bool failed = false}) => _tv(
      StartupFacts(rows: List.of(_rows), currentIndex: 1, failed: failed),
    );
    expect(model(), model());
    expect(model().hashCode, model().hashCode);
    expect(model(), isNot(model(failed: true)));
    expect(
      model(),
      isNot(_tv(StartupFacts(rows: [..._rows.take(2)], currentIndex: 1))),
    );
  });
}
