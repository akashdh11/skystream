/// A slot's run clock (Rulings 2E-3 and 2E-17), in two native words that the
/// worker and the pool share.
///
/// A slot's bridge slot holds its run clock while the run waits on the main
/// isolate, as for a bot check a person works through. A call's deadline then
/// moves later by the time held while the call is open, up to its hard
/// deadline. Both sides need the hold the moment it is taken:
/// - the worker, at every deadline check, every entry it publishes, and every
///   tick of its kind;
/// - the pool, for its wedge watch and for each attempt of a call.
///
/// A message would wait in the worker behind whatever entry it runs for
/// another slot. So the clock lives in two 32-bit words, which the worker
/// allocates when the slot opens and hands over in `SlotOpened`, as it hands
/// over the kill flag. The pool alone writes them, from its own isolate. They
/// are never freed, as the kill flag's opaque is not, so a late write lands in
/// memory that is still the slot's. An aligned 32-bit load or store is atomic
/// on every target.
///
/// The words are:
/// - **`heldSinceMs`**: 0 while the clock runs. While it is held, when the
///   hold began, in milliseconds from the worker's base instant (its entry
///   words'), plus 1, kept modulo 2^32 as a signed word. The reader rebuilds
///   the instant nearest now, as the entry words' deadline is rebuilt.
/// - **`heldTotalMs`**: the milliseconds of every hold let go.
///
/// **Writing** (the pool alone, which keeps the nesting count). The first hold
/// writes `heldSinceMs`, rounded down, so the hold reads as begun a little
/// early. The release that lets the last hold go adds the hold's span,
/// rounded up, to `heldTotalMs`, then clears `heldSinceMs`. A reader between
/// the two writes counts the span twice: a later deadline, never an earlier
/// one.
///
/// **Reading** (both sides). `heldSinceMs` first, then `heldTotalMs`. So a
/// reader that sees the clock running again also sees the total that the
/// hold just added to.
///
/// **What a slot leaves behind** (the final review's M7). A slot's two words
/// are never freed, and neither is QuickJS's runtime opaque that holds its
/// kill flag (`libfastdev_quickjs_runtime.cpp`). That was 2D's design for
/// long-lived slots; with a Nuvio slot per run it leaves about 60 to 100
/// bytes of native memory a run for the life of the process, some 0.4 MB
/// over 4,000 runs. It is kept so on purpose: recycling a closed slot's
/// words for a new slot would let a late write of the old slot's hold land
/// in the new slot's clock.
library;

import 'dart:ffi';
import 'dart:math' as math;

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart'
    show QuickJsRuntime2;

/// One slot's run clock words: the worker reads them, and the pool writes them
/// and reads them.
final class RunClockWords {
  /// The words at [address], with holds counted from [baseNs]: the worker's
  /// base instant, which `WorkerReady` hands the pool.
  RunClockWords.at(this.address, {required this.baseNs});

  /// Allocates a slot's two words, zeroed, so the clock runs and has never
  /// been held, and never freed. Holds count from [baseNs], the worker's base
  /// instant.
  factory RunClockWords.allocate({required int baseNs}) =>
      RunClockWords.at(QuickJsRuntime2.allocateWords(2), baseNs: baseNs);

  /// The address of the first word, `heldSinceMs`; `heldTotalMs` follows it.
  final int address;

  /// The instant holds count from, on `jsMonotonicNow`'s clock.
  final int baseNs;

  Pointer<Int32> get _since => Pointer<Int32>.fromAddress(address);
  Pointer<Int32> get _total => Pointer<Int32>.fromAddress(address + _wordBytes);

  // -- Reading (both sides) ---------------------------------------------------

  /// Whether the clock is held now.
  bool get isHeld {
    final held = _since.value != 0;
    if (held) _wasHeld = true;
    return held;
  }

  /// Whether this view of the words has ever seen the clock held: a hold
  /// under way, or the total of one let go. A clock never held cannot be read
  /// torn, so its reader need not read it twice (Ruling 2E-21).
  bool get wasHeld => _wasHeld;
  bool _wasHeld = false;

  /// The time the clock has been held, in ns, at [nowNs]: every hold let go,
  /// and the one taken now, so far. It never goes down while [nowNs] goes up.
  int heldNs(int nowNs) {
    // The order matters: see the library's doc.
    final since = _since.value;
    final totalMs = _total.value;
    if (since != 0 || totalMs != 0) _wasHeld = true;
    var held = totalMs * _nsPerMs;
    if (since != 0) {
      final began = _instantOf(since - 1, nowNs);
      if (nowNs > began) held += nowNs - began;
    }
    return held;
  }

  /// The instant [wordMs] stands for, in milliseconds from [baseNs] modulo
  /// 2^32: of every instant it can mean, the one nearest [nowNs].
  int _instantOf(int wordMs, int nowNs) {
    final nowMs = (nowNs - baseNs) ~/ _nsPerMs;
    return baseNs + (nowMs + (wordMs - nowMs).toSigned(32)) * _nsPerMs;
  }

  // -- Writing (the pool alone) -----------------------------------------------

  /// The holds taken and not yet let go: the pool's count, never in the words.
  int _holds = 0;

  /// When the current hold began, in whole milliseconds from [baseNs].
  int _heldSinceMs = 0;

  /// What `heldTotalMs` holds.
  int _heldTotalMs = 0;

  /// Takes a hold at [nowNs] when [held], or lets one go. Holds nest: two
  /// holds need two releases. Only the first hold and the release that lets
  /// the last one go write the words; a release with no hold does nothing.
  /// For the pool alone.
  void hold({required bool held, required int nowNs}) {
    if (held) {
      if (_holds++ > 0) return;
      _heldSinceMs = (nowNs - baseNs) ~/ _nsPerMs;
      var word = (_heldSinceMs + 1).toSigned(32);
      // 0 means "running": a hold that would write it reads as begun 1 ms
      // earlier instead, which moves a deadline later, never earlier.
      if (word == 0) word = -1;
      _since.value = word;
      return;
    }
    if (_holds == 0 || --_holds > 0) return;
    final nowMs = (nowNs - baseNs + _nsPerMs - 1) ~/ _nsPerMs;
    final spanMs = math.max(0, nowMs - _heldSinceMs);
    _heldTotalMs = math.min(_heldTotalMs + spanMs, _maxWord);
    // The total first, then the hold's end: see the library's doc.
    _total.value = _heldTotalMs;
    _since.value = 0;
  }

  @override
  String toString() => 'RunClockWords(${isHeld ? 'held' : 'running'})';
}

const _wordBytes = 4;
const _nsPerMs = 1000 * 1000;
const _maxWord = 0x7fffffff;
