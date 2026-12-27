import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import 'event_batch.dart';
import 'event_decoder.dart';
import 'libmpv.dart';
import 'library_locator.dart';
import 'node_codec.dart';
import 'structs.dart';

/// What [runMpv] is started with.
@immutable
final class MpvLaunch {
  const MpvLaunch({
    required this.app,
    required this.plan,
    required this.options,
    required this.logLevel,
  });

  /// Where everything [runMpv] has to tell goes.
  final SendPort app;

  final MpvLibraryPlan plan;

  /// mpv's start-up options.
  final Map<String, String> options;

  /// How much mpv logs, in its own words.
  final String logLevel;
}

/// mpv runs.
@immutable
final class MpvStarted {
  const MpvStarted({
    required this.library,
    required this.handle,
    required this.clientName,
    required this.refusedOptions,
  });

  /// The one of the plan's candidates that was loaded.
  final String library;

  /// The address of the `mpv_handle`.
  final int handle;

  final String clientName;
  final Map<String, int> refusedOptions;
}

/// mpv has quit. What is left of it is freed once anything is sent to [mayFree],
/// and nobody may use its handle after that.
@immutable
final class MpvEnded {
  const MpvEnded(this.mayFree);

  final SendPort mayFree;
}

/// Runs an mpv from its start until it is freed, on an isolate that may wait.
///
/// It tells the app an [MpvStarted], then each [MpvEvent] and [MpvReply] in a
/// message of its own, and an [MpvEnded] at last. If mpv can't start, an
/// [MpvStartException] is all it tells.
///
/// [open] loads a library, and [giveBack] has the system get back what a film
/// and mpv itself used. A test has them do something else.
Future<void> runMpv(
  MpvLaunch launch, {
  LibMpv Function(String path) open = LibMpv.open,
  void Function() giveBack = giveMemoryBack,
}) async {
  final app = launch.app;
  final LibMpv mpv;
  final MpvStarted started;
  try {
    final (library, loaded) = _load(launch.plan, open);
    mpv = loaded;
    started = _start(mpv, library, launch);
  } on MpvStartException catch (failure) {
    app.send(failure);
    return;
  }
  app.send(started);

  final handle = Pointer<MpvHandle>.fromAddress(started.handle);
  _tellEvents(mpv, handle, app.send, giveBack);

  final word = ReceivePort();
  app.send(MpvEnded(word.sendPort));
  await word.first;
  mpv.terminateDestroy(handle);
  giveBack();
}

/// Asks mpv to quit. It refuses that too while 1,000 requests wait for their
/// answer: then this gives false.
bool askToQuit(LibMpv mpv, Pointer<MpvHandle> handle) => using(
  (arena) =>
      mpv.commandNodeAsync(handle, 0, encodeNode(const ['quit'], arena)) >=
      MpvError.success,
);

/// Ends an mpv that nobody listens to any more, and frees it. It waits for all of
/// that.
void quitAndFree(LibMpv mpv, Pointer<MpvHandle> handle) {
  var isAsked = false;
  do {
    isAsked = isAsked || askToQuit(mpv, handle);
  } while (mpv.waitEvent(handle, _longestWait).ref.eventId !=
      MpvEventId.shutdown);
  mpv.terminateDestroy(handle);
  giveMemoryBack();
}

/// Has the system get back the memory that is free.
///
/// glibc keeps what was freed for whoever asks next. After ten films that was
/// 140 MB on Ubuntu, and as much again when one mpv had played them all.
void giveMemoryBack() {
  final process = DynamicLibrary.process();
  // Of glibc's own. No other system has it.
  if (!process.providesSymbol('malloc_trim')) return;
  process.lookupFunction<Int Function(Size), int Function(int)>('malloc_trim')(
    0,
  );
}

/// An isolate that waits in here can't be ended, and a closing app waits for it.
/// So it comes back this often, in seconds.
const _longestWait = 0.5;

