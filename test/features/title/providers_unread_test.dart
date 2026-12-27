import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/features/title/application/providers_unread.dart';

/// A list that is read with [reads], and what is told of it in between.
final class _List {
  _List(this.reads) {
    container = ProviderContainer(
      overrides: [
        searchableProvidersProvider.overrideWith((ref) {
          count++;
          final views = StreamController<SearchableProviders>();
          ref.onDispose(() => unawaited(views.close()));
          reads(count, views);
          return views.stream;
        }),
      ],
    );
    container.listen(
      providersUnreadProvider,
      (_, isUnread) => told.add(isUnread),
      fireImmediately: true,
    );
  }

  /// What the read with this number brings.
  final void Function(int number, StreamController<SearchableProviders>) reads;

  late final ProviderContainer container;
  final told = <bool>[];
  int count = 0;
}

void main() {
  const some = SearchableProviders([]);
  // As a database throws. An Error is never read again by itself.
  const failure = FormatException('made up');

  test('one failure alone is told to nobody', () {
    fakeAsync((async) {
      final list = _List(
        (number, views) =>
            number == 1 ? views.addError(failure) : views.add(some),
      );
      async.elapse(const Duration(seconds: 5));
      expect(list.count, 2);
      expect(list.told, [false]);
      list.container.dispose();
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });

  test(
    'once told it stands through each new read, until the list is there',
    () {
      fakeAsync((async) {
        final list = _List(
          (number, views) =>
              number < 6 ? views.addError(failure) : views.add(some),
        );
        async.elapse(const Duration(milliseconds: 490));
        expect(list.told, [false]);
        async.elapse(const Duration(milliseconds: 20));
        expect(list.told, [false, true]);
        async.elapse(const Duration(seconds: 2));
        expect(list.count, greaterThan(3));
        expect(list.told, [false, true]);
        async.elapse(const Duration(seconds: 10));
        expect(list.count, 6);
        expect(list.told, [false, true, false]);
        list.container.dispose();
      });
    },
  );

  test('what is not read again by itself is told at once', () {
    fakeAsync((async) {
      final list = _List((_, views) => views.addError(StateError('made up')));
      async.elapse(const Duration(milliseconds: 10));
      expect(list.count, 1);
      expect(list.told, [false, true]);
      list.container.dispose();
    });
  });

  test('a list that was there and then fails is not unread', () {
    fakeAsync((async) {
      final list = _List(
        (_, views) => views
          ..add(some)
          ..addError(failure),
      );
      async.elapse(const Duration(seconds: 30));
      expect(list.told, [false]);
      list.container.dispose();
    });
  });

  test('one that goes while it waits leaves no timer behind', () {
    fakeAsync((async) {
      final list = _List((_, views) => views.addError(failure));
      async.elapse(const Duration(milliseconds: 100));
      list.container.dispose();
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });
}
