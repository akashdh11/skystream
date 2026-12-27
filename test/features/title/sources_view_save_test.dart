// Plan 4E (Task 4E-9; 4E-R9): which links of the sources panel can be saved.
// Beside a panel that plays, each row says so on its button; a panel that is there
// to save lists only those, and counts the rest. No site is asked, and each link
// is looked at once. With debrid a torrent is among them (Task 4E-14; 4E-R15).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/common/downloads/download_shown.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadProblem;

import 'support/sources_view_support.dart';

const _kind = SourceDownload.off("This kind can't be saved");

/// A stream that can't be saved: a DASH one.
SourceLink _playlist(int id) =>
    scraperLink(id, url: 'https://cdn.test/k3y/$id.mpd');

void main() {
  group('in a panel that plays', () {
    test('a file and an HLS stream have the button, and what is neither says '
        'why it is off', () {
      final view =
          (Panel(canSave: true)
                ..links = [
                  addonLink(1),
                  addonLink(2, torrent: true),
                  addonLink(3, opens: true),
                  _playlist(4),
                  addonLink(5, empty: true),
                  scraperLink(6, url: 'https://cdn.test/k3y/6.m3u8'),
                ])
              .show();
      for (final id in [1, 6]) {
        expect(rowOf(view, id).download, SourceDownload.offered, reason: '$id');
      }
      for (var id = 2; id <= 5; id++) {
        expect(rowOf(view, id).download, _kind, reason: '$id');
      }
    });

    test('the row of the link that is saved shows how that goes, whatever its '
        'number is by now, and no other row is made again', () {
      final panel = Panel(canSave: true)..links = [addonLink(1), addonLink(2)];
      final first = panel.show();
      final other = rowOf(first, 2);
      final rows = panel.maker.debugRows;
      panel.saving = (link: addonLink(1), shows: SourceDownload.checking);
      expect(rowOf(panel.show(), 1).download, SourceDownload.checking);
      expect(panel.maker.debugRows, rows + 1);
      const begun = SourceDownload.begun(
        DownloadShown(DownloadLook.running, percent: 12),
      );
      panel
        ..links = [addonLink(1).numbered(7), addonLink(2)]
        ..saving = (link: addonLink(1), shows: begun);
      final view = panel.show();
      expect(rowOf(view, 7).download, begun);
      expect(rowOf(view, 2), same(other));
      panel.saving = null;
      expect(rowOf(panel.show(), 7).download, SourceDownload.offered);
    });

    test('a link that turned out not to do says why, and still plays', () {
      final panel = Panel(canSave: true)..links = [addonLink(1), addonLink(2)];
      panel.show();
      expect(panel.maker.hasAnotherToSave(addonLink(1)), isTrue);
      panel.maker.refuse(addonLink(1), DownloadProblem.linkExpired);
      final view = panel.show();
      expect(
        rowOf(view, 1).download,
        const SourceDownload.off('The link no longer works'),
      );
      expect(rowsOf(view), {
        'top': [1],
        'ready': [2],
      });
      expect(panel.maker.pick(1)!.links, isNotEmpty);
      expect(panel.maker.hasAnotherToSave(addonLink(2)), isFalse);
    });

    test('one that was tried and is out of reach is no other to save', () {
      final panel = Panel(canSave: true)..links = [addonLink(1), addonLink(2)];
      for (final (test, isOne) in [(testWorks, true), (testRefused, false)]) {
        panel
          ..tests = {2: test}
          ..show();
        expect(panel.maker.hasAnotherToSave(addonLink(1)), isOne);
      }
    });
  });

  group('with debrid', () {
    SourceLink file(int id) =>
        scraperLink(id, url: 'https://cdn.test/k3y/$id.torrent');

    test("a magnet has the button, also when debrid's settings are read after "
        'the list is there; a .torrent file has none', () {
      final panel = Panel(canSave: true)
        ..links = [addonLink(1), addonLink(2, torrent: true), file(3)];
      expect(rowOf(panel.show(), 2).download, _kind);
      final one = rowOf(panel.show(), 1);
      panel.maker.hasDebrid = true;
      final view = panel.show();
      expect(rowOf(view, 2).download, SourceDownload.offered);
      expect(rowOf(view, 3).download, _kind);
      expect(rowOf(view, 1), same(one));
      panel.maker.hasDebrid = false;
      expect(rowOf(panel.show(), 2).download, _kind);
    });

    test(
      'a panel that saves lists them, and one that is of no use is among the '
      'unavailable',
      () {
        final panel = Panel(onlySaves: true)
          ..links = [
            addonLink(1, height: 720),
            addonLink(2, height: 2160, torrent: true),
            file(3),
          ];
        expect(rowsOf(panel.show()), {
          'top': [1],
        });
        panel.maker.hasDebrid = true;
        final view = panel.show();
        expect(rowsOf(view), {
          'top': [2],
          'ready': [1],
        });
        expect(view.status.text, "2 sources, 1 can't be saved");
        expect(chipsOf(view), contains('Torrent'));
        expect(panel.maker.hasAnotherToSave(addonLink(1)), isTrue);
        panel.maker.refuse(
          addonLink(2, height: 2160, torrent: true),
          DownloadProblem.unsupported,
        );
        expect(rowsOf(panel.show())['unavailable'], [2]);
        expect(panel.maker.hasAnotherToSave(addonLink(1)), isFalse);
      },
    );
  });

  group('in a panel that saves', () {
    Panel saves(List<SourceLink> links) =>
        Panel(onlySaves: true)..links = links;

    test('only what can be saved is listed, the best of that on top, and the '
        'rest is counted', () {
      final panel = saves([
        addonLink(1, height: 720),
        addonLink(2, height: 2160, torrent: true),
        addonLink(3),
        _playlist(4),
      ]);
      final view = panel.show();
      expect(view.title, 'Download');
      expect(rowsOf(view), {
        'top': [3],
        'ready': [1],
      });
      expect(view.status.text, "2 sources, 2 can't be saved");
      expect(rowOf(view, 3).download, SourceDownload.hidden);
      // Nobody tests what isn't there.
      expect(panel.order, [3, 1]);
      expect(panel.maker.pick(2), isNull);
      expect(chipsOf(view), isNot(contains('Torrent')));
    });

    test('with none that can it waits for everyone, and says so then', () {
      final panel = saves([addonLink(1, torrent: true), _playlist(2)])
        ..gathering = true;
      expect(panel.show().isWaiting, isTrue);
      expect(panel.show().empty, isNull);
      panel.gathering = false;
      final view = panel.show();
      expect(view.isWaiting, isFalse);
      expect(view.status.text, '2 sources found');
      expect(
        view.empty,
        const SourcesEmpty(
          SourcesEmptyCause.noneToSave,
          'None of these sources can be saved.',
          [SourcesOffer.close],
        ),
      );
    });

    test('with no link at all it says what it says else', () {
      final view = (saves(const [])..finders = [finder(addonA.id, 'A')]).show();
      expect(view.empty!.cause, SourcesEmptyCause.nothingFound);
    });

    test('a link that is checked shows that as a test of it does', () {
      final panel = saves([addonLink(1), addonLink(2)])
        ..tests = {1: testWorks, 2: testWorks}
        ..saving = (link: addonLink(1), shows: SourceDownload.checking);
      expect(rowOf(panel.show(), 1).reach, SourceReach.checking);
      panel.saving = null;
      expect(rowOf(panel.show(), 1).reach, SourceReach.reachable);
    });

    test('one that turned out not to do goes to those that are unavailable, '
        'with the reason', () {
      final panel = saves([addonLink(1), addonLink(2)])..show();
      panel.maker.refuse(addonLink(1), DownloadProblem.unsupported);
      panel.open = true;
      final view = panel.show();
      expect(rowsOf(view), {
        'top': [2],
        'unavailable': [1],
      });
      expect(rowOf(view, 1).reason, "This kind can't be saved");
      expect(rowOf(view, 1).reach, SourceReach.unreachable);
    });

    test('says one and many', () {
      final one = saves([addonLink(1), addonLink(2, torrent: true)]).show();
      expect(one.status.text, "1 source, 1 can't be saved");
    });
  });

  test('each of 500 links is looked at once, whatever is sorted, narrowed or '
      'tested after', () {
    for (final onlySaves in [false, true]) {
      final panel = Panel(canSave: true, onlySaves: onlySaves)
        ..links = [
          for (var id = 1; id <= 500; id++)
            addonLink(id, height: id.isEven ? 1080 : 720, torrent: id % 5 < 3),
        ];
      final view = panel.show();
      expect(
        view.sections.expand((section) => section.rows),
        hasLength(onlySaves ? 200 : 500),
      );
      expect(panel.maker.debugProblems, 500);
      panel
        ..press(['1080p'])
        ..tests = {4: tested(LinkTestOutcome.works, height: 2160)}
        ..show()
        ..links = [...panel.links.reversed]
        ..show();
      expect(panel.maker.debugProblems, 500);
      panel
        ..links = [...panel.links, addonLink(501)]
        ..show();
      expect(panel.maker.debugProblems, 501);
    }
  });

  test('a step of a download ranks none of them again, and makes one row', () {
    final panel = Panel(canSave: true)
      ..links = [for (var id = 1; id <= 500; id++) addonLink(id)];
    LinkSave at(int percent) => (
      link: addonLink(9),
      shows: SourceDownload.begun(
        DownloadShown(DownloadLook.running, percent: percent),
      ),
    );
    panel
      ..saving = at(1)
      ..show();
    final rankings = panel.maker.debugRankings, rows = panel.maker.debugRows;
    panel
      ..saving = at(2)
      ..show();
    expect(panel.maker.debugRankings, rankings);
    expect(panel.maker.debugRows, rows + 1);
  });

  test(
    'the answers of five finders with 100 links each never hold a frame up',
    () {
      for (final onlySaves in [false, true]) {
        final all = [
          for (var id = 1; id <= 500; id++)
            addonLink(id, height: id.isEven ? 1080 : 720, torrent: id % 5 < 3),
        ];
        List<Duration> steps() {
          final panel = Panel(canSave: true, onlySaves: onlySaves);
          return [
            for (var count = 100; count <= 500; count += 100)
              threadTime(() {
                panel
                  ..links = all.sublist(0, count)
                  ..show();
              }),
          ];
        }

        // The first pass is of code that isn't compiled yet.
        steps();
        final taken = steps();
        expect(
          taken.every((step) => step < const Duration(milliseconds: 16)),
          isTrue,
          reason: 'the steps: $taken',
        );
      }
    },
  );
}
