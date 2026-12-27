// Plan 5A, task 5A-10 (5A-R11): which downloads are ticked, without a screen.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show DownloadRow;
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_downloads.dart';

import 'support/downloads.dart';

void main() {
  late StreamController<List<DownloadRow>> store;
  late ProviderContainer container;

  Future<void> list(List<DownloadRow> rows) async {
    store.add(rows);
    await pumpEventQueue();
  }

  final film = rowOf('film', title: 'Film');
  final other = rowOf('other', title: 'Other');
  final show = [
    for (var i = 1; i <= 3; i++)
      rowOf('e$i', title: 'Show', episode: episodeOf(1, i)),
  ];

  setUp(() async {
    store = StreamController();
    container = ProviderContainer.test(
      overrides: [libraryDownloadsProvider.overrideWith((_) => store.stream)],
    );
    addTearDown(store.close);
    container
      ..listen(downloadsSelectionProvider, (_, _) {})
      // As the list on the screen does.
      ..listen(downloadsListProvider, (_, _) {});
    await list([film, other, ...show]);
  });

  DownloadsSelection selection() =>
      container.read(downloadsSelectionProvider.notifier);
  Set<String>? ticked() => container.read(downloadsSelectionProvider)?.ids;

  test('from the toolbar it begins empty and stays without a tick', () {
    expect(ticked(), isNull);
    selection().begin();
    expect(ticked(), isEmpty);
    selection()
      ..toggle(['film'])
      ..toggle(['film']);
    expect(ticked(), isEmpty);
    selection().end();
    expect(ticked(), isNull);
  });

  test('from a row it begins with that and ends with the last tick', () {
    selection().begin(['film']);
    expect(ticked(), {'film'});
    selection()
      ..toggle(['other'])
      ..toggle(['film']);
    expect(ticked(), {'other'});
    selection().toggle(['other']);
    expect(ticked(), isNull);
  });

  test('a show is ticked whole, also from half, and then not at all', () {
    selection()
      ..begin()
      ..toggle(['e2'])
      ..toggle(['e1', 'e2', 'e3']);
    expect(ticked(), {'e1', 'e2', 'e3'});
    selection().toggle(['e1', 'e2', 'e3']);
    expect(ticked(), isEmpty);
  });

  test('all takes the episodes of closed shows, and again none', () {
    selection()
      ..begin()
      ..toggle(['film'])
      ..toggleAll();
    expect(ticked(), {'film', 'other', 'e1', 'e2', 'e3'});
    selection().toggleAll();
    expect(ticked(), isEmpty);
    selection().tickAll();
    selection().tickAll();
    expect(ticked(), hasLength(5));
  });

  test('a download that goes takes its tick along, and the last one the '
      'picking', () async {
    selection().begin(['film', 'e1']);
    await list([other, ...show]);
    expect(ticked(), {'e1'});
    await list([other]);
    expect(ticked(), isNull);

    selection()
      ..begin()
      ..toggle(['other']);
    await list([film]);
    expect(ticked(), isEmpty, reason: 'it began from the toolbar');
    await list([]);
    expect(ticked(), isNull, reason: 'nothing is left to pick');
  });

  test('a new download has no tick', () async {
    selection()
      ..begin()
      ..toggleAll();
    await list([film, other, ...show, rowOf('new', title: 'New')]);
    expect(ticked(), hasLength(5));
  });
}
