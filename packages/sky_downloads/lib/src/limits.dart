import 'package:meta/meta.dart';

import 'plain.dart';

const int _kb = 1024;
const int _mb = 1024 * _kb;

/// Every number of the engine.
///
/// The defaults are the ones of the plan. Tests use small ones, so that a film
/// of 1 MB shows what one of 4 GB would, and no test waits.
@immutable
final class EngineLimits with Plain {
  const EngineLimits({
    this.syncEvery = const Duration(seconds: 5),
    this.syncBytes = 16 * _mb,
    this.stretchBytes = 256 * _kb,
    this.roomBytes = 4 * _mb,
    this.firstLookBytes = _kb,
    this.pageLookBytes = 16 * _kb,
    this.compareBytes = 64 * _kb,
    this.compareFurther = const [16 * _mb, 256 * _mb],
    this.clipShare = 0.5,
    this.startsOverMost = 3,
    this.goesBackMost = 10,
    this.pieceBytes = 8 * _mb,
    this.severalFromBytes = 32 * _mb,
    this.connectionsInAll = 16,
    this.connectionsInAllOnWeakTv = 4,
    this.aheadBytes = 64 * _mb,
    this.aheadBytesOnWeakTv = 16 * _mb,
    this.partBytesMost = 64 * _mb,
    this.damagedMost = 3,
    this.cutPause = const Duration(seconds: 1),
    this.cutPauseMost = const Duration(minutes: 1),
    this.cutFarBytes = 16 * _mb,
    this.companyLingers = const Duration(seconds: 5),
    this.noNetworkAgain = const Duration(minutes: 2),
    this.noInternetWaits = const [Duration(minutes: 2)],
    this.otherNetworkQuiet = const Duration(seconds: 5),
    this.makesWayFor = const Duration(seconds: 90),
    this.comesBackEvery = const Duration(seconds: 30),
    this.noInternetMost = const Duration(days: 1),
    this.busyWaits = const [
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
      Duration(minutes: 10),
      Duration(minutes: 15),
    ],
    this.siteWaitMost = const Duration(hours: 1),
    this.triesMost = 8,
    this.connectWithin = const Duration(seconds: 30),
    this.answerWithin = const Duration(seconds: 30),
    this.quietMost = const Duration(seconds: 30),
    this.slowWithin = const Duration(minutes: 5),
    this.slowBytes = _mb,
    this.writeWithin = const Duration(minutes: 1),
    this.hopsMost = 10,
    this.renameWithin = const Duration(seconds: 10),
    this.fat32MostBytes = 4294967295,
    this.tickEvery = const Duration(milliseconds: 500),
    this.speedOver = const Duration(seconds: 5),
    this.timeLeftAfter = const Duration(seconds: 10),
    this.isolateStays = const Duration(seconds: 30),
    this.deathsMost = 3,
    this.begunMost = 3,
    this.surprisesMost = 3,
  });

  /// For an engine that has no screen, and that somebody else ends and starts
  /// again (plan 5C, R4). The system says there when there is a network, and a
  /// look every two minutes would keep the device awake for a day.
  static const EngineLimits withoutScreen = EngineLimits(
    noNetworkAgain: Duration.zero,
    noInternetWaits: [
      Duration(minutes: 2),
      Duration(minutes: 5),
      Duration(minutes: 10),
      Duration(minutes: 15),
      Duration(minutes: 30),
    ],
  );

