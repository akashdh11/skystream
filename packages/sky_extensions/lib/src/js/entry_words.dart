/// The entry a JS worker is running, published in two native words that the
/// pool reads from its own isolate (Ruling 2D-32).
///
/// The worker allocates the words once and never frees them, as the kill
/// flag's opaque is never freed. It hands their addresses and its base
/// instant to the pool in `WorkerReady`. The words are:
/// - the id of the slot whose runtime the worker is inside, or 0 between
///   entries;
/// - that entry's own deadline, in milliseconds from the base instant (the
///   worker's start, on `jsMonotonicNow`'s clock), kept modulo 2^32 in a
///   32-bit word: an aligned 32-bit load or store is atomic on every target.
///   The reader rebuilds the deadline nearest to now, which is exact for any
///   deadline within about 24 days of now, however long the worker has run.
///
/// **Writing.** The worker clears the slot word before it changes the
/// deadline word, and sets the slot word last.
///
/// **Reading.** The pool reads the slot word on both sides of the deadline
/// word. A reader that sees the same slot twice therefore never pairs it with
/// another entry's deadline; one that sees two slots knows the worker is moving
/// on.
///
/// A slot's id is never 0: the pool numbers slots from 1.
library;

import 'dart:ffi';

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart'
    show QuickJsRuntime2;

import 'protocol.dart';

/// An entry the worker publishes: the slot it is inside, and the entry's own
/// deadline on `jsMonotonicNow`'s clock.
final class JsEntry {
  const JsEntry(this.slotId, this.deadlineNs);

  final int slotId;
  final int deadlineNs;

  @override
  String toString() => 'JsEntry(slot $slotId)';
}

/// The two words of one worker, as the worker writes them or the pool reads
/// them.
final class JsEntryWords {
  /// The words at [slotAddress] and [deadlineAddress], with deadlines counted
  /// from [baseNs]: what `WorkerReady` hands the pool.
  JsEntryWords.at({
    required this.slotAddress,
    required this.deadlineAddress,
    required this.baseNs,
  });

  /// Allocates a worker's two words, zeroed and never freed, with now as the
  /// base.
  factory JsEntryWords.allocate() {
    final first = QuickJsRuntime2.allocateWords(2);
    return JsEntryWords.at(
      slotAddress: first,
      deadlineAddress: first + _wordBytes,
      baseNs: jsMonotonicNow(),
    );
  }

  final int slotAddress;
  final int deadlineAddress;

  /// The instant deadlines count from: the worker's start.
  final int baseNs;

  /// What [read] answers while the worker is between one entry and the next.
  static const changing = JsEntry(0, 0);

  Pointer<Int32> get _slot => Pointer<Int32>.fromAddress(slotAddress);
  Pointer<Int32> get _deadline => Pointer<Int32>.fromAddress(deadlineAddress);

  /// Publishes that the worker is entering [slotId]'s runtime, which runs
  /// until [deadlineNs]. Answers what was published before, for [restore].
  (int, int) enter(int slotId, int deadlineNs) {
    final previous = (_slot.value, _deadline.value);
    _publish(slotId, _msFromBase(deadlineNs));
    return previous;
  }

  /// Publishes [previous] again, as [enter] answered it: the worker has left
  /// the entry it entered then.
  void restore((int, int) previous) => _publish(previous.$1, previous.$2);

  void _publish(int slotId, int deadlineMs) {
    _slot.value = 0;
    _deadline.value = deadlineMs;
    if (slotId != 0) _slot.value = slotId;
  }

  /// The entry the worker is inside: null when it is inside none, and
  /// [changing] while it moves from one to another.
  JsEntry? read() {
    final slotId = _slot.value;
    final word = _deadline.value;
    if (_slot.value != slotId) return changing;
    if (slotId == 0) return null;
    return JsEntry(slotId, _deadlineOf(word));
  }

  /// [deadlineNs] in whole milliseconds after the base, rounded up, modulo
  /// 2^32 as a signed word.
  int _msFromBase(int deadlineNs) =>
      ((deadlineNs - baseNs + _nsPerMs - 1) ~/ _nsPerMs).toSigned(32);

  /// The deadline [word] stands for. Of every instant it can mean, 2^32 ms
  /// apart, it is the one nearest now.
  int _deadlineOf(int word) {
    final nowMs = (jsMonotonicNow() - baseNs) ~/ _nsPerMs;
    return baseNs + (nowMs + (word - nowMs).toSigned(32)) * _nsPerMs;
  }
}

const _wordBytes = 4;
const _nsPerMs = 1000 * 1000;