(String, LibMpv) _load(MpvLibraryPlan plan, LibMpv Function(String path) open) {
  String? lacking;
  for (final path in plan.candidates) {
    final LibMpv mpv;
    try {
      mpv = open(path);
    } on ArgumentError catch (error) {
      _log('$path did not load: ${error.message}');
      lacking ??= lackingLibrary('${error.message}', path);
      continue;
    }
    if (isMpvApiUsable(mpv.clientApiVersion())) return (path, mpv);
    throw MpvStartException(plan.tooOldText);
  }
  throw MpvStartException(
    lacking == null
        ? plan.missingText
        : 'The player needs the system library $lacking, and it is not '
              'installed.',
  );
}

MpvStarted _start(LibMpv mpv, String library, MpvLaunch launch) =>
    using((arena) {
      Pointer<Utf8> text(String value) => value.toNativeUtf8(allocator: arena);

      if (launch.plan.lcNumeric case final category?) {
        DynamicLibrary.process().lookupFunction<
          Pointer<Utf8> Function(Int32, Pointer<Utf8>),
          Pointer<Utf8> Function(int, Pointer<Utf8>)
        >('setlocale')(category, text('C'));
      }
      final handle = mpv.create();
      if (handle == nullptr) {
        throw const MpvStartException('The player could not start.');
      }

      final refused = <String, int>{};
      launch.options.forEach((name, value) {
        final code = mpv.setOptionString(handle, text(name), text(value));
        if (code < MpvError.success) refused[name] = code;
      });

      final code = mpv.initialize(handle);
      if (code < MpvError.success) {
        mpv.terminateDestroy(handle);
        throw MpvStartException(
          'The player could not start: ${mpvErrorName(code)}.',
        );
      }
      mpv.requestLogMessages(handle, text(launch.logLevel));
      return MpvStarted(
        library: library,
        handle: handle.address,
        clientName: decodeText(mpv.clientName(handle)),
        refusedOptions: refused,
      );
    });

/// Tells everything mpv says, until it has quit. Behind the end of each film,
/// once mpv has nothing more to say, it calls [giveBack].
void _tellEvents(
  LibMpv mpv,
  Pointer<MpvHandle> handle,
  void Function(Object message) tell,
  void Function() giveBack,
) => using((arena) {
  final names = [
    for (final property in EventBatch.properties)
      property.toNativeUtf8(allocator: arena),
  ];
  // The app's requests have numbers from 1 up, and what it observes has 0. So the
  // questions have theirs from -1 down.
  final batch = EventBatch(
    tell,
    (i) =>
        mpv.observeProperty(handle, -1 - i, names[i], MpvFormat.node) >=
        MpvError.success,
  );
  var isFilmOver = false;
  var wait = 0.0;
  while (true) {
    final event = mpv.waitEvent(handle, wait).ref;
    wait = 0;
    switch (event.eventId) {
      case MpvEventId.none:
        batch.end();
        if (isFilmOver) giveBack();
        isFilmOver = false;
        wait = _longestWait;
      case MpvEventId.shutdown:
        return;
      case MpvEventId.propertyChange when event.replyUserdata < 0:
        final answer = _decode(event);
        mpv.unobserveProperty(handle, event.replyUserdata);
        batch.answered(answer as MpvPropertyChange?);
      default:
        isFilmOver |= event.eventId == MpvEventId.endFile;
        batch.add(event.eventId, _decode(event));
    }
  }
});

/// What [decodeEvent] makes of an event. One that can't be read is dropped, but
/// if it is an answer, its request fails.
Object? _decode(MpvEventStruct event) {
  try {
    return decodeEvent(event);
  } catch (error) {
    // Not what the error says: that can hold a part of the event.
    _log('an event of kind ${event.eventId} is lost: ${error.runtimeType}');
    return switch (event.eventId) {
      MpvEventId.getPropertyReply ||
      MpvEventId.setPropertyReply ||
      MpvEventId.commandReply => MpvReply(
        id: event.replyUserdata,
        error: MpvError.generic,
      ),
      _ => null,
    };
  }
}

void _log(String line) {
  if (kDebugMode) debugPrint('mpv: $line');
}