  /// The limits in the plain form [plain]. A number that it doesn't name is the
  /// plan's, so an older sender is understood.
  factory EngineLimits.fromPlain(Object? plain) {
    const plan = EngineLimits();
    final from = PlainReader(plain);
    int count(String name, int planned) => from.maybeCount(name) ?? planned;
    Duration time(String name, Duration planned) =>
        switch (from.maybeCount(name)) {
          null => planned,
          final micros => Duration(microseconds: micros),
        };
    List<int> counts(String name, List<int> planned) => switch (from
        .maybe<List<Object?>>(name)) {
      null => planned,
      final list => [
        for (final count in list)
          if (count is int && count >= 0) count else throw const NotReadable(),
      ],
    };
    List<Duration> times(String name, List<Duration> planned) => [
      for (final micros in counts(name, [
        for (final time in planned) time.inMicroseconds,
      ]))
        Duration(microseconds: micros),
    ];
    return EngineLimits(
      syncEvery: time('syncEvery', plan.syncEvery),
      syncBytes: count('syncBytes', plan.syncBytes),
      stretchBytes: count('stretchBytes', plan.stretchBytes),
      roomBytes: count('roomBytes', plan.roomBytes),
      firstLookBytes: count('firstLookBytes', plan.firstLookBytes),
      pageLookBytes: count('pageLookBytes', plan.pageLookBytes),
      compareBytes: count('compareBytes', plan.compareBytes),
      compareFurther: counts('compareFurther', plan.compareFurther),
      clipShare: from.maybe<double>('clipShare') ?? plan.clipShare,
      startsOverMost: count('startsOverMost', plan.startsOverMost),
      goesBackMost: count('goesBackMost', plan.goesBackMost),
      pieceBytes: count('pieceBytes', plan.pieceBytes),
      severalFromBytes: count('severalFromBytes', plan.severalFromBytes),
      connectionsInAll: count('connectionsInAll', plan.connectionsInAll),
      connectionsInAllOnWeakTv: count(
        'connectionsInAllOnWeakTv',
        plan.connectionsInAllOnWeakTv,
      ),
      aheadBytes: count('aheadBytes', plan.aheadBytes),
      aheadBytesOnWeakTv: count('aheadBytesOnWeakTv', plan.aheadBytesOnWeakTv),
      partBytesMost: count('partBytesMost', plan.partBytesMost),
      damagedMost: count('damagedMost', plan.damagedMost),
      cutPause: time('cutPause', plan.cutPause),
      cutPauseMost: time('cutPauseMost', plan.cutPauseMost),
      cutFarBytes: count('cutFarBytes', plan.cutFarBytes),
      companyLingers: time('companyLingers', plan.companyLingers),
      noNetworkAgain: time('noNetworkAgain', plan.noNetworkAgain),
      noInternetWaits: times('noInternetWaits', plan.noInternetWaits),
      otherNetworkQuiet: time('otherNetworkQuiet', plan.otherNetworkQuiet),
      makesWayFor: time('makesWayFor', plan.makesWayFor),
      comesBackEvery: time('comesBackEvery', plan.comesBackEvery),
      noInternetMost: time('noInternetMost', plan.noInternetMost),
      busyWaits: times('busyWaits', plan.busyWaits),
      siteWaitMost: time('siteWaitMost', plan.siteWaitMost),
      triesMost: count('triesMost', plan.triesMost),
      connectWithin: time('connectWithin', plan.connectWithin),
      answerWithin: time('answerWithin', plan.answerWithin),
      quietMost: time('quietMost', plan.quietMost),
      slowWithin: time('slowWithin', plan.slowWithin),
      slowBytes: count('slowBytes', plan.slowBytes),
      writeWithin: time('writeWithin', plan.writeWithin),
      hopsMost: count('hopsMost', plan.hopsMost),
      renameWithin: time('renameWithin', plan.renameWithin),
      fat32MostBytes: count('fat32MostBytes', plan.fat32MostBytes),
      tickEvery: time('tickEvery', plan.tickEvery),
      speedOver: time('speedOver', plan.speedOver),
      timeLeftAfter: time('timeLeftAfter', plan.timeLeftAfter),
      isolateStays: time('isolateStays', plan.isolateStays),
      deathsMost: count('deathsMost', plan.deathsMost),
      begunMost: count('begunMost', plan.begunMost),
      surprisesMost: count('surprisesMost', plan.surprisesMost),
    );
  }

  /// The film is synced after this long, and after [syncBytes], whichever comes
  /// first. A power cut costs no more than that.
  final Duration syncEvery;

  /// See [syncEvery].
  final int syncBytes;

  /// How much is read, compared or written in one go.
  final int stretchBytes;

  /// How much a film gives back at most when it finds the drive full: the app's
  /// own files lie there too, and have to say that it has stopped.
  final int roomBytes;

  /// What of an answer is looked at before anything else happens.
  final int firstLookBytes;

  /// The same for a web page, where a bot check's marks can stand further back.
  final int pageLookBytes;

  /// How much of what is there is asked for again, and compared, before a
  /// download goes on.
  final int compareBytes;

  /// How much further back it is compared when that differs: first by this many
  /// bytes, then by that many, then from the start.
  final List<int> compareFurther;

  /// A film that is smaller than this share of ours is a short clip in the
  /// place of one that is gone.
  final double clipShare;

  /// How often one download may start from the beginning: at this one it has
  /// failed.
  final int startsOverMost;

  /// How often one download may give up some of what is there, because the site
  /// sends something else now: at this one it has failed. Those from the
  /// beginning count too.
  final int goesBackMost;

  /// How much of a film one of several connections fetches at a time.
  final int pieceBytes;

  /// The smallest film for which there are several connections.
  final int severalFromBytes;

  /// The connections of all films together. Each film has one all the same.
  final int connectionsInAll;

  /// [connectionsInAll] on a TV with little memory. The app knows which is one.
  final int connectionsInAllOnWeakTv;

  /// How much of all streams may wait in memory for its turn to be written.
  final int aheadBytes;

  /// [aheadBytes] on a TV with little memory.
  final int aheadBytesOnWeakTv;

  /// The largest part of a stream. Unlocked and joined it stands in memory
  /// several times.
  final int partBytesMost;

  /// How often a part of a stream may come damaged: at this one the film has
  /// failed.
  final int damagedMost;

  /// The pause after a cut line that got further.
  final Duration cutPause;

  /// The longest that this pause gets by doubling.
  final Duration cutPauseMost;

  /// How much has to arrive between two cuts, so that the pause doesn't double.
  final int cutFarBytes;

