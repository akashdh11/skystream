import 'dart:async' show StreamController, StreamTransformer, Timer;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider;

/// What [read] gives once the data layer can be read, and nothing before.
///
/// A failure is told once, until there is an answer again ([_failingOnce]).
/// Invalidating the provider reads anew, and tells it anew.
Stream<T> onceReady<T>(Ref ref, Stream<T> Function() read) {
  final ready = ref.watch(dataReadyProvider);
  if (ready is AsyncData<void> && !ready.isLoading) {
    return _failingOnce(read());
  }
  final waiting = StreamController<T>();
  ref.onDispose(waiting.close);
  return waiting.stream;
}

/// [stream], in which of several failures in a row only the first is handed on.
///
/// A provider that watches this one's is built again at each of them. Until that
/// is done nobody listens here, so the stream rests, and the database reads again
/// when it goes on. While it can't be read that is the next failure, and so on
/// without end, hundreds of times a second.
Stream<T> _failingOnce<T>(Stream<T> stream) {
  var hasFailed = false;
  return stream.transform(
    StreamTransformer.fromHandlers(
      handleData: (value, told) {
        hasFailed = false;
        told.add(value);
      },
      handleError: (error, trace, told) {
        if (hasFailed) return;
        hasFailed = true;
        told.addError(error, trace);
      },
    ),
  );
}

/// [onceReady] for the list a tab of Library shows, whose provider is kept.
///
/// A list that had nothing is forgotten once nobody has looked at it for
/// [_away]: the person may save something before they come back, and an old
/// "nothing yet" would be the first they see. [KnownList.hasSome] doesn't know
/// until the store has answered again.
Stream<List<T>> onceReadyList<T>(Ref ref, Stream<List<T>> Function() read) {
  var hadNone = false;
  Timer? forgetting;
  ref
    ..onResume(() => forgetting?.cancel())
    ..onDispose(() => forgetting?.cancel())
    ..onCancel(() {
      forgetting?.cancel();
      if (hadNone) forgetting = Timer(_away, ref.invalidateSelf);
    });
  return onceReady(ref, read).map((rows) {
    hadNone = rows.isEmpty;
    return rows;
  });
}

/// How long nobody looks at a list before that means anything. A provider that
/// watches it lets go of it at each new answer, until the next frame makes that
/// provider again: were the list forgotten then, it would be read again without
/// end.
const Duration _away = Duration(seconds: 1);

/// What is known of a list by [onceReadyList].
extension KnownList<T> on AsyncValue<List<T>> {
  /// Whether it has something, or null while that isn't known.
  bool? get hasSome => switch (value) {
    null => null,
    [] when isLoading => null,
    final rows => rows.isNotEmpty,
  };
}
