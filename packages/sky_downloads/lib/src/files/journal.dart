import 'dart:typed_data';

import '../plain.dart';
import '../port.dart';
import 'byte_ranges.dart';
import 'stream_stand.dart';
import 'versioned_file.dart';

/// How a download stands when nobody works at it.
///
/// The names stand in the journal, so a value is never renamed.
enum JournalPhase {
  /// It is to go on: it waits for its turn, or ran when the app ended.
  going,

  /// It goes on by itself later.
  waiting,

  /// It was paused.
  paused,

  /// It has ended without its file.
  stopped,

  /// Its file is there under its name.
  done,
}

/// How far a download is: the file `journal.json`. The engine alone writes it.
///
/// **It never names a byte that the disk doesn't have after a power cut.** So
/// `PartRecord` is the only one that writes it. A journal is a value; what
/// belongs together changes together.
final class Journal with Plain {
  /// The journal of a download that has just begun.
  const Journal()
    : this._(
        size: null,
        have: ByteRanges.none,
        ranges: null,
        phase: JournalPhase.going,
        waitsFor: null,
        pausedBy: null,
        stoppedBy: null,
        tries: 0,
        restarts: 0,
        begun: 0,
        stream: null,
        isOfList: false,
        link: null,
        next: null,
        file: null,
      );

  const Journal._({
    required this.size,
    required this.have,
    required this.ranges,
    required this.phase,
    required this.waitsFor,
    required this.pausedBy,
    required this.stoppedBy,
    required this.tries,
    required this.restarts,
    required this.begun,
    required this.stream,
    required this.isOfList,
    required this.link,
    required this.next,
    required this.file,
  });

  /// The journal in the plain form [plain]. One that contradicts itself, that
  /// has a byte behind its end or is done without all of them, isn't readable.
  factory Journal.fromPlain(Object? plain) {
    final from = PlainReader(plain);
    final phase =
        from.maybeNamed('phase', JournalPhase.values) ??
        (throw const NotReadable());
    final journal = Journal._(
      size: from.maybeCount('size'),
      have: ByteRanges.fromPlain(from.read<Object>('have')),
      ranges: from.maybe('ranges'),
      phase: phase,
      waitsFor: phase == JournalPhase.waiting
          ? from.maybeNamed('reason', WaitReason.values) ??
                (throw const NotReadable())
          : null,
      pausedBy: phase == JournalPhase.paused
          ? from.maybeNamed('by', PausedBy.values) ?? PausedBy.order
          : null,
      stoppedBy: phase == JournalPhase.stopped
          ? from.maybeNamed('reason', StopReason.values) ??
                (throw const NotReadable())
          : null,
      tries: from.maybeCount('tries') ?? 0,
      restarts: from.maybeCount('restarts') ?? 0,
      begun: from.maybeCount('begun') ?? 0,
      stream: switch (from.maybe<Object>('stream')) {
        null => null,
        final stream => StreamStand.fromPlain(stream),
      },
      isOfList: from.maybe('ofList') ?? false,
      link: from.maybe('link'),
      next: phase == JournalPhase.waiting ? from.maybeMoment('next') : null,
      file: from.maybe('file'),
    );
    if (!journal._holds) throw const NotReadable();
    return journal;
  }

  /// The version this app writes, and the newest it can read.
  static const int version = 1;

  /// What stands in [bytes], the ones of a `journal.json`.
  static FileRead<Journal> read(Uint8List? bytes) =>
      readVersioned(bytes, version: version, read: Journal.fromPlain);

  /// The size of the film, when it is known.
  final int? size;

  /// The bytes that are there, also after a power cut.
  final ByteRanges have;

  /// Whether the site gives a stretch when asked for one, when that is known.
  final bool? ranges;

  final JournalPhase phase;

  /// What a waiting one waits for.
  final WaitReason? waitsFor;

  /// Who paused a paused one.
  final PausedBy? pausedBy;

  /// Why a stopped one has ended.
  final StopReason? stoppedBy;

  /// How many tries in a row have brought nothing.
  final int tries;

  /// How often it has started from the beginning, or from a place in the middle,
  /// because the site has sent something else.
  final int restarts;

  /// How often in a row it was begun, and nobody has written down how that went
  /// on: no byte got safe, and no run came to an end. So the process has ended
  /// with it each time.
  final int begun;

  /// How far a stream's file is, or null when a film is fetched as it is.
  final StreamStand? stream;

  /// Whether what is there is a film that is fetched as it is, and that a list
  /// has led to: the one part that the list has.
  final bool isOfList;

  /// The mark of the last link that has brought something of the film
  /// (`Recipe.linkMark`). A link that a person has just chosen may bring another
  /// film, but only until it is this one.
  final String? link;

  /// When a waiting one is tried again.
  final DateTime? next;

  /// The film's final path. It is written down before the part is renamed, so
  /// after a kill it says where to look.
  final String? file;

