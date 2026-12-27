/// The drop at a critical memory warning that Home's three feeds and
/// Search's results share (Ruling 3D-16, I1; Ruling 3H-6; Ruling 3H-28; Ruling
/// 3G-7), and the priming of their return (Rulings 3G-45 and 3G-119):
/// [PressureDrop], a mixin for a keep-alive notifier, over the
/// [PressureDropHolder] each of its builds makes. `HomeFeed`,
/// `ContinueWatching`, `SyncedProgressFeed` and `SearchResults` drop by it
/// alone, so one warning drops them under one rule (Ruling 3H-38), and each
/// build is primed by the same rule.
///
/// **The protocol:**
/// - **the critical level alone:** `MemoryPressureLevel.background`, no sign
///   the process goes, keeps everything;
/// - **the current build's holder, open:** a warning for a holder that is no
///   longer the current build's, or that has closed, changes nothing;
/// - **an unwatched holder drops at once, and a watched one is marked due:**
///   it drops once its last watcher goes (`ref.onCancel`), a microtask on,
///   and only if it is then still the current build's holder, open and
///   unwatched;
/// - **the drop**, in this order: the notifier's dropped state, which its
///   `build()` never returns; the holder's own [PressureDropHolder.drop]; the
///   holder let go; `ref.invalidateSelf()`;
/// - **the priming:** a build made while nothing watches it takes, a
///   microtask on, a momentary listen of its own provider, so that the next
///   listener's coming brings `onResume` (`holdForDrop`).
///
/// **Four facts of riverpod 3.4.3 it leans on:**
/// - `ref.invalidateSelf()` on a paused provider runs its disposers and
///   schedules no rebuild (`riverpod-3.4.3/lib/src/core/element.dart:816-838`):
///   so a dropped notifier keeps only its dropped state until something
///   builds it again. That is any of three, for every holder: a watcher's
///   return; a read; or a covered screen's rebuild, as a rotation, a resize,
///   or a change of the locale or the text's size makes it under a covering
///   page, whose paused watch flushes the controller and, through the
///   controller's listen, the notifier. The last two build it while nothing
///   watches it;
/// - an element's own `ref.listen` and `ref.watch` pause while nothing
///   watches it (`element.dart:1008-1012`), which is when the warning must be
///   heard: so the warning comes through the memory-pressure bus, a plain
///   callback Riverpod never pauses, registered once a build;
/// - a lifecycle callback such as `onCancel` may set no state
///   (`riverpod-3.4.3/lib/src/core/ref.dart:231-236`): so a due drop runs a
///   microtask after the leave;
/// - `onResume` comes only to a provider cancelled since it was built
///   (`element.dart:1191`), by a flag its disposal resets (`:1275`), a
///   drop's included, and that only its last active listener's going
///   (`:1195-1198`) or a paused listen joining it while inactive
///   (`:1039-1047`) sets: so a build made while nothing watches it, with no
///   listener coming or going, as a covered screen's rebuild makes one, is
///   primed.
///
/// What each notifier's drop sets stays its own, and so does its holder,
/// which stays private to its file.
library;

import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show protected;
import 'package:riverpod_annotation/riverpod_annotation.dart'
    show AnyNotifier, Ref;
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;

/// What one build of a [PressureDrop] notifier holds, as the drop sees it:
/// whether it is closed, whether something watches it, whether a drop is due,
/// its leave and its drop. It touches neither `ref` nor `state`.
///
/// A base class, so that every holder carries the mark [PressureDrop] keeps
/// on it ([dropDue]).
abstract base class PressureDropHolder {
  /// Whether it is closed: its build disposed, or it dropped.
  bool get closed;

  /// Whether something watches it now: its notifier has an active listener.
  /// Home's feeds read it as Home shown; Continue watching as the list
  /// watched.
  bool get watched;

  /// Whether a critical warning came while it was watched: it drops once its
  /// last watcher goes. Only [PressureDrop] marks it, and nothing clears it:
  /// a holder watched again before its drop drops at its next leave.
  bool get dropDue => _dropDue;
  bool _dropDue = false;

  /// Whether its build's priming has been scheduled: once a build, by
  /// [PressureDrop] alone (Ruling 3G-50).
  bool _primed = false;

  /// Its last watcher went (`ref.onCancel`): whatever it does at once, before
  /// a due drop is decided. Nothing, unless it says otherwise.
  void leave() {}

  /// The drop's second step: closed, and its own references let go.
  void drop();
}

