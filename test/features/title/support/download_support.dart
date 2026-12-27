// What the tests of a title page's downloads share (plan 4E, Task 4E-6):
// downloads that count who listens, and how each state looks and is called.
import 'dart:async';

import 'package:flutter/widgets.dart' show IconData;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, TitleTarget;
import 'package:skystream/common/downloads/title_downloads.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_play.dart'
    show playedItemOf;
import 'package:skystream/features/title/presentation/download_control.dart';
import 'package:skystream/features/title/presentation/episode_card.dart';

import '../../../support/fake_title_downloads.dart';

/// The downloads of a test, which count who listens to them. With [answers] the
/// first answer of each listener waits for that.
final class HeardDownloads extends Fake implements TitleDownloads {
  HeardDownloads({this.answers});

  Future<void>? answers;

  /// The downloads themselves.
  final given = FakeTitleDownloads();

  /// The titles that were asked for, in order.
  final asked = <MultimediaItem>[];

  final _listeners = <MultiStreamController<Map<DownloadId, DownloadState>>>{};

  /// How many listen now.
  int get listening => _listeners.length;

  /// Tells everybody [states] in one go, as the contract does.
  void tell(Map<DownloadId, DownloadState> states) {
    for (final to in _listeners) {
      to.add(states);
    }
  }

  /// Sets how the download of [episode] of [loaded] is doing, of the film for
  /// null. A null [state] takes it away.
  void put(LoadedTitle loaded, Episode? episode, DownloadState? state) =>
      given.put(DownloadId.of(playedItemOf(loaded), episode), state);

  @override
  Future<SavedTitle?> savedTitle(TitleTarget target) =>
      given.savedTitle(target);

  @override
  Stream<Map<DownloadId, DownloadState>> watchTitle(MultimediaItem item) {
    asked.add(item);
    return Stream.multi((to) {
      _listeners.add(to);
      StreamSubscription<Object?>? from;
      var hasGone = false;
      void begin() {
        if (!hasGone) from = given.watchTitle(item).listen(to.add);
      }

      to.onCancel = () {
        hasGone = true;
        _listeners.remove(to);
        return from?.cancel();
      };
      switch (answers) {
        case null:
          begin();
        case final answers:
          unawaited(answers.then((_) => begin()));
      }
    });
  }
}

/// One that runs and has come so far.
DownloadState runningAt(double? progress) =>
    DownloadState(phase: DownloadPhase.running, progress: progress);

const savedOne = DownloadState(phase: DownloadPhase.done);

/// A state of a download, none for null, and how it is shown: its glyph and what
/// is round that, the word on a wide button, its name in a menu, and what a
/// screen reader says before the episode.
typedef DownloadCase = ({
  DownloadState? state,
  IconData icon,
  NfRing? ring,
  String word,
  String name,
  String spoken,
});

/// Each of them, none first (4E-R6's table).
const List<DownloadCase> downloadCases = [
  (
    state: null,
    icon: NfIcons.download,
    ring: null,
    word: 'Download',
    name: 'Download',
    spoken: 'Download',
  ),
  (
    state: DownloadState(phase: DownloadPhase.queued),
    icon: NfIcons.download,
    ring: NfRing(),
    word: 'Queued',
    name: 'Download queued',
    spoken: 'Download queued',
  ),
  (
    state: DownloadState(phase: DownloadPhase.starting),
    icon: NfIcons.download,
    ring: NfRing(progress: null),
    word: 'Starting',
    name: 'Download starting',
    spoken: 'Download starting',
  ),
  (
    state: DownloadState(phase: DownloadPhase.running, progress: .37),
    icon: NfIcons.download,
    ring: NfRing(progress: .37, text: '37%'),
    word: '37%',
    name: 'Downloading 37%',
    spoken: 'Downloading, 37 percent',
  ),
  (
    state: DownloadState(phase: DownloadPhase.running, receivedBytes: 900),
    icon: NfIcons.download,
    ring: NfRing(progress: null),
    word: 'Downloading',
    name: 'Downloading',
    spoken: 'Downloading',
  ),
  (
    state: DownloadState(phase: DownloadPhase.paused, progress: .5),
    icon: NfIcons.pause,
    ring: NfRing(progress: .5),
    word: 'Paused',
    name: 'Download paused',
    spoken: 'Download paused, 50 percent',
  ),
  (
    // A busy site is waited for: a clock, no failure.
    state: DownloadState(
      phase: DownloadPhase.waiting,
      progress: .2,
      problem: DownloadProblem.siteBusy,
    ),
    icon: NfIcons.clock,
    ring: NfRing(progress: .2),
    word: 'Waiting',
    name: 'Download waiting',
    spoken: 'Download waiting, 20 percent',
  ),
  (
    state: DownloadState(
      phase: DownloadPhase.failed,
      progress: .8,
      problem: DownloadProblem.noSpace,
    ),
    icon: NfIcons.alert,
    ring: NfRing(tone: NfRingTone.danger),
    word: 'Failed',
    name: 'Download failed',
    spoken: 'Download failed',
  ),
  (
    state: savedOne,
    icon: NfIcons.check,
    ring: NfRing(tone: NfRingTone.success),
    word: 'Downloaded',
    name: 'Downloaded',
    spoken: 'Downloaded',
  ),
];

/// The download control on the card of episode [n], whatever it shows.
Finder downloadOf(int n) => find.byWidgetPredicate(
  (widget) => widget is EpisodeDownload && widget.look.episode.episode == n,
  description: 'the download control of episode $n',
);

/// Its button, off a TV; there while it shows something.
Finder downloadButton(int n) =>
    find.descendant(of: downloadOf(n), matching: find.byType(NfIconButton));

/// The card of episode [n].
Finder cardWith(int n) => find.byWidgetPredicate(
  (widget) => widget is EpisodeCard && widget.look.episode.episode == n,
  description: 'the card of episode $n',
);