  /// Whether every byte of the film is there. Full length alone isn't that: the
  /// last piece can be there first.
  bool get isWhole {
    final size = this.size;
    return size != null && size > 0 && have.covers(size);
  }

  /// Whether it can be true at all.
  bool get _holds {
    final size = this.size;
    if (size != null && have.end > size) return false;
    return phase != JournalPhase.done || (isWhole && file != null);
  }

  /// To go on, or going on.
  Journal going() => _as(JournalPhase.going);

  /// Whether the next engine goes on with it.
  bool get isToGoOn => switch (phase) {
    JournalPhase.going || JournalPhase.waiting => true,
    JournalPhase.paused || JournalPhase.stopped || JournalPhase.done => false,
  };

  /// Waiting for [reason], and tried again at [next].
  Journal waiting(WaitReason reason, {DateTime? next}) => _as(
    JournalPhase.waiting,
    waitsFor: reason,
    next: next == null ? null : plainMoment(next),
  );

  /// Paused, by whoever that was.
  Journal paused([PausedBy by = PausedBy.order]) =>
      _as(JournalPhase.paused, pausedBy: by);

  /// Ended, for [reason].
  Journal stopped(StopReason reason) =>
      _as(JournalPhase.stopped, stoppedBy: reason);

  /// Done. All its bytes have to be there, and its [file] to be named.
  Journal done() => withBegun(0)._as(JournalPhase.done);

  /// With the film's [size], or without one when nobody knows it.
  Journal sized(int? size) => _copy(size: () => size);

  /// With what is known of the site's [ranges].
  Journal withRanges(bool? ranges) => _copy(ranges: () => ranges);

  /// With these [tries] in a row that brought nothing.
  Journal withTries(int tries) => _copy(tries: tries);

  /// Started from the beginning so many times: [restarts].
  Journal withRestarts(int restarts) => _copy(restarts: restarts);

  /// Started from the beginning once more.
  Journal startedOver() => withRestarts(restarts + 1);

  /// Begun so many times without a word of how that went: [begun].
  Journal withBegun(int begun) => _copy(begun: begun);

  /// With what there is of a [stream], or as a film that is fetched as it is.
  /// That one [isOfList] when a list has led to it.
  Journal withStream(StreamStand? stream, {bool isOfList = false}) =>
      _copy(stream: () => stream, isOfList: isOfList);

  /// With something that the link with the mark [link] has brought.
  Journal broughtBy(String link) => _copy(link: link);

  /// With the film's final path.
  Journal named(String? file) => _copy(file: () => file);

  /// With these bytes. Only `PartRecord` may say that they are there.
  Journal having(ByteRanges have) => _copy(have: have);

  Journal _as(
    JournalPhase phase, {
    WaitReason? waitsFor,
    PausedBy? pausedBy,
    StopReason? stoppedBy,
    DateTime? next,
  }) => Journal._(
    size: size,
    have: have,
    ranges: ranges,
    phase: phase,
    waitsFor: waitsFor,
    pausedBy: pausedBy,
    stoppedBy: stoppedBy,
    tries: tries,
    restarts: restarts,
    begun: begun,
    stream: stream,
    isOfList: isOfList,
    link: link,
    next: next,
    file: file,
  )._checked;

  Journal _copy({
    int? Function()? size,
    ByteRanges? have,
    bool? Function()? ranges,
    int? tries,
    int? restarts,
    int? begun,
    StreamStand? Function()? stream,
    bool? isOfList,
    String? link,
    String? Function()? file,
  }) => Journal._(
    size: size == null ? this.size : size(),
    have: have ?? this.have,
    ranges: ranges == null ? this.ranges : ranges(),
    phase: phase,
    waitsFor: waitsFor,
    pausedBy: pausedBy,
    stoppedBy: stoppedBy,
    tries: tries ?? this.tries,
    restarts: restarts ?? this.restarts,
    begun: begun ?? this.begun,
    stream: stream == null ? this.stream : stream(),
    isOfList: isOfList ?? this.isOfList,
    link: link ?? this.link,
    next: next,
    file: file == null ? this.file : file(),
  )._checked;

  /// This one, when it can be true. Else whoever changed it is wrong, and it
  /// must not come into the file.
  Journal get _checked =>
      _holds ? this : throw StateError('A journal that can not be true: $this');

  /// The file's bytes.
  Uint8List toBytes() => versionedBytes(version, toPlain());

  @override
  Map<String, Object?> toPlain() => {
    'size': ?size,
    'have': have.toPlain(),
    'ranges': ?ranges,
    'phase': phase.name,
    'reason': ?(waitsFor?.name ?? stoppedBy?.name),
    'by': ?pausedBy?.name,
    'tries': tries,
    'restarts': restarts,
    if (begun > 0) 'begun': begun,
    'stream': ?stream?.toPlain(),
    if (isOfList) 'ofList': true,
    'link': ?link,
    'next': ?next?.millisecondsSinceEpoch,
    'file': ?file,
  };

  @override
  String toString() => 'Journal(${phase.name}, ${have.bytes} of $size)';
}