  /// How long a site may count a line that is closed already. What it refuses in
  /// that time is no verdict on a link.
  final Duration companyLingers;

  /// How often a site is asked again although the system has no network. Never
  /// when it is zero: then only somebody who knows of a network can say so.
  final Duration noNetworkAgain;

  /// The waits for a network without internet, one after the other. The last one
  /// goes on.
  final List<Duration> noInternetWaits;

  /// How long a connection may bring nothing after the network has changed.
  final Duration otherNetworkQuiet;

  /// How long the downloads make way for a film that is being watched, when
  /// nobody says again that it needs the line.
  final Duration makesWayFor;

  /// The time between two downloads that come back after that. All at once would
  /// take the line from the film again.
  final Duration comesBackEvery;

  /// How long a network without internet is waited for, before tries count.
  final Duration noInternetMost;

  /// The waits for a busy site, one after the other. The last one goes on.
  final List<Duration> busyWaits;

  /// The longest wait that a site can ask for.
  final Duration siteWaitMost;

  /// How many tries in a row may bring nothing: this one is the last.
  final int triesMost;

  /// How long connecting may take.
  final Duration connectWithin;

  /// How long the head of an answer may take.
  final Duration answerWithin;

  /// How long an answer may bring nothing.
  final Duration quietMost;

  /// Less than [slowBytes] in this time is as good as a cut line.
  final Duration slowWithin;

  /// See [slowWithin].
  final int slowBytes;

  /// How long a write may take, before the folder counts as gone.
  final Duration writeWithin;

  /// How many redirects are followed.
  final int hopsMost;

  /// How long a rename that something holds up is tried again.
  final Duration renameWithin;

  /// The largest file that a FAT32 drive holds.
  final int fat32MostBytes;

  /// The shortest time between two ticks of one download.
  final Duration tickEvery;

  /// The time over which a speed is measured.
  final Duration speedOver;

  /// How long a film has to run before the time left is said.
  final Duration timeLeftAfter;

  /// How long the isolate stays after its last download.
  final Duration isolateStays;

  /// How often the isolate may die at one film: this one is the last.
  final int deathsMost;

  /// How often a film may have been begun in a row, and the process have ended
  /// with it, before it waits for the app. At twice that it has failed.
  final int begunMost;

  /// How often one film may end with an error that nobody expected: this one is
  /// the last.
  final int surprisesMost;

  @override
  Map<String, Object?> toPlain() => {
    'syncEvery': syncEvery.inMicroseconds,
    'syncBytes': syncBytes,
    'stretchBytes': stretchBytes,
    'roomBytes': roomBytes,
    'firstLookBytes': firstLookBytes,
    'pageLookBytes': pageLookBytes,
    'compareBytes': compareBytes,
    'compareFurther': compareFurther,
    'clipShare': clipShare,
    'startsOverMost': startsOverMost,
    'goesBackMost': goesBackMost,
    'pieceBytes': pieceBytes,
    'severalFromBytes': severalFromBytes,
    'connectionsInAll': connectionsInAll,
    'connectionsInAllOnWeakTv': connectionsInAllOnWeakTv,
    'aheadBytes': aheadBytes,
    'aheadBytesOnWeakTv': aheadBytesOnWeakTv,
    'partBytesMost': partBytesMost,
    'damagedMost': damagedMost,
    'cutPause': cutPause.inMicroseconds,
    'cutPauseMost': cutPauseMost.inMicroseconds,
    'cutFarBytes': cutFarBytes,
    'companyLingers': companyLingers.inMicroseconds,
    'noNetworkAgain': noNetworkAgain.inMicroseconds,
    'noInternetWaits': [
      for (final wait in noInternetWaits) wait.inMicroseconds,
    ],
    'otherNetworkQuiet': otherNetworkQuiet.inMicroseconds,
    'makesWayFor': makesWayFor.inMicroseconds,
    'comesBackEvery': comesBackEvery.inMicroseconds,
    'noInternetMost': noInternetMost.inMicroseconds,
    'busyWaits': [for (final wait in busyWaits) wait.inMicroseconds],
    'siteWaitMost': siteWaitMost.inMicroseconds,
    'triesMost': triesMost,
    'connectWithin': connectWithin.inMicroseconds,
    'answerWithin': answerWithin.inMicroseconds,
    'quietMost': quietMost.inMicroseconds,
    'slowWithin': slowWithin.inMicroseconds,
    'slowBytes': slowBytes,
    'writeWithin': writeWithin.inMicroseconds,
    'hopsMost': hopsMost,
    'renameWithin': renameWithin.inMicroseconds,
    'fat32MostBytes': fat32MostBytes,
    'tickEvery': tickEvery.inMicroseconds,
    'speedOver': speedOver.inMicroseconds,
    'timeLeftAfter': timeLeftAfter.inMicroseconds,
    'isolateStays': isolateStays.inMicroseconds,
    'deathsMost': deathsMost,
    'begunMost': begunMost,
    'surprisesMost': surprisesMost,
  };
}
