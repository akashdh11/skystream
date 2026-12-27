// Plan 4A (Task 4A-9b): the one place where a list's torrent becomes debrid's
// link, an add-on's and a scraper's alike. A stand-in service answers; every
// address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/debrid_service.dart';
import 'package:skystream/common/sources/source_debrid.dart';
import 'package:skystream/common/sources/source_link.dart';
import 'package:skystream/features/player/domain/track_language.dart'
    show languageNameOf;

import '../../features/title/support/sources_fakes.dart';

const _magnet = 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567';

void main() {
  final service = FakeDebridService();
  final container = ProviderContainer(
    overrides: debridOverrides(debridOn, service),
  );
  tearDownAll(container.dispose);
  setUp(() {
    service
      ..asked.clear()
      ..asks.clear();
  });

  Future<StreamResult?> ask(
    SourceLink link, {
    bool isEpisode = false,
    CallScope? scope,
    void Function(DebridProgress progress)? onStep,
  }) => debridLinkOf(
    container.read,
    link,
    isEpisode: isEpisode,
    scope: scope ?? CallScope(),
    languageName: languageNameOf,
    onStep: onStep,
  );

  SourceLink scraped({Map<String, String>? headers}) => SourceLink.nuvio(
    1,
    NuvioStream(
      url: _magnet,
      title: 'Dune',
      quality: '1080p',
      headers: headers,
      scraper: scraperOne,
      scraperName: 'Scraper One',
    ),
  );

  test("a scraper's torrent keeps its height and its finder, says what it was "
      "made from, and drops its scraper's headers", () async {
    final link = scraped(headers: const {'Referer': 'https://n.test/'});
    final before = link.toStreamResult()!;
    final going = ask(link);
    await pumpEventQueue();
    expect(service.asked, [_magnet]);
    expect(service.asks.single.fileName, isNull);
    service.answer(debridLink);
    final direct = (await going)!;
    expect(direct.url, debridLink.url);
    expect(direct.headers, isEmpty);
    expect(direct.quality, 1080);
    expect(direct.source, before.source);
    expect(direct.madeFrom, (magnet: _magnet, filename: null));
  });

  test("an add-on's keeps its height and its binge group, and names its "
      'subtitles', () async {
    final link = linksOf([stremioTorrent(addonA)]).single;
    final going = ask(link, isEpisode: true);
    await pumpEventQueue();
    expect(service.asks.single.isEpisode, isTrue);
    service.answer(debridLink);
    final direct = (await going)!;
    expect(direct.url, debridLink.url);
    expect(direct.quality, link.facts.height);
    expect(direct.bingeGroup, link.toStreamResult()!.bingeGroup);
    expect(direct.subtitles!.first.label, 'English');
    expect(direct.madeFrom?.magnet, link.stremio!.magnetUri);
  });

  test('tells each step, and is nothing without a link or once whoever waits '
      'has stopped', () async {
    for (final link in [
      scraped(),
      linksOf([stremioTorrent(addonA)]).single,
    ]) {
      final steps = <DebridStep>[];
      final none = ask(link, onStep: (progress) => steps.add(progress.step));
      await pumpEventQueue();
      service
        ..step(DebridStep.sending)
        ..step(DebridStep.reading)
        ..answer(null);
      expect(await none, isNull);
      expect(steps, [DebridStep.sending, DebridStep.reading]);

      final scope = CallScope();
      final stopped = ask(link, scope: scope);
      await pumpEventQueue();
      scope.cancel();
      expect(await stopped, isNull);
    }
  });
}
