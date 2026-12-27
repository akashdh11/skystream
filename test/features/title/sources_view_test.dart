// Plan 4A (Task 4A-6): what the sources panel shows, worked out as data. Over
// links, tests and answers made by hand, with no widget and no provider; the
// controller that makes these views has a test of its own.
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart' show LinkFacts;
import 'package:skystream/common/extensions/title_service.dart'
    show AniListNoSources;

import 'support/sources_view_support.dart';

void main() {
  group('the title', () {
    test('names the system when only one is on', () {
      expect(stremioPanel().show().title, 'Stremio Sources');
      expect(nuvioPanel().show().title, 'Nuvio Sources');
      expect(Panel().show().title, 'Sources');
      expect(
        Panel(gaps: const {stremio: LinkGap.noneOn, nuvio: LinkGap.noneOn})
            .show()
            .title,
        'Sources',
      );
    });

    test('a system that is on and could not be asked is on all the same', () {
      for (final gap in LinkGap.values) {
        expect(
          Panel(gaps: {nuvio: gap}).show().title,
          gap == LinkGap.noneOn ? 'Stremio Sources' : 'Sources',
        );
      }
    });
  });

  group('while it gathers', () {
    test('it counts who has answered, by the words for whom it asks', () {
      for (final (panel, words) in [
        (stremioPanel(), 'Asking add-ons…'),
        (nuvioPanel(), 'Searching scrapers…'),
        (Panel(), 'Searching for sources…'),
      ]) {
        panel
          ..gathering = true
          ..finders = [
            finder(addonA.id, 'Addon A', links: 2),
            failed(addonB.id, 'Addon B', ExtensionProblem.tooSlow),
            finder(scraperOne, 'One', state: LinkFinderState.waiting),
            finder(scraperTwo, 'Two', state: LinkFinderState.waiting),
          ];
        expect(
          panel.show().status,
          SourcesStatus(text: '$words 2/4', isGathering: true, share: 0.5),
        );
      }
    });

    test('and as long as nobody is named, it says it is searching: no numbers, '
        'a bar without an end, and never that nobody is on', () {
      final view = (Panel()..gathering = true).show();
      expect(
        view.status,
        const SourcesStatus(text: 'Searching for sources…', isGathering: true),
      );
      expect(view.status.share, isNull);
      expect(view.sections, isEmpty);
      expect(view.isWaiting, isTrue);
      expect(view.empty, isNull);
    });

    test('nor does its bar stand full while a system has yet to name whom it '
        'asks', () {
      final panel = Panel()
        ..gathering = true
        ..finders = [finder(addonA.id, 'Addon A', links: 2)];
      expect(
        panel.show().status,
        const SourcesStatus(
          text: 'Searching for sources… 1/1',
          isGathering: true,
        ),
      );
    });
  });

  group('what came of it', () {
    test('with Stremio alone: the links, and the add-ons that gave any', () {
      final panel = stremioPanel()
        ..links = [addonLink(1), addonLink(2), addonLink(3, by: addonB)]
        ..finders = [
          finder(addonA.id, 'Addon A', links: 2),
          finder(addonB.id, 'Addon B', links: 1),
          finder(cinema.id, 'Cinema'),
        ];
      expect(
        panel.show().status,
        const SourcesStatus(text: '3 sources from 2 add-ons'),
      );
      panel
        ..links = [addonLink(1)]
        ..finders = null;
      expect(panel.show().status.text, '1 source from 1 add-on');
    });

    test(
      'with Nuvio alone: the links while tests run, then how those went',
      () {
        final panel = nuvioPanel()
          ..links = [for (var id = 1; id <= 3; id++) scraperLink(id)]
          ..tests = {1: testWorks, 2: testRefused, 3: testRuns};
        expect(panel.show().status.text, '3 sources found');
        panel.tests = {
          1: testWorks,
          2: testRefused,
          3: tested(LinkTestOutcome.unseekable),
        };
        expect(panel.show().status.text, '2 working, 1 unavailable');
        panel.tests = {for (var id = 1; id <= 3; id++) id: testWorks};
        expect(panel.show().status.text, '3 working');
        panel.tests = {for (var id = 1; id <= 3; id++) id: testRefused};
        expect(panel.show().status.text, '0 working, 3 unavailable');
        // Nobody could be asked whether they work.
        panel.tests = const {};
        expect(panel.show().status.text, '3 sources found');
      },
    );

    test('with both: the links, and once the tests are over how many of them '
        'are unavailable', () {
      final panel = Panel()
        ..links = [addonLink(1), scraperLink(2), scraperLink(3)];
      expect(panel.show().status.text, '3 sources');
      panel.tests = {2: testRefused, 3: testRuns};
      expect(panel.show().status.text, '3 sources');
      panel.tests = {2: testRefused, 3: testWorks};
      expect(panel.show().status.text, '3 sources, 1 unavailable');
    });

    test('of all links, also those that a filter hides', () {
      final panel = Panel()
        ..links = [addonLink(1), addonLink(2, height: 720)]
        ..press(['1080p']);
      expect(rowsOf(panel.show()), {
        'top': [1],
      });
      expect(panel.show().status.text, '2 sources');
    });

    test('none found, and nobody asked', () {
      for (final panel in [stremioPanel(), nuvioPanel(), Panel()]) {
        panel.finders = [finder(addonA.id, 'Addon A')];
        expect(panel.show().status.text, '0 sources found');
      }
      expect(
        Panel(gaps: const {stremio: LinkGap.noneOn, nuvio: LinkGap.noneOn})
            .show()
            .status,
        const SourcesStatus(),
      );
    });

    test('every number is the right one in every language, those too where 0 '
        'or 21 take the words for one', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        for (final said in <String Function(int)>[
          l10n.sourcesFound,
          l10n.sourcesCount,
          (n) => l10n.sourcesCountUnavailable(n, 7),
          (n) => l10n.sourcesFromAddons(n, 7),
          (n) => l10n.sourcesFromAddons(7, n),
          l10n.sourcesWorking,
          (n) => l10n.sourcesWorkingUnavailable(n, 7),
        ]) {
          for (final n in [0, 1, 2, 5, 21]) {
            final text = said(n);
            final figures = RegExp(r'\d+')
                .allMatches(text)
                .map((match) => match[0]);
            if (figures.contains('$n')) continue;
            // In words, as Arabic's "no sources" and "two sources": then no
            // other number may be said with them.
            for (var other = 0; other <= 121; other++) {
              if (other == n) continue;
              expect(said(other), isNot(text), reason: '$locale: $other, $n');
            }
          }
        }
      }
    });
  });

  group('the links', () {
    test('the best one is the top pick, the rest are ready, and those that '
        'failed their test are put away', () {
      final view =
          (nuvioPanel()
                ..links = [
                  scraperLink(1, height: 720),
                  scraperLink(2, height: 2160),
                  scraperLink(3),
                  scraperLink(4, height: 480),
                  scraperLink(5, height: 1440),
                ]
                ..tests = {
                  1: testWorks,
                  2: testRefused,
                  3: testRuns,
                  4: tested(LinkTestOutcome.notVideo),
                })
              .show();
      expect(rowsOf(view), {
        'top': [5],
        'ready': [3, 1],
        'unavailable': [2, 4],
      });
      expect(
        [for (final at in view.sections) (at.heading, at.tone, at.open)],
        [
          ('Top pick', SourceSectionTone.topPick, null),
          ('Ready to play (2)', SourceSectionTone.plain, null),
          ('2 unavailable', SourceSectionTone.faded, false),
        ],
      );
      expect(view.isWaiting, isFalse);
      expect(view.empty, isNull);
    });

    test('a link is unavailable by how its test counts, never by what the '
        'server said: one that is only busy stays where it is', () {
      for (final outcome in LinkTestOutcome.values) {
        final test = tested(outcome, status: 503);
        final view =
            (nuvioPanel()
                  ..links = [scraperLink(1), scraperLink(2, height: 720)]
                  ..tests = {1: test, 2: testWorks})
                .show();
        final isDown = switch (test.reach) {
          SourceReach.unreachable || SourceReach.notVideo => true,
          _ => false,
        };
        expect(
          rowsOf(view),
          isDown
              ? {
                  'top': [2],
                  'unavailable': [1],
                }
              : {
                  'top': [1],
                  'ready': [2],
                },
          reason: outcome.name,
        );
        expect(rowOf(view, 1).reason, isDown ? isNotNull : isNull);
      }
    });

    test('with nothing else there, the unavailable ones are open from the '
        'start, until something else is or the person closes them', () {
      final panel = nuvioPanel()
        ..links = [scraperLink(1), scraperLink(2)]
        ..tests = {1: testRefused, 2: testRefused};
      bool? isOpen() => panel.show().sections.last.open;
      expect(rowsOf(panel.show()).keys, ['unavailable']);
      expect(isOpen(), isTrue);
      panel.open = false;
      expect(isOpen(), isFalse);

      panel
        ..open = null
        ..links = [...panel.links, scraperLink(3)];
      expect(rowsOf(panel.show()), {
        'top': [3],
        'unavailable': [1, 2],
      });
      expect(isOpen(), isFalse);
      panel.open = true;
      expect(isOpen(), isTrue);
    });

    test(
      'a height and a size that a test finds are shown, and move the link',
      () {
        final panel = nuvioPanel()
          ..links = [scraperLink(1), scraperLink(2, height: 720)];
        expect(rowsOf(panel.show()), {
          'top': [1],
          'ready': [2],
        });
        panel.tests = {
          2: tested(LinkTestOutcome.works, height: 2160, bytes: 9000000000),
        };
        expect(rowsOf(panel.show()), {
          'top': [2],
          'ready': [1],
        });
        expect(rowOf(panel.show(), 2).height, 2160);
        expect(rowOf(panel.show(), 2).bytes, 9000000000);
        expect(panel.order, [2, 1]);
      },
    );

    test('one that names another film than the title goes last', () {
      final panel = stremioPanel(title: stremioLoaded())
        ..links = [
          addonLink(1, release: 'Twilight', height: 2160),
          addonLink(2, release: 'Glass Harbor'),
          addonLink(3, by: addonB, height: 480),
        ];
      expect(rowsOf(panel.show()), {
        'top': [2],
        'ready': [3, 1],
      });
    });

    test('a row says its system only when both are on', () {
      final links = [addonLink(1), scraperLink(2)];
      final both = (Panel()..links = links).show();
      expect(rowOf(both, 1).system, 'Stremio');
      expect(rowOf(both, 2).system, 'Nuvio');
      // One of them turns out to have nobody that is on.
      final panel = Panel()
        ..gathering = true
        ..links = [addonLink(1)];
      expect(rowOf(panel.show(), 1).system, 'Stremio');
      panel.gaps = const {nuvio: LinkGap.noneOn};
      expect(rowOf(panel.show(), 1).system, isNull);
      final one = (stremioPanel()..links = links).show();
      expect(rowOf(one, 1).system, isNull);
      expect(rowOf(one, 2).system, isNull);
    });

    test('a row says how its test stands, and why it failed; what nobody '
        'tests is never being checked', () {
      final panel = nuvioPanel()
        ..links = [for (var id = 1; id <= 9; id++) scraperLink(id)]
        ..tests = {
          1: testRuns,
          2: testWorks,
          3: tested(LinkTestOutcome.refused, status: 403),
          4: tested(LinkTestOutcome.refused, status: 404),
          5: tested(LinkTestOutcome.refused, status: 502),
          6: tested(LinkTestOutcome.refused, status: 410),
          7: tested(LinkTestOutcome.unreachable),
          8: tested(LinkTestOutcome.timedOut),
          9: tested(LinkTestOutcome.notVideo),
        };
      final view = panel.show();
      expect(
        {for (var id = 1; id <= 9; id++) id: rowOf(view, id).reason},
        {
          1: null,
          2: null,
          3: 'Blocked (403)',
          4: 'Not found (404)',
          5: 'HTTP 502',
          6: 'HTTP 410',
          7: 'Unreachable',
          8: 'Timed out',
          9: 'Not a video',
        },
      );
      expect(rowOf(view, 1).reach, SourceReach.checking);
      expect(rowOf(view, 2).reach, SourceReach.reachable);
      expect(rowOf(view, 9).reach, SourceReach.notVideo);

      final others =
          (Panel()
                ..links = [
                  addonLink(1),
                  addonLink(2, torrent: true),
                  scraperLink(3, url: 'magnet:?xt=urn:btih:${'b' * 40}'),
                ])
              .show();
      for (var id = 1; id <= 3; id++) {
        expect(rowOf(others, id).reach, SourceReach.notChecked);
      }
    });

    test('no row offers to save its link where nothing saves', () {
      final view = (stremioPanel()..links = [addonLink(1)]).show();
      expect(rowOf(view, 1).download, SourceDownload.hidden);
    });
  });

  group('the order to test in', () {
    test('is the one that is shown, with every link in it', () {
      final panel = nuvioPanel()
        ..links = [
          scraperLink(1, height: 480),
          scraperLink(2, height: 720),
          scraperLink(3, height: 1080),
          scraperLink(4, height: 2160),
        ];
      panel.show();
      expect(panel.order, [4, 3, 2, 1]);
      panel
        ..press(['1080p'])
        ..show();
      expect(panel.order, [4, 3, 2, 1]);
    });

    test('those that a filter hides come last', () {
      final panel = nuvioPanel()
        ..links = [
          scraperLink(1, height: 2160),
          scraperLink(2, by: scraperTwo, height: 1080),
          scraperLink(3, by: scraperTwo, height: 480),
          scraperLink(4, height: 720),
        ]
        ..press([scraperTwo.key])
        ..show();
      expect(panel.order, [2, 3, 1, 4]);
      // "Tested" hides them until they are tested, so it says nothing of whom
      // to test first.
      panel
        ..press(['tested'])
        ..show();
      expect(rowsOf(panel.show()), isEmpty);
      expect(panel.order, [2, 3, 1, 4]);
    });
  });

  group('the link that is held keeps its group', () {
    /// 1 is the top pick and 2 and 3 are ready, all of them tested.
    Panel threeLinks() => nuvioPanel()
      ..links = [
        scraperLink(1, height: 1440),
        scraperLink(2),
        scraperLink(3, height: 720),
      ]
      ..tests = {1: testWorks, 2: testWorks, 3: testWorks}
      ..show();

    test('the top pick, when a better one comes: that one leads the rest', () {
      final panel = threeLinks()..held = 1;
      panel.links = [...panel.links, scraperLink(4, height: 2160)];
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [4, 2, 3],
      });
      expect(panel.maker.keepsBack, isTrue);

      panel.held = null;
      expect(rowsOf(panel.show()), {
        'top': [4],
        'ready': [1, 2, 3],
      });
      expect(panel.maker.keepsBack, isFalse);
    });

    test('and when its test fails', () {
      final panel = threeLinks()
        ..held = 1
        ..tests = {1: testRefused, 2: testWorks, 3: testWorks};
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [2, 3],
      });
      expect(rowOf(panel.show(), 1).reason, 'Blocked (403)');
      panel.held = null;
      expect(rowsOf(panel.show()), {
        'top': [2],
        'ready': [3],
        'unavailable': [1],
      });
    });

    test(
      'a ready one, when it becomes the best: the next best is the pick',
      () {
        final panel = threeLinks()..held = 3;
        panel.tests = {
          1: testWorks,
          2: testWorks,
          3: tested(LinkTestOutcome.works, height: 2160),
        };
        expect(rowsOf(panel.show()), {
          'top': [1],
          'ready': [3, 2],
        });
        panel.held = null;
        expect(rowsOf(panel.show()), {
          'top': [3],
          'ready': [1, 2],
        });
      },
    );

    test('and when its test fails', () {
      final panel = threeLinks()
        ..held = 2
        ..tests = {1: testWorks, 2: testRefused, 3: testWorks};
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [2, 3],
      });
      expect(panel.maker.keepsBack, isTrue);
      panel.held = null;
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [3],
        'unavailable': [2],
      });
    });

    test('an unavailable one, when it turns out to work', () {
      final panel = threeLinks()
        ..tests = {1: testWorks, 2: testRefused, 3: testRefused}
        ..open = true
        ..show()
        ..held = 2
        ..tests = {1: testWorks, 2: testWorks, 3: testRefused};
      expect(rowsOf(panel.show()), {
        'top': [1],
        'unavailable': [2, 3],
      });
      panel.held = null;
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [2],
        'unavailable': [3],
      });
    });

    test('its section stays open while it is in there', () {
      final panel = nuvioPanel()
        ..links = [scraperLink(1)]
        ..tests = {1: testRefused}
        ..show()
        ..held = 1;
      panel.links = [...panel.links, scraperLink(2)];
      expect(rowsOf(panel.show()), {
        'top': [2],
        'unavailable': [1],
      });
      expect(panel.show().sections.last.open, isTrue);
      expect(panel.maker.keepsBack, isTrue);
      panel.held = null;
      expect(panel.show().sections.last.open, isFalse);
    });

    test('one that is where it belongs is kept from nothing', () {
      final panel = threeLinks();
      for (var id = 1; id <= 3; id++) {
        panel
          ..held = id
          ..show();
        expect(panel.maker.keepsBack, isFalse);
      }
    });

    test('one that the last view did not show has no group to keep', () {
      final panel = threeLinks()..held = 4;
      panel.links = [...panel.links, scraperLink(4, height: 2160)];
      expect(rowsOf(panel.show()), {
        'top': [4],
        'ready': [1, 2, 3],
      });
    });

    test('a test that finds it too low for the filter leaves it there, and a '
        'chip that the person presses hides it', () {
      final panel = threeLinks()
        ..press(['1080p'])
        ..show()
        ..held = 2
        ..tests = {1: testWorks, 2: tested(LinkTestOutcome.works, height: 720)};
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [2],
      });
      expect(panel.maker.keepsBack, isTrue);
      panel.press(['tested']);
      expect(rowsOf(panel.show()), {
        'top': [1],
      });
    });

    test('a chip that goes with the last link of another kind is no press', () {
      final panel = stremioPanel()
        ..links = [addonLink(1), addonLink(2, torrent: true)]
        ..press(['torrent'])
        ..show()
        ..held = 2
        ..links = [
          addonLink(2, torrent: true),
          addonLink(3, torrent: true, height: 2160),
        ];
      for (var views = 0; views < 2; views++) {
        expect(rowsOf(panel.show()), {
          'top': [2],
          'ready': [3],
        });
      }
    });
  });

  group('the chips', () {
    test('are there from the first frame on, and not over an empty list', () {
      expect(chipsOf((stremioPanel()..gathering = true).show()), ['1080p+']);
      expect(chipsOf((nuvioPanel()..gathering = true).show()), [
        '1080p+',
        'Tested',
      ]);
      expect(chipsOf((Panel()..gathering = true).show()), ['1080p+']);
      expect(chipsOf(stremioPanel().show()), isEmpty);
    });

    test('the kinds of link there are, from two on, and all of them', () {
      final panel = Panel()..links = [addonLink(1), scraperLink(2)];
      expect(chipsOf(panel.show()), ['1080p+']);
      panel.links = [...panel.links, addonLink(3, torrent: true)];
      expect(chipsOf(panel.show()), ['1080p+', '[All]', 'Direct', 'Torrent']);
      panel.links = [addonLink(1, opens: true), addonLink(3, torrent: true)];
      expect(chipsOf(panel.show()), [
        '1080p+',
        '[All]',
        'Torrent',
        'Opens app',
      ]);
      // One that says nothing of what it plays is of no kind.
      panel.links = [addonLink(1, torrent: true), addonLink(2, empty: true)];
      expect(chipsOf(panel.show()), ['1080p+']);
    });

    test('each scraper that gave links, from two on, by its name, in capitals '
        'or not', () {
      final panel = nuvioPanel()
        ..links = [scraperLink(1, name: 'Zeta'), scraperLink(2, name: 'Zeta')]
        ..finders = [
          finder(scraperOne, 'Zeta', links: 2),
          finder(scraperTwo, 'alpha'),
        ];
      expect(chipsOf(panel.show()), ['1080p+', 'Tested']);
      panel.links = [
        ...panel.links,
        scraperLink(3, by: scraperTwo, name: 'alpha'),
      ];
      expect(chipsOf(panel.show()), ['1080p+', 'Tested', 'alpha', 'Zeta']);
      expect(panel.show().filters.last.name, scraperOne.key);
    });

    test('two scrapers can share a name, and one can have none', () {
      final panel = nuvioPanel()
        ..links = [
          scraperLink(1, name: 'Films'),
          scraperLink(2, by: scraperTwo, name: 'Films'),
        ];
      expect(chipsOf(panel.show()), ['1080p+', 'Tested', 'Films', 'Films']);
      expect(
        panel.show().filters.map((chip) => chip.name).toSet(),
        hasLength(4),
      );

      panel.links = [
        scraperLink(1, name: ''),
        scraperLink(2, by: scraperTwo, name: 'Films'),
      ];
      expect(chipsOf(panel.show()), ['1080p+', 'Tested', 'Films', 's1']);
    });

    test('1080p+ leaves what is known to be that high', () {
      final panel = stremioPanel()
        ..links = [
          addonLink(1, height: 2160),
          addonLink(2, height: 1080),
          addonLink(3, height: 720),
          addonLink(4, height: null),
        ]
        ..press(['1080p']);
      expect(chipsOf(panel.show()), ['[1080p+]']);
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [2],
      });
      panel.press(['1080p']);
      expect(chipsOf(panel.show()), ['1080p+']);
      expect(rowsOf(panel.show())['ready'], [2, 3, 4]);
    });

    test(
      'Tested leaves what a test found to work, and waits for the tests',
      () {
        final panel = nuvioPanel()
          ..links = [for (var id = 1; id <= 3; id++) scraperLink(id)]
          ..tests = {1: testRuns, 2: testRuns, 3: testRuns}
          ..press(['tested']);
        expect(rowsOf(panel.show()), isEmpty);
        expect(panel.show().isWaiting, isTrue);
        expect(panel.show().empty, isNull);
        panel.tests = {
          1: testRefused,
          2: tested(LinkTestOutcome.unseekable),
          3: tested(LinkTestOutcome.untested),
        };
        expect(rowsOf(panel.show()), {
          'top': [2],
        });
        expect(panel.show().isWaiting, isFalse);
      },
    );

    test('and that only for links that the other chips let through, whatever '
        'height their test may find', () {
      final panel = nuvioPanel()
        ..links = [
          scraperLink(1),
          scraperLink(2),
          scraperLink(3, by: scraperTwo),
        ]
        ..press(['tested', scraperOne.key])
        ..tests = {1: testRefused, 2: testRefused, 3: testRuns};
      expect(panel.show().isWaiting, isFalse);
      expect(panel.show().empty?.cause, SourcesEmptyCause.filtered);

      final unknown = nuvioPanel()
        ..links = [scraperLink(1, height: null)]
        ..tests = {1: testRuns}
        ..press(['tested', '1080p']);
      expect(rowsOf(unknown.show()), isEmpty);
      expect(unknown.show().isWaiting, isTrue);
      unknown.tests = {1: tested(LinkTestOutcome.works, height: 2160)};
      expect(rowsOf(unknown.show()), {
        'top': [1],
      });
    });

    test('one kind at a time; All, or the same one again, takes it off', () {
      final panel = stremioPanel()
        ..links = [addonLink(1), addonLink(2, torrent: true)]
        ..press(['torrent']);
      expect(chipsOf(panel.show()), ['1080p+', 'All', 'Direct', '[Torrent]']);
      expect(rowsOf(panel.show()), {
        'top': [2],
      });
      panel.press(['direct']);
      expect(chipsOf(panel.show()), ['1080p+', 'All', '[Direct]', 'Torrent']);
      expect(rowsOf(panel.show()), {
        'top': [1],
      });
      panel.press(['all']);
      expect(chipsOf(panel.show()), ['1080p+', '[All]', 'Direct', 'Torrent']);
      panel.press(['all']);
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [2],
      });
      panel.press(['direct', 'direct']);
      expect(chipsOf(panel.show()), ['1080p+', '[All]', 'Direct', 'Torrent']);
    });

    test('several scrapers at once, and every other chip with them', () {
      final panel = nuvioPanel()
        ..links = [
          scraperLink(1),
          scraperLink(2, by: scraperTwo, height: 720),
          scraperLink(3, by: nuvioScraper('s3'), name: 'Three', height: 480),
        ]
        ..press([scraperTwo.key]);
      expect(rowsOf(panel.show()), {
        'top': [2],
      });
      panel.press([scraperOne.key]);
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [2],
      });
      panel.press(['1080p']);
      expect(rowsOf(panel.show()), {
        'top': [1],
      });
    });

    test('one whose links have all gone filters nothing any more', () {
      final panel = stremioPanel()
        ..links = [addonLink(1), addonLink(2, torrent: true)]
        ..press(['torrent'])
        ..links = [addonLink(1), addonLink(3)];
      expect(chipsOf(panel.show()), ['1080p+']);
      expect(rowsOf(panel.show()), {
        'top': [1],
        'ready': [3],
      });

      final scrapers = nuvioPanel()
        ..links = [scraperLink(1), scraperLink(2, by: scraperTwo)]
        ..press([scraperTwo.key])
        ..links = [scraperLink(1)];
      expect(rowsOf(scrapers.show()), {
        'top': [1],
      });
    });

    test('and is off when a Retry brings such links again', () {
      final panel = stremioPanel()
        ..links = [addonLink(1), addonLink(2, torrent: true)]
        ..press(['1080p', 'torrent'])
        ..links = [addonLink(1)];
      expect(chipsOf(panel.show()), ['[1080p+]']);
      panel
        ..gathering = true
        ..links = [addonLink(1), addonLink(2, torrent: true)];
      for (var views = 0; views < 2; views++) {
        expect(chipsOf(panel.show()), [
          '[1080p+]',
          '[All]',
          'Direct',
          'Torrent',
        ]);
        expect(rowsOf(panel.show()), {
          'top': [1],
          'ready': [2],
        });
        panel.gathering = false;
      }
    });

    test('a round that brings nothing forgets none', () {
      final panel = stremioPanel()
        ..links = [addonLink(1, height: 480), addonLink(2)]
        ..press(['1080p'])
        ..links = const []
        ..gathering = true
        ..show()
        ..gathering = false;
      expect(chipsOf(panel.show()), isEmpty);
      panel
        ..gathering = true
        ..links = [addonLink(1, height: 480), addonLink(2)];
      for (var views = 0; views < 2; views++) {
        expect(chipsOf(panel.show()), ['[1080p+]']);
        expect(rowsOf(panel.show()), {
          'top': [2],
        });
        panel.gathering = false;
      }
    });

    test('a refresh keeps them: while nobody has answered, and for the first '
        'link, which is of another kind', () {
      final panel = Panel()
        ..links = [
          addonLink(1),
          addonLink(2, torrent: true),
          scraperLink(3),
          scraperLink(4, by: scraperTwo),
        ]
        ..press(['torrent', scraperTwo.key])
        ..links = const []
        ..finders = const []
        ..gathering = true;
      expect(chipsOf(panel.show()), [
        '1080p+',
        'All',
        '[Torrent]',
        '[Scraper Two]',
      ]);
      panel.links = [addonLink(5), scraperLink(6)];
      expect(rowsOf(panel.show()), isEmpty);
      expect(panel.show().isWaiting, isTrue);
      expect(panel.show().empty, isNull);
      // Nobody has any this time.
      panel.gathering = false;
      expect(chipsOf(panel.show()), ['1080p+']);
      expect(rowsOf(panel.show()), {
        'top': [5],
        'ready': [6],
      });
    });
  });

  group('Details', () {
    test('have a line for each finder: what became of it, and whether it can '
        'be asked again', () {
      final three = ExtensionIds.nuvio('https://repo.test/manifest.json', 's3');
      final panel = Panel()
        ..ids = const ['tt900000001', 'tmdb:1']
        ..links = [addonLink(1)]
        ..finders = [
          finder(addonA.id, 'Addon A', links: 9),
          finder(addonB.id, 'Addon B'),
          finder(cinema.id, 'Cinema', problem: ExtensionProblem.notHandled),
          failed(
            scraperOne,
            'One',
            const ExtensionProblem.siteError(503, 'x.test'),
          ),
          finder(scraperTwo, 'Two', state: LinkFinderState.waiting),
          failed(three, 'Three', ExtensionProblem.passwordLost),
        ];
      final details = panel.show().details;
      expect(
        [for (final at in details.finders) (at.name, at.text, at.canRetry)],
        [
          ('Addon A', '9 sources', false),
          ('Addon B', 'No sources for this title', false),
          ('Cinema', "It doesn't handle this kind of title", false),
          ('One', 'x.test answered with error 503', true),
          ('Two', 'Waiting…', false),
          // Until somebody enters it again, asking again fails too.
          ('Three', 'Its password is missing', false),
        ],
      );
      expect(details.ids, ['tt900000001', 'tmdb:1']);
      expect(
        [for (final at in details.finders) at.system],
        [stremio, stremio, stremio, nuvio, nuvio, nuvio],
      );
    });

    test('a system that stopped before it named anyone has a line of its own, '
        'with its Retry', () {
      final panel = Panel(gaps: const {nuvio: LinkGap.stopped})
        ..links = [addonLink(1)];
      final line = panel.show().details.finders.last;
      expect(line.name, 'Nuvio');
      expect(line.text, 'It stopped before answering');
      expect(line.canRetry, isTrue);
      expect(panel.maker.finderOf(line), isNull);
      // Copy names it once as well.
      expect(
        panel.show().details.report,
        endsWith(
          '- Addon A (Stremio): 1 source\n'
          '- Nuvio (Nuvio): It stopped before answering',
        ),
      );
    });

    test('so has one that is on and asked nobody, which says why: it has no '
        'Retry, and counts among nobody', () {
      const noId =
          'This title has no TMDB or IMDb ID, so no sources can be found';
      for (final (title, gap, text) in [
        (stremioLoaded(), LinkGap.noId, 'This title needs a TMDB key'),
        (stremioLoaded(id: 'kitsu:1'), LinkGap.noId, noId),
        (
          tmdbLoaded(),
          LinkGap.notHandled,
          "It doesn't handle this kind of title",
        ),
      ]) {
        final panel = Panel(title: title, gaps: {nuvio: gap})
          ..links = [addonLink(1)];
        final details = panel.show().details;
        final line = details.finders.last;
        expect(
          (line.name, line.text, line.canRetry, line.wasAsked),
          ('Nuvio', text, false, false),
        );
        expect(panel.maker.finderOf(line), isNull);
        expect(
          details.report,
          endsWith(
            '1 source, 1 of 1 answered\n'
            '- Addon A (Stremio): 1 source\n'
            '- Nuvio: ${gap.name}',
          ),
        );
      }
    });

    test('an id with more to it is named by its kind alone, and one of an '
        'add-on\'s own not at all', () {
      final panel = Panel()
        ..ids = const [
          'tt900000001:1:2',
          'TMDB:603',
          'kitsu:1376:4',
          'cnc:aHR0cHM6Ly91OmszeUBiLnRlc3Q',
          'user:k3y@nas.test/1',
          'k3y:tt900000001',
          'a1b2c3d4e5f6:tt900000001',
          'https://user:k3y@b.test/1',
          'https%3A%2F%2Fuser%3Ak3y%40b.test%2F1',
          'aHR0cHM6Ly91OmszeUBiLnRlc3Q',
          'b.test/k3y:1',
          'tt1:k3y',
          'kitsu:1376:k3y',
        ];
      expect(panel.show().details.ids, [
        'tt900000001:1:2',
        'TMDB:603',
        'kitsu:1376:4',
        '…',
        'https:…',
        'tt1:…',
        'kitsu:…',
      ]);
    });

    test('a line is known by a key that tells nothing of an address, and '
        'leads back to its finder', () {
      final panel = Panel()
        ..finders = [
          finder(addonA.id, 'Same'),
          finder(addonB.id, 'Same'),
          finder(scraperOne, ''),
        ];
      final lines = panel.show().details.finders;
      expect({for (final line in lines) line.id}, hasLength(3));
      for (final line in lines) {
        expect(line.id, isNot(anyOf(contains('.test'), contains('k3y'))));
      }
      expect(
        [for (final line in lines) panel.maker.finderOf(line)],
        [addonA.id, addonB.id, scraperOne],
      );
      expect(lines.last.name, 's1');
    });

    test('Copy gives them as text, in English', () {
      final hindi = lookupAppLocalizations(const Locale('hi'));
      final panel =
          Panel(
              title: stremioLoaded(type: 'series'),
              episode: Episode(name: 'x', url: 'x', season: 1, episode: 2),
              l10n: hindi,
            )
            ..ids = const ['tt0816692:1:2']
            ..links = [addonLink(1), addonLink(2)]
            ..finders = [
              finder(addonA.id, 'Addon A', links: 2),
              failed(addonB.id, 'Addon B', ExtensionProblem.tooSlow),
              finder(scraperOne, 'One'),
              finder(scraperTwo, 'Two', state: LinkFinderState.waiting),
            ];
      expect(panel.show().details.report, '''
SkyStream sources
Glass Harbor (2014) S1 E2
Asked by: tt0816692:1:2
2 sources, 3 of 4 answered
- Addon A (Stremio): 2 sources
- Addon B (Stremio): It took too long to answer
- One (Nuvio): No sources for this title
- Two (Nuvio): Waiting…''');

      final nobody = Panel(
        gaps: const {stremio: LinkGap.noneOn, nuvio: LinkGap.noId},
      ).show().details;
      expect(nobody.report, '''
SkyStream sources
Stand-in Film 1
Asked by: nothing
0 sources, 0 of 0 answered
- Stremio: noneOn
- Nuvio: noId''');
    });

    test(
      'and nothing of whose they are, as in any report that leaves the app',
      () {
        const hash = '0123456789abcdef0123456789abcdef01234567';
        final report =
            (Panel()
                  ..finders = [
                    finder(addonA.id, 'Films of made.up@mail.example'),
                    finder(addonB.id, 'urn:btih:$hash'),
                    finder(scraperOne, 'user_code=MADE-UPCO'),
                  ])
                .show()
                .details
                .report;
        expect(report, contains('Films of <redacted> (Stremio)'));
        expect(report, contains('urn:btih:… (Stremio)'));
        expect(report, contains('user_code=… (Nuvio)'));
      },
    );

    test('and nobody finds an address, a header or a key in that', () {
      final report =
          (Panel()
                ..ids = const ['tt900000001']
                ..links = [
                  addonLink(1, by: addonB),
                  addonLink(2, torrent: true),
                  addonLink(3, opens: true),
                  scraperLink(4),
                ]
                ..finders = [
                  finder(addonB.id, 'At https://b.test/k3y/manifest.json'),
                  finder(addonA.id, 'api_key=k3yk3yk3y'),
                  failed(
                    scraperOne,
                    'One',
                    const ExtensionProblem.blocked('x.test'),
                  ),
                ])
              .show()
              .details
              .report;
      expect(report, contains('x.test'));
      expect(report, contains('At https://b.test/'));
      expect(
        report,
        isNot(
          anyOf(
            contains('k3y'),
            contains('cdn.test'),
            contains('app.test'),
            contains('a' * 20),
            contains('Cookie'),
            contains('session'),
            contains('manifest.json'),
          ),
        ),
      );
    });
  });

  group('with nothing to show it gives one cause, its words, and what to do', () {
    const nobodyOn = {stremio: LinkGap.noneOn, nuvio: LinkGap.noneOn};

    test('nobody is on', () {
      expect(
        Panel(gaps: nobodyOn).show().empty,
        const SourcesEmpty(
          SourcesEmptyCause.noneOn,
          'No add-on or scraper that finds sources is switched on. Add one in '
          'Extensions.',
          [SourcesOffer.extensions, SourcesOffer.retry],
        ),
      );
    });

    test('all are switched off', () {
      expect(
        (Panel(gaps: nobodyOn)..areAllOff = true).show().empty,
        const SourcesEmpty(
          SourcesEmptyCause.noneOn,
          'Your providers are switched off',
          [SourcesOffer.extensions, SourcesOffer.retry],
          'Switch one on under Extensions.',
        ),
      );
    });

    test('no id to ask by; an anime that is not linked to TMDB says so', () {
      const noId =
          'This title has no TMDB or IMDb ID, so no sources can be found';
      const scrapers = {stremio: LinkGap.noneOn, nuvio: LinkGap.noId};
      const addons = {stremio: LinkGap.noId, nuvio: LinkGap.noneOn};
      for (final (id, gaps, text) in [
        ('kitsu:1', scrapers, noId),
        // It has one, which scrapers look up with a key, and they alone.
        ('tt0816692', scrapers, 'This title needs a TMDB key'),
        ('tt0816692', addons, noId),
      ]) {
        expect(
          Panel(
            title: stremioLoaded(id: id),
            gaps: gaps,
          ).show().empty,
          SourcesEmpty(SourcesEmptyCause.noId, text),
        );
      }
      for (final (why, text) in [
        (
          AniListNoSources.notLinked,
          "This anime isn't linked to TMDB, so no sources can be found",
        ),
        (AniListNoSources.needsTmdbKey, 'This title needs a TMDB key'),
        (AniListNoSources.tmdbKeyRefused, 'TMDB refused the key'),
        (
          AniListNoSources.tmdbUnreachable,
          "Couldn't reach TMDB, so no sources can be found",
        ),
      ]) {
        expect(
          Panel(
            title: aniListLoaded(why: why),
            gaps: addons,
          ).show().empty,
          SourcesEmpty(SourcesEmptyCause.noId, text),
        );
      }
    });

    test('none has links for such titles', () {
      const lines = [SourcesOffer.extensions, SourcesOffer.why];
      LinkFinder other(ExtensionId id) =>
          finder(id, 'Other', problem: ExtensionProblem.notHandled);
      for (final (panel, text, offers) in [
        (
          stremioPanel()..finders = [other(addonA.id), other(addonB.id)],
          'None of your add-ons have sources for this kind of title.',
          lines,
        ),
        (
          Panel(
            gaps: const {stremio: LinkGap.noneOn, nuvio: LinkGap.notHandled},
          ),
          'None of your scrapers have sources for this kind of title.',
          // Nobody was asked, so Details have nothing to say.
          const [SourcesOffer.extensions],
        ),
        // Another title, named by hand, can be asked for.
        (
          Panel(gaps: const {nuvio: LinkGap.notHandled}, byHand: true),
          'None of your add-ons or scrapers have sources for this kind of title.',
          const [SourcesOffer.byHand, SourcesOffer.extensions],
        ),
        (
          Panel(gaps: const {nuvio: LinkGap.notHandled}, byHand: true)
            ..finders = [other(addonA.id)],
          'None of your add-ons or scrapers have sources for this kind of title.',
          const [SourcesOffer.byHand, SourcesOffer.why],
        ),
        (
          Panel(gaps: const {nuvio: LinkGap.notHandled})
            ..finders = [other(addonA.id)],
          'None of your add-ons or scrapers have sources for this kind of title.',
          lines,
        ),
        // Whom the title gave no id to ask by has no part in it.
        (
          Panel(gaps: const {nuvio: LinkGap.noId})
            ..finders = [other(addonA.id)],
          'None of your add-ons have sources for this kind of title.',
          lines,
        ),
      ]) {
        expect(
          panel.show().empty,
          SourcesEmpty(SourcesEmptyCause.notHandled, text, offers),
        );
      }
    });

    const again = [SourcesOffer.retry, SourcesOffer.why];

    test('every one failed: their one reason, or the plain sentence', () {
      for (final (panel, text) in [
        (
          stremioPanel()
            ..finders = [
              failed(addonA.id, 'A', ExtensionProblem.noNetwork),
              failed(addonB.id, 'B', ExtensionProblem.noNetwork),
            ],
          "Couldn't connect",
        ),
        (
          stremioPanel()
            ..finders = [
              failed(addonA.id, 'A', ExtensionProblem.noNetwork),
              failed(addonB.id, 'B', ExtensionProblem.tooSlow),
            ],
          'Every add-on failed. Check your connection or update your add-ons.',
        ),
        (
          nuvioPanel()
            ..finders = [
              // Of the same kind, about two sites.
              failed(scraperOne, '1', const ExtensionProblem.blocked('x.test')),
              failed(scraperTwo, '2', const ExtensionProblem.blocked('y.test')),
            ],
          'Every scraper failed. Check your connection or update your '
              'scrapers.',
        ),
        // "Something went wrong" says less than the sentence.
        (
          Panel()
            ..finders = [
              failed(addonA.id, 'A', ExtensionProblem.other),
              failed(scraperOne, '1', ExtensionProblem.other),
            ],
          'Every add-on and scraper failed. Check your connection or update '
              'your extensions.',
        ),
        // Who has nothing for such titles didn't fail, and wasn't asked.
        (
          stremioPanel()
            ..finders = [
              finder(cinema.id, 'C', problem: ExtensionProblem.notHandled),
              failed(addonA.id, 'A', ExtensionProblem.tooSlow),
            ],
          'It took too long to answer',
        ),
        (
          Panel(gaps: const {stremio: LinkGap.noneOn, nuvio: LinkGap.stopped}),
          'It stopped before answering',
        ),
      ]) {
        expect(
          panel.show().empty,
          SourcesEmpty(SourcesEmptyCause.failed, text, again),
        );
      }
    });

    test('every one lost its password: Extensions in place of Retry, which '
        "can't help, and Retry wherever one of them may still answer", () {
      const lost = ExtensionProblem.passwordLost;
      const extensions = [SourcesOffer.extensions, SourcesOffer.why];
      const missing = 'Its password is missing';
      const all =
          'Every scraper failed. Check your connection or update your '
          'scrapers.';
      for (final (what, panel, text, offers) in [
        (
          'one scraper',
          nuvioPanel()..finders = [failed(scraperOne, '1', lost)],
          missing,
          extensions,
        ),
        (
          'two',
          nuvioPanel()
            ..finders = [
              failed(scraperOne, '1', lost),
              failed(scraperTwo, '2', lost),
            ],
          missing,
          extensions,
        ),
        // Who has nothing for such titles won't have it a second time either.
        (
          'and an add-on without such titles',
          Panel()
            ..finders = [
              finder(cinema.id, 'C', problem: ExtensionProblem.notHandled),
              failed(scraperOne, '1', lost),
            ],
          missing,
          extensions,
        ),
        (
          'one of two, and the other was too slow',
          nuvioPanel()
            ..finders = [
              failed(scraperOne, '1', lost),
              failed(scraperTwo, '2', ExtensionProblem.tooSlow),
            ],
          all,
          again,
        ),
        (
          'one of two, and the other has none',
          nuvioPanel()
            ..finders = [
              failed(scraperOne, '1', lost),
              finder(scraperTwo, '2'),
            ],
          'No sources found. 1 of 2 scrapers failed.',
          again,
        ),
        // Asked again, the add-on has nothing once more.
        (
          'and an add-on that has none',
          Panel()
            ..finders = [
              finder(addonA.id, 'A'),
              failed(scraperOne, '1', lost),
              failed(scraperTwo, '2', lost),
            ],
          'No sources found. 2 of 3 add-ons and scrapers failed.',
          extensions,
        ),
        (
          'and an add-on that was too slow',
          Panel()
            ..finders = [
              failed(addonA.id, 'A', ExtensionProblem.tooSlow),
              failed(scraperOne, '1', lost),
            ],
          null,
          again,
        ),
        // The device may open its storage by the next time.
        (
          'a password that is only locked away',
          nuvioPanel()
            ..finders = [
              failed(scraperOne, '1', ExtensionProblem.passwordShut),
            ],
          null,
          again,
        ),
      ]) {
        final empty = panel.show().empty!;
        expect(empty.cause, SourcesEmptyCause.failed, reason: what);
        expect(empty.offers, offers, reason: what);
        if (text != null) expect(empty.text, text, reason: what);
      }
    });

    test('some failed, and the others have none', () {
      final down = failed(addonB.id, 'B', ExtensionProblem.tooSlow);
      for (final (panel, text) in [
        (
          stremioPanel()..finders = [finder(addonA.id, 'A'), down],
          'No sources found. 1 of 2 add-ons failed.',
        ),
        (
          nuvioPanel()
            ..finders = [
              finder(scraperOne, '1'),
              failed(scraperTwo, '2', ExtensionProblem.tooSlow),
            ],
          'No sources found. 1 of 2 scrapers failed.',
        ),
        (
          Panel()
            ..finders = [finder(addonA.id, 'A'), down, finder(scraperOne, '1')],
          'No sources found. 1 of 3 add-ons and scrapers failed.',
        ),
      ]) {
        expect(
          panel.show().empty,
          SourcesEmpty(SourcesEmptyCause.failed, text, again),
        );
      }
    });

    test('nobody found any', () {
      for (final (panel, text) in [
        (
          stremioPanel()..finders = [finder(addonA.id, 'A')],
          'No add-on returned sources for this title.',
        ),
        (
          nuvioPanel()..finders = [finder(scraperOne, '1')],
          'None of your scrapers have this title.',
        ),
        (
          Panel()..finders = [finder(addonA.id, 'A'), finder(scraperOne, '1')],
          'No add-on or scraper returned sources for this title.',
        ),
      ]) {
        expect(
          panel.show().empty,
          SourcesEmpty(SourcesEmptyCause.nothingFound, text, again),
        );
      }
    });

    test('filtered to nothing, whatever else went wrong: what helps is to '
        'take the chips off', () {
      final panel = stremioPanel()
        ..links = [addonLink(1), addonLink(2, torrent: true, height: 720)]
        ..finders = [
          finder(addonA.id, 'A', links: 2),
          failed(addonB.id, 'B', ExtensionProblem.tooSlow),
        ]
        ..press(['1080p', 'torrent']);
      expect(
        panel.show().empty,
        const SourcesEmpty(
          SourcesEmptyCause.filtered,
          'No sources match the current filters.',
          [SourcesOffer.clearFilters],
        ),
      );
      // The chips stay: they are a way back too.
      expect(chipsOf(panel.show()), ['[1080p+]', 'All', 'Direct', '[Torrent]']);
      panel.filters = const SourcesFilters();
      expect(panel.show().empty, isNull);
      expect(chipsOf(panel.show()), ['1080p+', '[All]', 'Direct', 'Torrent']);
    });

    test('and never while an answer is still to come', () {
      for (final gaps in [
        nobodyOn,
        const {stremio: LinkGap.noId},
        const {nuvio: LinkGap.stopped},
      ]) {
        final panel = Panel(gaps: gaps)..gathering = true;
        expect(panel.show().empty, isNull);
        expect(panel.show().isWaiting, isTrue);
      }
    });
  });

  group('a press of a link', () {
    List<int> idsOf(SourcesPick pick) => [
      for (final link in pick.links) link.id,
    ];

    test('gives it first, then the others in the order they are shown, and '
        'those that failed their test last, their section closed or not', () {
      final panel = nuvioPanel()
        ..links = [
          scraperLink(1, height: 2160),
          scraperLink(2, height: 1440),
          scraperLink(3),
          scraperLink(4, height: 720),
        ]
        ..tests = {1: testRefused, 4: testRefused}
        ..show();
      expect(rowsOf(panel.show()), {
        'top': [2],
        'ready': [3],
        'unavailable': [1, 4],
      });
      expect(idsOf(panel.maker.pick(2)!), [2, 3, 1, 4]);
      expect(idsOf(panel.maker.pick(3)!), [3, 2, 1, 4]);
      expect(idsOf(panel.maker.pick(4)!), [4, 2, 3, 1]);
      expect(panel.maker.pick(9), isNull);
    });

    test(
      'one that is held in its group after its test failed goes last too',
      () {
        final panel = nuvioPanel()
          ..links = [
            scraperLink(1, height: 2160),
            scraperLink(2),
            scraperLink(3, height: 720),
          ]
          ..show()
          ..held = 1
          ..tests = {1: testRefused}
          ..show();
        expect(rowsOf(panel.show())['top'], [1]);
        expect(idsOf(panel.maker.pick(2)!), [2, 3, 1]);
      },
    );

    test('leaves out what the filters hide', () {
      final panel = stremioPanel()
        ..links = [
          addonLink(1),
          addonLink(2, torrent: true),
          addonLink(3, torrent: true, height: 720),
        ]
        ..press(['torrent'])
        ..show();
      expect(idsOf(panel.maker.pick(3)!), [3, 2]);
    });

    test('and what opens another app or has no address; pressed itself, it '
        'comes alone, with nothing to play', () {
      final panel = stremioPanel()
        ..links = [
          addonLink(1, opens: true),
          addonLink(2),
          addonLink(3, empty: true),
          addonLink(4),
        ]
        ..show();
      expect(idsOf(panel.maker.pick(4)!), [4, 2]);
      for (final id in [1, 3]) {
        final pick = panel.maker.pick(id)!;
        expect(pick.picked.id, id);
        expect(pick.links, isEmpty);
      }
    });

    test('they are the links as their tests left them', () {
      final panel = nuvioPanel()
        ..links = [scraperLink(1, height: 720)]
        ..tests = {1: tested(LinkTestOutcome.works, height: 2160)}
        ..show();
      final link = panel.maker.pick(1)!.links.single;
      expect(link.toStreamResult()!.quality, 2160);
    });
  });

  test('a view holds no address, no header and no key', () {
    final panel = Panel()
      ..ids = const ['tt900000001']
      ..links = [
        addonLink(1, by: addonB),
        addonLink(2, torrent: true),
        addonLink(3, opens: true),
        scraperLink(4),
        scraperLink(5, by: scraperTwo),
      ]
      ..tests = {4: testRefused, 5: testRuns}
      ..press(['torrent', 'all']);
    final view = panel.show();
    final texts = [
      view.title,
      view.status.text,
      for (final chip in view.filters) ...[chip.name, chip.label],
      for (final section in view.sections) ...[
        section.id,
        section.heading,
        for (final row in section.rows) ...[
          row.title,
          row.provider,
          row.detail,
          row.language,
          row.system,
          row.reason,
        ],
      ],
      view.details.asked,
      ...view.details.ids,
      for (final line in view.details.finders) ...[
        line.id,
        line.name,
        line.text,
      ],
      '$view ${view.status} ${view.details} ${view.sections}',
      '${view.details.finders} ${panel.maker.pick(1)}',
    ].nonNulls.join('\n');
    expect(texts, contains('Addon B'));
    expect(
      texts,
      isNot(
        anyOf(
          contains('k3y'),
          contains('://'),
          contains('.test'),
          contains('a' * 20),
          contains('session'),
        ),
      ),
    );
  });

  group('what it costs', () {
    /// 300 links of 12 finders, tested where they can be.
    Panel big(AppLocalizations l10n) {
      final scrapers = [for (var i = 0; i < 6; i++) nuvioScraper('s$i')];
      final addons = [
        for (var i = 0; i < 6; i++)
          stremioAddon('https://a$i.test/manifest.json', 'Addon $i'),
      ];
      const heights = [2160, 1440, 1080, 720, 480];
      return Panel(l10n: l10n)
        ..links = [
          for (var id = 0; id < 300; id++)
            id.isEven
                ? addonLink(
                    id,
                    by: addons[id ~/ 2 % 6],
                    height: heights[id % 5],
                    torrent: id % 4 == 0,
                  )
                : scraperLink(
                    id,
                    by: scrapers[id ~/ 2 % 6],
                    name: 'Scraper ${id ~/ 2 % 6}',
                    height: heights[id % 5],
                  ),
        ]
        ..tests = {
          for (var id = 1; id < 300; id += 2)
            id: id % 10 == 1 ? testRefused : testWorks,
        };
    }

    test('nothing, when nothing changed: every part is the same object', () {
      final l10n = CountingEnglish();
      final panel = big(l10n);
      final first = panel.show();
      // Twelve finders say so.
      expect(l10n.built.where((text) => text == '25 sources'), hasLength(1));
      l10n.built.clear();
      final ranked = panel.maker.debugRankings, made = panel.maker.debugRows;
      expect(made, 300);
      final second = panel.show();
      expect(second, first);
      expect(second.sections, same(first.sections));
      expect(second.filters, same(first.filters));
      expect(second.details, same(first.details));
      expect(second.status, same(first.status));
      expect(l10n.built, isEmpty);
      expect(panel.maker.debugRankings, ranked);
      expect(panel.maker.debugRows, made);
    });

    test('one more link: the order once, its row, and the words that its number '
        'changes', () {
      final l10n = CountingEnglish();
      final panel = big(l10n);
      final before = panel.show();
      final rows = {
        for (final section in before.sections)
          for (final row in section.rows) row.id: row,
      };
      l10n.built.clear();
      panel.links = [
        ...panel.links,
        addonLink(
          300,
          by: stremioAddon('https://a0.test/manifest.json', 'Addon 0'),
        ),
      ];
      LinkFacts.debugReads = 0;
      panel.maker
        ..debugRankings = 0
        ..debugRows = 0;

      final after = panel.show();
      expect(LinkFacts.debugReads, 0);
      expect(panel.maker.debugRankings, 1);
      expect(panel.maker.debugRows, 1);
      expect(
        l10n.built,
        unorderedEquals([
          'Ready to play (270)',
          '301 sources, 30 unavailable',
          '26 sources',
        ]),
      );
      for (final section in after.sections) {
        for (final row in section.rows) {
          if (row.id != 300) expect(row, same(rows[row.id]));
        }
      }
      // Whoever draws the chips and those that are put away has nothing to do.
      expect(after.filters, same(before.filters));
      expect(after.sections.first, same(before.sections.first));
      expect(after.sections.last, same(before.sections.last));
    });

    test('a test that ends: its row, and no new order as long as what it finds '
        'gives it no other points', () {
      final l10n = CountingEnglish();
      // One more runs to the end of this, or the count of those that are
      // unavailable would be said now.
      final panel = big(l10n)
        ..tests[3] = testRuns
        ..tests[5] = testRuns;
      final before = panel.show();
      l10n.built.clear();
      panel.maker
        ..debugRankings = 0
        ..debugRows = 0;
      panel.tests[3] = testWorks;
      final after = panel.show();
      expect(panel.maker.debugRankings, 0);
      expect(panel.maker.debugRows, 1);
      expect(l10n.built, isEmpty);
      expect(after.status, same(before.status));
      expect(after.details, same(before.details));

      // What it finds is as good as what the link said of itself.
      final height = rowOf(after, 3).height;
      panel.tests[3] = tested(
        LinkTestOutcome.works,
        height: height,
        bytes: 300000000,
      );
      expect(rowOf(panel.show(), 3).bytes, 300000000);
      expect(panel.maker.debugRankings, 0);
      expect(panel.maker.debugRows, 2);

      panel.tests[3] = tested(LinkTestOutcome.works, height: 480);
      panel.show();
      expect(panel.maker.debugRankings, 1);
      expect(panel.maker.debugRows, 3);
    });
  });
}