/// The drop at a critical memory warning (Ruling 3H-28), for a keep-alive
/// notifier whose build makes a [PressureDropHolder] of type [H]: the
/// library's protocol, written once.
///
/// Each build calls [holdNone] first, then [holdForDrop] with the holder it
/// makes, where it registers its disposers. [dropNow] drops at once, for a
/// notifier's own release. The notifier gives the state the drop sets,
/// [droppedState].
mixin PressureDrop<H extends PressureDropHolder, StateT, ValueT>
    on AnyNotifier<StateT, ValueT> {
  H? _holder;

  /// The current build's holder: none from the start of a build until it
  /// holds one ([holdForDrop]), and none once it has dropped.
  @protected
  H? get holder => _holder;

  /// The state the drop sets: the notifier's own, which its `build()` never
  /// returns.
  @protected
  StateT get droppedState;

  /// No holder: called first in each build, so that a build that makes none
  /// holds none.
  @protected
  void holdNone() => _holder = null;

  /// [holder], made by this build, held as its own, with its drop hooked:
  /// registered on the memory-pressure bus until the build is disposed, and
  /// told when its last watcher goes (`ref.onCancel`). Its return is primed
  /// with [listenOnce], the notifier's momentary listen of its own provider
  /// through the container, closed at once:
  /// `() => built.container.listen(<its provider>, (_, _) {}).close()`.
  ///
  /// **The priming** (Ruling 3G-45, for every holder by Ruling 3G-119): a
  /// read's own listen arms the next `onResume` as the read ends; a covered
  /// screen's rebuild after a drop arms nothing, since no listener comes or
  /// goes. The pop would then bring no `onResume`: Home's feed would show its
  /// snapshot and never load, the synced row would stay not known, Continue
  /// watching would read history under the page, and Search's run would
  /// stay paused. So each build schedules its priming once (Ruling 3G-50), a
  /// microtask on. If the build is then still the current one, its holder
  /// open and unwatched, [listenOnce] runs:
  /// - **its listen** brings `onResume` after a read, whose return, a
  ///   microtask on, finds the holder unwatched and does nothing;
  /// - **its close** brings `onCancel`, the holder's leave, and arms the
  ///   next listener's coming: that brings `onResume`, the return. A
  ///   stream's notifier has its stream paused by that `onCancel` too.
  ///
  /// A microtask is no lifecycle callback, so it may listen; and it, not the
  /// build, tells whether the build was made unwatched, since Riverpod reads
  /// `isPaused` false inside a build (`ref.dart:128`). It leaves a watched
  /// holder alone, and never builds a dropped or replaced one again. Being
  /// one-shot, a priming moved into `onResume` or `onCancel`, which its own
  /// listen would bring again, can never loop.
  @protected
  void holdForDrop(H holder, {required void Function() listenOnce}) {
    _holder = holder;
    final built = ref;
    ref
      ..onDispose(
        ref
            .read(memoryPressureBusProvider)
            .register((level) => _onMemoryPressure(holder, level)),
      )
      ..onCancel(() => _onLeave(holder));
    _prime(holder, built, listenOnce);
  }

  /// The drop, now, in this order:
  /// 1. [droppedState];
  /// 2. the holder's own [PressureDropHolder.drop];
  /// 3. the holder let go;
  /// 4. `ref.invalidateSelf()`, which on a paused provider runs its disposers
  ///    and schedules no rebuild, so that the notifier keeps only that state
  ///    until something builds it again: a watcher's return, a read, or a
  ///    covered screen's rebuild, the last two while nothing watches it,
  ///    which the build's priming covers ([holdForDrop]).
  ///
  /// Its listeners hear [droppedState] before its disposers run. Call it only
  /// while nothing watches the notifier, and never in a lifecycle callback.
  @protected
  void dropNow() {
    state = droppedState;
    _holder?.drop();
    _holder = null;
    ref.invalidateSelf();
  }

  /// A memory warning at [level] for [holder]: at
  /// [MemoryPressureLevel.critical] the current build's open holder drops now
  /// while nothing watches it, else once its last watcher goes; `background`
  /// keeps it.
  void _onMemoryPressure(H holder, MemoryPressureLevel level) {
    if (level != MemoryPressureLevel.critical ||
        !identical(_holder, holder) ||
        holder.closed) {
      return;
    }
    if (holder.watched) {
      holder._dropDue = true;
    } else {
      dropNow();
    }
  }

  /// [holder]'s last watcher went (`ref.onCancel`): its own leave at once. A
  /// drop due since a critical warning while it was watched runs once the
  /// callback has ended, since a lifecycle callback may set no state; and
  /// only if [holder] is then still the current build's, open and unwatched.
  void _onLeave(H holder) {
    holder.leave();
    if (!holder._dropDue) return;
    scheduleMicrotask(() {
      if (identical(_holder, holder) && !holder.closed && !holder.watched) {
        dropNow();
      }
    });
  }

  /// The priming of [holder]'s build, [built] ([holdForDrop]): once for the
  /// build, a microtask on, [listenOnce] while [built] is still the current
  /// build, [holder] its holder, open and unwatched.
  void _prime(H holder, Ref built, void Function() listenOnce) {
    if (holder._primed) return;
    holder._primed = true;
    scheduleMicrotask(() {
      if (built.mounted &&
          identical(_holder, holder) &&
          !holder.closed &&
          !holder.watched) {
        listenOnce();
      }
    });
  }
}
