// Plan 5C, R9: what stands in Android's notifications.
import 'package:flutter/widgets.dart' show Locale, StringCharacters;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_downloads/sky_downloads.dart';
import 'package:skystream/common/downloads/headless/download_notice.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

AppLocalizations _in(String language) =>
    lookupAppLocalizations(Locale(language));
final _en = _in('en');

const _running = StateRunning(
  bytes: 612000000,
  total: 1420000000,
  speed: 3240000,
  timeLeft: Duration(minutes: 4, seconds: 10),
);
const _done = StateDone('/films/secret.mkv', size: 9);

String _isolated(String text) => '\u2068$text\u2069';

/// One notice as the lines it has, and its bar.
(String, String, int?)? _lines(DownloadNotice? it) =>
    it == null ? null : (it.title, it.text, it.share);

void main() {
  DownloadNotices notices(
    List<ExecutorState> states, {
    AppLocalizations? l10n,
    List<String> names = const ['Heron', 'Osprey', 'Kestrel'],
    Set<String> paused = const {},
    Set<String>? finished,
    Set<String> stopped = const {},
    int withoutLink = 0,
    bool isMoreComing = false,
    bool isSearching = false,
    DownloadNotice? standing,
    bool isAppInFront = false,
  }) => noticesOf(
    l10n ?? _en,
    states: {for (final (i, state) in states.indexed) '$i': state},
    names: {for (final (i, name) in names.indexed) '$i': name},
    paused: paused,
    finished:
        finished ??
        {
          for (final (i, state) in states.indexed)
            if (state is StateDone) '$i',
        },
    stopped: stopped,
    withoutLink: withoutLink,
    isMoreComing: isMoreComing,
    isSearching: isSearching,
    standing: standing,
    isAppInFront: isAppInFront,
  );

  group('one film', () {
    test('has its name, how far it is, how fast, and how long it takes', () {
      final it = notices([_running]);
      expect(_lines(it.now), ('Heron', '43% · 3.2 MB/s · 4 min left', 43));
      expect((it.now!.kind, it.now!.button), (NoticeKind.loading, 'Pause'));
      expect((it.finished, it.stopped), (null, null));

      final hindi = notices([_running], l10n: _in('hi')).now!;
      expect(hindi.text, '43% · 3.2 MB/s · 4 मिनट बाकी');
      expect(hindi.button, 'रोकें');
      final kannada = notices([_running], l10n: _in('kn')).now!;
      expect(kannada.text, startsWith('43% · 3.2 MB/s · 4 '));
      expect(kannada.text, endsWith(' ಉಳಿದಿದೆ'));
      expect(kannada.button, 'ವಿರಾಮಗೊಳಿಸಿ');
    });

    test('has no percent and no bar where nobody knows its size', () {
      const film = StateRunning(bytes: 612000000, speed: 3240000);
      expect(_lines(notices([film]).now), ('Heron', '612 MB · 3.2 MB/s', null));
      const empty = StateRunning(bytes: 0, total: 0);
      expect(_lines(notices([empty]).now), ('Heron', '0 MB', null));
    });

    test('has a percent where its size is a guess, never too much', () {
      const guess = StateRunning(bytes: 999, total: 1000, isSizeGuess: true);
      expect(_lines(notices([guess]).now), ('Heron', '99%', 99));
      const over = StateRunning(bytes: 1100, total: 1000, isSizeGuess: true);
      expect(_lines(notices([over]).now), ('Heron', '100%', 100));
    });

    test('says that it begins, or waits for its turn', () {
      const begins = StateStarting(bytes: 5, total: 10);
      expect(_lines(notices([begins]).now), ('Heron', '50% · Starting', 50));
      expect(_lines(notices([const StateQueued()]).now), (
        'Heron',
        _en.libraryStatusQueued,
        null,
      ));
    });

    test('without a name is one download', () {
      expect(notices([_running], names: []).now!.title, '1 download');
      expect(notices([_running], names: ['  ']).now!.title, '1 download');
    });

    test('has a name that is cut at a whole letter', () {
      final name = 'क्षि👩‍👩‍👧é' * 100;
      expect(name.characters.length, greaterThanOrEqualTo(300));
      final title = notices([_running], names: [name]).now!.title;
      expect(title, endsWith('…'));
      final letters = title.characters;
      expect(letters.length, inInclusiveRange(50, 101));
      expect(
        letters.take(letters.length - 1),
        name.characters.take(letters.length - 1),
      );
    });
  });

  group('several', () {
    test('are counted, with their names, those first that arrive now', () {
      final it = notices([const StateQueued(), _running, const StateQueued()]);
      expect(_lines(it.now), (
        '3 downloads',
        ['Osprey', 'Heron', 'Kestrel'].map(_isolated).join(' · '),
        null,
      ));
      expect(it.now!.button, 'Pause all');
      final states = [_running, _running, _running];
      expect(notices(states, l10n: _in('hi')).now!.title, '3 डाउनलोड');
      expect(notices(states, l10n: _in('kn')).now!.title, '3 ಡೌನ್‌ಲೋಡ್‌ಗಳು');
    });

    test('thirty have as many names as there is room for, each whole or cut at '
        'a whole letter', () {
      final names = [for (var i = 0; i < 30; i++) 'कहानी नंबर $i'];
      final it = notices(List.filled(30, _running), names: names).now!;
      expect(it.title, '30 downloads');
      expect(it.text.characters.length, lessThan(300));
      final said = it.text.split(' · ');
      expect(said.length, inInclusiveRange(10, 29));
      expect(said.last, '…');
      expect(said.first, _isolated(names.first));

      final long = notices(
        List.filled(3, _running),
        names: ['Heron', 'क्षि' * 300, 'Osprey'],
      ).now!;
      expect(long.text.characters.length, lessThan(250));
      expect(long.text, startsWith(_isolated('Heron')));
      expect('\u2068'.allMatches(long.text), hasLength(2));
      expect('\u2069'.allMatches(long.text), hasLength(2));
    });

    test('episodes of one show say its name once', () {
      final it = notices(
        List.filled(3, _running),
        names: List.filled(3, 'Heron'),
      );
      expect(_lines(it.now), ('3 downloads', _isolated('Heron'), null));
    });

    test('on a system that reads from right to left each name keeps its '
        'place', () {
      final it = notices([_running, _running], l10n: _in('ar')).now!;
      expect(it.text, [_isolated('Heron'), _isolated('Osprey')].join(' · '));
    });
  });

  group('all wait', () {
    const noNetwork = StateWaiting(WaitReason.noNetwork, bytes: 5, total: 10);
    const busy = StateWaiting(WaitReason.busy);

    test('and it says for what, without a bar', () {
      final it = notices([noNetwork]).now!;
      expect(_lines(it), (
        'Heron',
        'No connection. It goes on by itself.',
        null,
      ));
      expect((it.kind, it.button), (NoticeKind.waiting, 'Pause'));
      expect(_lines(notices([busy, busy]).now), (
        '2 downloads',
        'The site is busy. It goes on by itself.',
        null,
      ));
      expect(
        notices([busy, noNetwork]).now!.text,
        'No connection. It goes on by itself.',
      );
      expect(
        notices([busy], l10n: _in('kn')).now!.text,
        _in('kn').libraryWaitsBusy,
      );
    });

    test('one that waits beside one that runs or starts is just one of '
        'them', () {
      for (final other in [_running, const StateStarting()]) {
        final it = notices([noNetwork, other]).now!;
        expect((it.title, it.kind), ('2 downloads', NoticeKind.loading));
      }
    });

    test('those behind it in the queue wait as well', () {
      final it = notices([
        const StateQueued(),
        noNetwork,
        ...List.filled(28, const StateQueued()),
      ]).now!;
      expect((it.title, it.text), ('30 downloads', _en.libraryWaitsNetwork));
      expect(
        (it.kind, it.share, it.button),
        (NoticeKind.waiting, null, 'Pause all'),
      );
    });

    test('of two reasons it is the one that the most have, and the network '
        'when they are as many', () {
      String said(List<ExecutorState> states) => notices(states).now!.text;
      final site = said([busy]), network = said([noNetwork]);
      expect(site, isNot(network));
      expect(said([noNetwork, busy, busy]), site);
      expect(said([busy, noNetwork, noNetwork, const StateQueued()]), network);
      expect(said([busy, noNetwork]), network);
    });

    test('for the app: only that can help, and nothing goes on', () {
      final it = notices([const StateWaiting(WaitReason.app)]);
      expect(it.now, isNull);
      expect(_lines(it.stopped), (
        'Heron',
        'Stopped. Open SkyStream to go on.',
        null,
      ));
    });
  });

  group('all paused', () {
    const byButton = StatePaused(PausedBy.notification, bytes: 5, total: 10);

    test('by the button here, it says so, and no more', () {
      final it = notices([byButton], paused: {'0'});
      expect(_lines(it.now), ('Heron', 'Paused', null));
      expect((it.now!.kind, it.now!.button), (NoticeKind.paused, null));
      expect(
        _lines(notices([byButton, byButton, byButton], paused: {'0', '2'}).now),
        ('2 downloads', 'Paused', null),
      );
    });

    test('in the app, or before this engine began, says nothing', () {
      expect(
        notices([const StatePaused(PausedBy.order), byButton]),
        const DownloadNotices(),
      );
    });

    test('but one that goes on is what it tells of', () {
      final it = notices([byButton, _running], paused: {'0'}).now!;
      expect((it.title, it.kind), ('Osprey', NoticeKind.loading));
    });
  });

  group('what has ended', () {
    test('one done beside one that runs: two notices', () {
      final it = notices([_done, _running]);
      expect(it.now!.title, 'Osprey');
      expect(_lines(it.finished), ('Heron', 'Finished', null));
      expect(it.finished!.kind, NoticeKind.finished);
      expect(it.finished!.button, isNull);
    });

    test('several done are one notice', () {
      final states = List<ExecutorState>.filled(3, _done);
      expect(_lines(notices(states).finished), (
        '3 downloads finished',
        ['Heron', 'Osprey', 'Kestrel'].map(_isolated).join(' · '),
        null,
      ));
      expect(
        notices(states, l10n: _in('hi')).finished!.title,
        '3 डाउनलोड पूरे हुए',
      );
      expect(
        notices(states, l10n: _in('kn')).finished!.title,
        '3 ಡೌನ್‌ಲೋಡ್‌ಗಳು ಮುಗಿದಿವೆ',
      );
    });

    test('one that is done is told also when the app has taken it, and none '
        'that another engine told', () {
      expect(_lines(notices([], finished: {'1'}).finished), (
        'Osprey',
        'Finished',
        null,
      ));
      expect(notices([_done], finished: {}), const DownloadNotices());
    });

    test('one that stopped says why, or that the app can help', () {
      String said(StopReason reason) =>
          notices([StateStopped(reason)], stopped: {'0'}).stopped!.text;
      expect(
        {for (final reason in StopReason.values) reason: said(reason)},
        {
          StopReason.refused: 'Stopped. Open SkyStream to go on.',
          StopReason.botCheck: 'Stopped. Open SkyStream to go on.',
          StopReason.busy: 'The connection was lost',
          StopReason.noSpace: 'Not enough space',
          StopReason.tooLarge: "This drive can't hold files over 4 GB",
          StopReason.noAccess: 'No access to the folder',
          StopReason.playlist: "This kind can't be saved",
          StopReason.other: _en.catalogErrorUnexpected,
        },
      );
    });

    test('several that stopped are one notice, and it says when the app can '
        'help', () {
      const full = StateStopped(StopReason.noSpace);
      const dead = StateStopped(StopReason.refused);
      expect(_lines(notices([full, full], stopped: {'0', '1'}).stopped), (
        '2 downloads stopped',
        '${_isolated('Heron')} · ${_isolated('Osprey')}',
        null,
      ));
      expect(_lines(notices([full, dead], stopped: {'0', '1'}).stopped), (
        '2 downloads stopped',
        'Open SkyStream to go on.',
        null,
      ));
      expect(
        notices(
          [full, dead],
          stopped: {'0', '1'},
          l10n: _in('hi'),
        ).stopped!.title,
        '2 डाउनलोड रुक गए',
      );
    });

    test('one that stopped before this engine began was told already', () {
      expect(
        notices([const StateStopped(StopReason.noSpace)]),
        const DownloadNotices(),
      );
    });

    test('while the app is on the screen, that says it', () {
      final it = notices(
        [_done, const StateStopped(StopReason.noSpace), _running],
        stopped: {'1'},
        isAppInFront: true,
      );
      expect((it.finished, it.stopped), (null, null));
      expect(it.now!.title, 'Kestrel');
    });
  });

  test('while the app looks for a link nothing has stopped yet, and it says '
      'what goes on', () {
    final it = notices(
      [const StateStopped(StopReason.refused)],
      stopped: {'0'},
      isMoreComing: true,
      isSearching: true,
    );
    expect(it.stopped, isNull);
    expect(_lines(it.now), ('Downloading', 'Finding a new link', null));
    expect(it.now!.kind, NoticeKind.waiting);
    expect(
      notices([_running], isMoreComing: true, isSearching: true),
      notices([_running]),
    );
  });

  test('while the app only sees what becomes of one that has ended, what stood '
      'there stays, and no link is spoken of', () {
    final standing = notices([_running]).now;
    final done = notices([_done], isMoreComing: true, standing: standing);
    expect(done.now, standing);
    expect(done.finished!.title, 'Heron');
    final stopped = notices(
      [const StateStopped(StopReason.refused)],
      stopped: {'0'},
      isMoreComing: true,
      standing: standing,
    );
    expect(stopped.now, standing);
    expect(stopped.stopped, isNull, reason: 'It may go on.');
    expect(notices([_done], isMoreComing: true).now, isNull);
    // The next film of a queue has begun meanwhile.
    expect(
      notices([_done, _running], isMoreComing: true, standing: standing).now,
      notices([_done, _running]).now,
    );
  });

  group('films that nobody has found a link for', () {
    const byButton = StatePaused(PausedBy.notification);

    test('are told of when nothing else goes on', () {
      final it = notices([_done], withoutLink: 3);
      expect(it.now, isNull);
      expect(_lines(it.stopped), (
        '3 downloads',
        'Open SkyStream to go on.',
        null,
      ));
      expect(it.stopped!.kind, NoticeKind.stopped);
      final hindi = notices([], withoutLink: 1, l10n: _in('hi')).stopped!;
      expect(hindi.title, _in('hi').libraryNoticeCount(1));
      expect(hindi.text, _in('hi').libraryNoticeOpen);
    });

    test('beside some that have stopped, the app helps those too', () {
      const full = StateStopped(StopReason.noSpace);
      expect(_lines(notices([full], stopped: {'0'}, withoutLink: 1).stopped), (
        'Heron',
        'Stopped. Open SkyStream to go on.',
        null,
      ));
      expect(
        _lines(
          notices([full, full], stopped: {'0', '1'}, withoutLink: 1).stopped,
        ),
        ('2 downloads stopped', 'Open SkyStream to go on.', null),
      );
    });

    test('are not while another goes on, while the app looks for a link, '
        'while it is on the screen, or when all was just paused', () {
      for (final it in [
        notices([_running], withoutLink: 3),
        notices([const StateWaiting(WaitReason.noNetwork)], withoutLink: 3),
        notices([], withoutLink: 3, isMoreComing: true, isSearching: true),
        notices([], withoutLink: 3, isMoreComing: true),
        notices([], withoutLink: 3, isAppInFront: true),
        notices([byButton], paused: {'0'}, withoutLink: 3),
      ]) {
        expect(it.stopped, isNull);
      }
    });
  });

  test('nothing to say is nothing', () {
    expect(notices([]), const DownloadNotices());
    expect(const DownloadNotices().toPlain(), isEmpty);
  });

  test('its form is what Kotlin reads, without a place', () {
    final it = notices([_done, _running]);
    expect(it.toPlain(), {
      'now': {
        'kind': 'loading',
        'title': 'Osprey',
        'text': '43% · 3.2 MB/s · 4 min left',
        'share': 43,
        'button': 'Pause',
      },
      'finished': {'kind': 'finished', 'title': 'Heron', 'text': 'Finished'},
    });
    // Nor does its text show a name.
    expect('$it', isNot(contains('Heron')));
    expect('$it', isNot(contains('Osprey')));
  });
}
